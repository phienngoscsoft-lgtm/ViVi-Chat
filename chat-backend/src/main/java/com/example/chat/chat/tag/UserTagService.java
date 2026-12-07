package com.example.chat.chat.tag;

import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.function.Function;
import java.util.stream.Collectors;

/**
 * Feature 028 — quản lý thẻ phân loại hội thoại của từng user.
 *
 * Thẻ chỉ thuộc về người tạo: cùng một hội thoại, hai người có thể gán hai thẻ
 * khác nhau (hoặc không gán). Mọi thao tác vì thế đều lọc theo {@code userId} —
 * không có thẻ dùng chung.
 */
@Service
public class UserTagService {

    /** Trần số thẻ mỗi user. Menu gán thẻ là danh sách phẳng, quá dài thì mất tác dụng phân loại. */
    static final int MAX_TAGS_PER_USER = 20;

    /** Bộ thẻ khởi tạo cho user mới — trùng tên/màu với bộ đã seed ở migration V47. */
    private static final List<DefaultTag> DEFAULT_TAGS = List.of(
            new DefaultTag("Khách hàng", "#FF424E"),
            new DefaultTag("Gia đình", "#F43F5E"),
            new DefaultTag("Công việc", "#FF9800"),
            new DefaultTag("Bạn bè", "#FFD600"),
            new DefaultTag("Trả lời sau", "#10B981"),
            new DefaultTag("Đồng nghiệp", "#0068FF"));

    private record DefaultTag(String name, String color) {}

    private final UserTagRepository tagRepo;
    private final ConversationMemberRepository memberRepo;

    public UserTagService(UserTagRepository tagRepo, ConversationMemberRepository memberRepo) {
        this.tagRepo = tagRepo;
        this.memberRepo = memberRepo;
    }

    /**
     * Danh sách thẻ theo thứ tự người dùng đã sắp.
     *
     * <p>User chưa có thẻ nào thì seed bộ mặc định ngay tại đây thay vì lúc đăng
     * ký: cách này phủ luôn user tạo trước feature 028 và user vừa xoá sạch thẻ
     * vẫn lấy lại được bộ chuẩn. Idempotent nhờ điều kiện "chưa có thẻ nào".
     */
    @Transactional
    public UserTagDtos.TagListResponse listForUser(String userId) {
        if (tagRepo.countByUserId(userId) == 0) {
            seedDefaultTags(userId);
        }
        var items = tagRepo.findByUserIdOrderByOrderIndexAsc(userId).stream()
                .map(UserTagService::toView)
                .toList();
        return new UserTagDtos.TagListResponse(items);
    }

    @Transactional
    public UserTagDtos.TagView create(String userId, UserTagDtos.CreateTagRequest req) {
        var name = requireCleanName(req.name());
        if (tagRepo.countByUserId(userId) >= MAX_TAGS_PER_USER) {
            throw ApiException.conflict("TAG_LIMIT_REACHED",
                    "Mỗi người chỉ tạo được tối đa %d thẻ".formatted(MAX_TAGS_PER_USER));
        }
        requireNameAvailable(userId, name);

        var tag = tagRepo.save(new UserTagEntity(
                "tag_" + UlidCreator.nextUlid(), userId, name, req.color(),
                nextOrderIndex(userId), Instant.now()));
        if (req.conversationIds() != null && !req.conversationIds().isEmpty()) {
            setConversations(userId, tag.getId(), req.conversationIds());
        }
        return toView(tag);
    }

    @Transactional
    public UserTagDtos.TagView update(String userId, String tagId, UserTagDtos.UpdateTagRequest req) {
        var tag = requireOwnedTag(userId, tagId);
        var name = requireCleanName(req.name());
        if (!name.equalsIgnoreCase(tag.getName())) {
            requireNameAvailable(userId, name);
        }
        tag.setName(name);
        tag.setColor(req.color());
        return toView(tagRepo.save(tag));
    }

    /**
     * Xoá thẻ và gỡ phân loại khỏi các hội thoại đang mang thẻ đó. Trả về số hội
     * thoại bị ảnh hưởng để client đối chiếu với cảnh báo đã hiện trước khi xoá.
     */
    @Transactional
    public UserTagDtos.DeleteTagResponse delete(String userId, String tagId) {
        var tag = requireOwnedTag(userId, tagId);
        var assigned = memberRepo.findByUserIdAndAssignedTagId(userId, tagId);
        assigned.forEach(member -> member.setAssignedTagId(null));
        memberRepo.saveAll(assigned);
        tagRepo.delete(tag);
        return new UserTagDtos.DeleteTagResponse(assigned.size());
    }

