package com.example.chat.chat.room;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.room.settings.RoomSettingsReader;
import com.example.chat.common.ApiException;
import org.springframework.stereotype.Component;

/**
 * Feature 014 — Cổng kiểm soát truy cập nhóm dùng chung cho các service room
 * ({@link RoomService}, {@link RoomMembershipService}, {@link RoomMessageService})
 * và {@code CentrifugoTokenController}. Gom nạp-room + verify membership/admin về
 * một chỗ để mọi đường vào room chia sẻ đúng một quy tắc authz.
 *
 * <p>Feature 029 mở rộng thành cổng kiểm quyền theo cấu hình nhóm
 * ({@link #verifyPermission}) — điểm duy nhất trả lời "ai được làm gì trong
 * nhóm". Trước đó luật này nằm rải ở sáu service với ba biến thể khác nhau.
 */
@Component
public class RoomAccessGuard {

    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final RoomSettingsReader settingsReader;

    public RoomAccessGuard(ConversationRepository conversationRepo,
                           ConversationMemberRepository memberRepo,
                           RoomSettingsReader settingsReader) {
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.settingsReader = settingsReader;
    }

    /** Load room theo id, throw 404 nếu không tồn tại hoặc đã soft-delete. */
    public ConversationEntity loadActiveRoom(String roomId) {
        var room = conversationRepo.findById(roomId)
                .orElseThrow(() -> ApiException.notFound("Room not found"));
        if (!room.isRoom() || room.isSoftDeleted()) {
            throw ApiException.notFound("Room not found");
        }
        return room;
    }

    /**
     * Như {@link #loadActiveRoom} nhưng KHOÁ dòng nhóm tới hết transaction. Mọi lối
     * đưa người vào nhóm (thêm thẳng, duyệt yêu cầu) mở đầu bằng hàm này nên xếp hàng
     * với nhau: phép đếm chỗ trống và kiểm "đã là thành viên" là kiểm-rồi-chèn, không
     * khoá thì hai lượt đồng thời cùng lọt — nhóm vượt trần, hoặc lượt sau đụng khoá
     * chính và nhận 500 (rà soát DB 2026-09-26).
     */
    public ConversationEntity loadActiveRoomForMembershipChange(String roomId) {
        var room = conversationRepo.findByIdForUpdate(roomId)
                .orElseThrow(() -> ApiException.notFound("Room not found"));
        if (!room.isRoom() || room.isSoftDeleted()) {
            throw ApiException.notFound("Room not found");
        }
        return room;
    }

    /** Throw 403 nếu caller không phải member của room. */
    public void verifyMembership(String callerId, String roomId) {
        var key = new ConversationMemberEntity.Key(roomId, callerId);
        if (!memberRepo.existsById(key)) {
            throw ApiException.forbidden("NOT_A_MEMBER", "Bạn không phải thành viên của nhóm này");
        }
    }

    /** Throw 403 nếu caller không phải admin (FR-024). */
    public void verifyAdmin(String callerId, String roomId) {
        var key = new ConversationMemberEntity.Key(roomId, callerId);
        var member = memberRepo.findById(key).orElseThrow(() ->
                ApiException.forbidden("NOT_A_MEMBER",
                        "Bạn không phải thành viên của nhóm này"));
        if (!member.isAdmin()) {
            throw ApiException.forbidden("NOT_AN_ADMIN",
                    "Chỉ quản trị viên được phép thực hiện thao tác này");
        }
    }

    /**
     * Throw 403 nếu caller không phải TRƯỞNG nhóm (người đang giữ {@code created_by}).
     *
     * <p>Chặt hơn {@link #verifyAdmin} một bậc: phó nhóm cũng bị từ chối. Dành cho
     * thao tác không hoàn tác được — giải tán nhóm — nơi cái giá của việc nhầm
     * người lớn hơn nhiều cái giá của một lần bị chặn oan.
     */
    public void verifyOwner(String callerId, ConversationEntity room) {
        if (!callerId.equals(room.getOwnerId())) {
            throw ApiException.forbidden("NOT_ROOM_OWNER",
                    "Chỉ trưởng nhóm được phép thực hiện thao tác này");
        }
    }

