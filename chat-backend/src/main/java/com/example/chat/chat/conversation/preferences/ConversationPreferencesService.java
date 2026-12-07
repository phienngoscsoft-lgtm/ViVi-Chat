package com.example.chat.chat.conversation.preferences;

import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.UserNicknameRepository;
import com.example.chat.chat.conversation.UserNicknameEntity;
import com.example.chat.chat.tag.UserTagService;
import com.example.chat.common.ApiException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneOffset;

/**
 * Feature 013 — Service xử lý pin / mute per-user-per-conversation.
 * Lưu trực tiếp lên 2 cột {@code pinned_at} / {@code muted_until} của
 * {@code conversation_members}.
 */
@Service
public class ConversationPreferencesService {

    /** Sentinel "vĩnh viễn" — 9999-12-31. So sánh với {@code Instant.now()} luôn true. */
    static final Instant FOREVER = LocalDateTime.of(9999, 12, 31, 23, 59, 59).toInstant(ZoneOffset.UTC);

    /** Giới hạn mute tạm thời: 30 ngày. -1 = vĩnh viễn. */
    static final int MAX_TEMP_MINUTES = 30 * 24 * 60;

    private final ConversationMemberRepository memberRepo;
    private final UserNicknameRepository nicknameRepo;
    private final UserTagService userTagService;

    public ConversationPreferencesService(ConversationMemberRepository memberRepo,
                                          UserNicknameRepository nicknameRepo,
                                          UserTagService userTagService) {
        this.memberRepo = memberRepo;
        this.nicknameRepo = nicknameRepo;
        this.userTagService = userTagService;
    }

    @Transactional
    public ConversationPreferencesDtos.PinResponse setPin(
            String viewerId, String conversationId, boolean pinned) {
        var member = requireMember(viewerId, conversationId);
        var pinnedAt = pinned ? Instant.now() : null;
        member.setPinnedAt(pinnedAt);
        memberRepo.save(member);
        return new ConversationPreferencesDtos.PinResponse(pinned, pinnedAt);
    }

    @Transactional
    public ConversationPreferencesDtos.MuteResponse setMute(
            String viewerId, String conversationId, Integer durationMinutes) {
        var member = requireMember(viewerId, conversationId);
        Instant mutedUntil;
        if (durationMinutes == null) {
            mutedUntil = null;
        } else if (durationMinutes == -1) {
            mutedUntil = FOREVER;
        } else if (durationMinutes > 0 && durationMinutes <= MAX_TEMP_MINUTES) {
            mutedUntil = Instant.now().plus(Duration.ofMinutes(durationMinutes));
        } else {
            throw ApiException.badRequest(
                    "INVALID_DURATION",
                    "durationMinutes phải null, -1, hoặc 1..%d".formatted(MAX_TEMP_MINUTES));
        }
        member.setMutedUntil(mutedUntil);
        memberRepo.save(member);
        return new ConversationPreferencesDtos.MuteResponse(mutedUntil);
    }

    /**
     * Feature 028 — gán thẻ phân loại cho hội thoại. {@code tagId = null} là bỏ
     * phân loại. Thẻ phải thuộc về chính viewer: thẻ là dữ liệu riêng, gán thẻ
     * của người khác sẽ tạo tham chiếu mà viewer không bao giờ đọc lại được.
     */
    @Transactional
    public ConversationPreferencesDtos.TagResponse setTag(
            String viewerId, String conversationId, String tagId) {
        var member = requireMember(viewerId, conversationId);
        if (tagId != null) {
            userTagService.requireTagOwnedByUser(viewerId, tagId);
        }
        member.setAssignedTagId(tagId);
        memberRepo.save(member);
        return new ConversationPreferencesDtos.TagResponse(tagId);
    }

    @Transactional
    public ConversationPreferencesDtos.MoveToKhacResponse setMovedToKhac(
            String viewerId, String conversationId, boolean movedToKhac) {
        var member = requireMember(viewerId, conversationId);
        member.setMovedToKhac(movedToKhac);
        memberRepo.save(member);
        return new ConversationPreferencesDtos.MoveToKhacResponse(movedToKhac);
    }

    private ConversationMemberEntity requireMember(String viewerId, String conversationId) {
        var key = new ConversationMemberEntity.Key(conversationId, viewerId);
        return memberRepo.findById(key)
                .orElseThrow(() -> ApiException.forbidden(
                        "FORBIDDEN", "Not a member of this conversation"));
    }

    @Transactional
    public void setNickname(String viewerId, String conversationId, String targetUserId, String nickname) {
        requireMember(viewerId, conversationId);

        var targetKey = new ConversationMemberEntity.Key(conversationId, targetUserId);
        if (!memberRepo.existsById(targetKey)) {
            throw ApiException.badRequest("TARGET_NOT_MEMBER", "Target user is not a member of this conversation");
        }

        var nickKey = new UserNicknameEntity.Key(viewerId, targetUserId);
        if (nickname == null || nickname.trim().isEmpty()) {
            nicknameRepo.deleteById(nickKey);
        } else {
            if (nickname.length() > 128) {
                throw ApiException.badRequest("INVALID_NICKNAME", "Nickname must not exceed 128 characters");
            }
            var entity = new UserNicknameEntity(viewerId, targetUserId, nickname.trim());
            nicknameRepo.save(entity);
        }
    }
}