    /**
     * Sắp lại thứ tự thẻ theo đúng danh sách id gửi lên. Yêu cầu danh sách chứa
     * trọn vẹn thẻ của user — thiếu hoặc dư id thì từ chối, vì thứ tự áp một
     * phần sẽ để lại order_index trùng nhau và danh sách nhảy loạn ở lần đọc sau.
     */
    @Transactional
    public UserTagDtos.TagListResponse reorder(String userId, List<String> tagIds) {
        var owned = tagRepo.findByUserIdOrderByOrderIndexAsc(userId);
        var requested = new LinkedHashSet<>(tagIds);
        if (requested.size() != tagIds.size() || requested.size() != owned.size()
                || !requested.containsAll(owned.stream().map(UserTagEntity::getId).toList())) {
            throw ApiException.badRequest("INVALID_TAG_ORDER",
                    "Danh sách thứ tự phải chứa đúng một lần mỗi thẻ của bạn");
        }
        var byId = owned.stream().collect(Collectors.toMap(UserTagEntity::getId, Function.identity()));
        int index = 0;
        for (var tagId : tagIds) {
            byId.get(tagId).setOrderIndex(index++);
        }
        tagRepo.saveAll(owned);
        return listForUser(userId);
    }

    /**
     * Gán thẻ cho đúng tập hội thoại truyền vào (khối "Conversation labels").
     * Hội thoại đang mang thẻ mà không còn trong tập thì bị gỡ; hội thoại đang
     * mang thẻ khác thì bị ghi đè — mỗi hội thoại chỉ giữ một thẻ.
     */
    @Transactional
    public void setConversations(String userId, String tagId, List<String> conversationIds) {
        requireOwnedTag(userId, tagId);
        var wanted = new LinkedHashSet<>(conversationIds);

        for (var member : memberRepo.findByUserIdAndAssignedTagId(userId, tagId)) {
            if (!wanted.remove(member.getConversationId())) {
                member.setAssignedTagId(null);
                memberRepo.save(member);
            }
        }
        for (var conversationId : wanted) {
            var member = requireMembership(userId, conversationId);
            member.setAssignedTagId(tagId);
            memberRepo.save(member);
        }
    }

    /** Kiểm tra thẻ tồn tại và thuộc về user — dùng khi gán thẻ cho một hội thoại. */
    @Transactional(readOnly = true)
    public void requireTagOwnedByUser(String userId, String tagId) {
        requireOwnedTag(userId, tagId);
    }

    private void seedDefaultTags(String userId) {
        var now = Instant.now();
        var seeded = new ArrayList<UserTagEntity>(DEFAULT_TAGS.size());
        for (int i = 0; i < DEFAULT_TAGS.size(); i++) {
            var preset = DEFAULT_TAGS.get(i);
            seeded.add(new UserTagEntity("tag_" + UlidCreator.nextUlid(), userId,
                    preset.name(), preset.color(), i, now));
        }
        tagRepo.saveAll(seeded);
    }

    private int nextOrderIndex(String userId) {
        return tagRepo.findByUserIdOrderByOrderIndexAsc(userId).stream()
                .mapToInt(UserTagEntity::getOrderIndex)
                .max()
                .orElse(-1) + 1;
    }

    private UserTagEntity requireOwnedTag(String userId, String tagId) {
        return tagRepo.findByIdAndUserId(tagId, userId)
                .orElseThrow(() -> ApiException.notFound("TAG_NOT_FOUND", "Không tìm thấy thẻ"));
    }

    private ConversationMemberEntity requireMembership(String userId, String conversationId) {
        var key = new ConversationMemberEntity.Key(conversationId, userId);
        return memberRepo.findById(key)
                .orElseThrow(() -> ApiException.forbidden(
                        "FORBIDDEN", "Không phải thành viên của hội thoại " + conversationId));
    }

    private String requireCleanName(String rawName) {
        var name = rawName.trim();
        if (name.isEmpty()) {
            throw ApiException.badRequest("INVALID_TAG_NAME", "Tên thẻ không được để trống");
        }
        return name;
    }

    private void requireNameAvailable(String userId, String name) {
        if (tagRepo.existsByUserIdAndNameIgnoreCase(userId, name)) {
            throw ApiException.conflict("TAG_NAME_EXISTS", "Bạn đã có thẻ tên này");
        }
    }

    private static UserTagDtos.TagView toView(UserTagEntity tag) {
        return new UserTagDtos.TagView(tag.getId(), tag.getName(), tag.getColor(), tag.getOrderIndex());
    }
}