    /**
     * Feature 029 — Cổng kiểm quyền theo cấu hình nhóm. Throw 403 khi người gọi
     * không được phép thực hiện {@code permission} trong hội thoại này.
     *
     * <p>Luật, theo đúng thứ tự:
     * <ol>
     *   <li>Hội thoại không phải nhóm → cho qua ngay (DM và kho cá nhân không có
     *       cấu hình — FR-004).</li>
     *   <li>Không phải thành viên → 403 {@code NOT_A_MEMBER}.</li>
     *   <li>Là quản trị viên (trưởng hoặc phó nhóm) → cho qua, cờ không chi phối
     *       họ (FR-008).</li>
     *   <li>Còn lại: tra cờ tương ứng.</li>
     * </ol>
     *
     * <p>Vai trò đọc tại thời điểm gọi nên người vừa bị hạ quyền mất quyền ngay
     * ở thao tác kế tiếp (FR-024) — không cần xử lý riêng.
     */
    public void verifyPermission(String callerId, String conversationId, RoomPermission permission) {
        var conversation = conversationRepo.findById(conversationId).orElse(null);
        if (conversation == null || !conversation.isRoom()) {
            return;
        }

        var member = memberRepo.findById(new ConversationMemberEntity.Key(conversationId, callerId))
                .orElseThrow(() -> ApiException.forbidden("NOT_A_MEMBER",
                        "Bạn không phải thành viên của nhóm này"));
        if (member.isAdmin()) {
            return;
        }

        var settings = settingsReader.read(conversationId);
        if (!permission.isAllowedForMember(settings)) {
            throw ApiException.forbidden(RoomPermission.DENIED_ERROR_CODE, permission.deniedMessage());
        }
    }

    /**
     * Feature 029 — "Ai được sửa/xoá nội dung ĐÃ CÓ": người tạo ra nó, hoặc quản
     * trị viên của nhóm chứa nó. Gom từ ba bản sao giống hệt nhau ở
     * {@code NoteService}, {@code PollService}, {@code AppointmentService}.
     *
     * <p><b>Cố ý tách khỏi {@link #verifyPermission}</b> (research.md QĐ-F): đây
     * là câu hỏi khác — "sửa thứ mình đã tạo" chứ không phải "tạo nội dung mới".
     * Gộp hai câu hỏi vào một cổng sẽ khiến tắt quyền tạo bình chọn đồng thời
     * tước khả năng người tạo đóng chính bình chọn của họ (FR-015).
     *
     * <p>Người tạo cũng phải CÒN là thành viên. Trước đây người tạo được cho qua
     * ngay, nên người đã bị đá hoặc đã rời nhóm vẫn sửa được nhắc hẹn — mỗi lần sửa
     * là một tin hệ thống vào nhóm và một đợt push tới cả nhóm (SEC-12).
     *
     * @param deniedMessage thông điệp khi từ chối, vd "Chỉ người tạo ghi chú hoặc
     *                      quản trị viên được phép xoá ghi chú này"
     */
    public void verifyCreatorOrRoomAdmin(String callerId, String creatorId,
                                         ConversationEntity conversation, String deniedMessage) {
        var member = memberRepo
                .findById(new ConversationMemberEntity.Key(conversation.getId(), callerId))
                .orElseThrow(() -> ApiException.forbidden("NOT_A_MEMBER",
                        "Bạn không còn là thành viên của cuộc trò chuyện này"));
        if (callerId.equals(creatorId)) {
            return;
        }
        if (conversation.isRoom() && member.isAdmin()) {
            return;
        }
        throw ApiException.forbidden("ACTION_FORBIDDEN", deniedMessage);
    }
}
