package com.example.chat.userdata;

import com.example.chat.audit.AuditAction;
import com.example.chat.audit.AuditEntry;
import com.example.chat.audit.AuditRecorder;
import com.example.chat.auth.twofactor.TwoFactorService;
import com.example.chat.avatar.AvatarService;
import com.example.chat.avatar.CoverService;
import com.example.chat.chat.attachment.AttachmentReferenceCleaner;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessagePurgeService;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.ApiException;
import com.example.chat.notification.DeviceTokenRepository;
import com.example.chat.user.AdminAccessGuard;
import com.example.chat.user.User;
import com.example.chat.user.UserProfileService;
import com.example.chat.user.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.List;

/**
 * Xoá dữ liệu cá nhân của một nhân viên đã nghỉ (feature 045, quyền yêu cầu xoá dữ liệu
 * của Luật Bảo vệ dữ liệu cá nhân).
 *
 * <p>Luôn làm: ẩn danh hồ sơ (tên, phòng ban, chức danh, email, ảnh đại diện, ảnh bìa,
 * tên đăng nhập), xoá 2FA và máy nhận thông báo. Tuỳ chọn: xoá vĩnh viễn mọi tin người
 * đó đã gửi. Mặc định GIỮ tin vì đó là hồ sơ công việc của cả nhóm.
 *
 * <p>Chỉ áp dụng cho tài khoản ĐÃ KHOÁ — buộc admin làm hai bước có chủ đích vì không
 * hoàn tác được. Nhật ký kiểm toán cũ vẫn giữ tên tại thời điểm ghi (mục đích chính đáng:
 * truy vết bảo mật).
 */
@Service
public class UserDataEraseService {

    private static final Logger log = LoggerFactory.getLogger(UserDataEraseService.class);

    public static final String ERASED_DISPLAY_NAME = "Người dùng đã xoá";
    public static final String MUST_BE_DEACTIVATED = "USER_MUST_BE_DEACTIVATED";
    private static final String ERASED_USERNAME_PREFIX = "deleted_";
    private static final String USER_ID_PREFIX = "u_";
    private static final int PAGE_SIZE = 500;

    private final AdminAccessGuard adminAccessGuard;
    private final UserRepository users;
    private final UserProfileService profiles;
    private final AvatarService avatars;
    private final CoverService covers;
    private final TwoFactorService twoFactor;
    private final DeviceTokenRepository deviceTokens;
    private final MessageRepository messages;
    private final MessagePurgeService purgeService;
    private final AttachmentReferenceCleaner attachmentCleaner;
    private final AuditRecorder auditRecorder;

    @SuppressWarnings("java:S107") // xoá dữ liệu phải chạm vào mọi nơi giữ dữ liệu của người đó
    public UserDataEraseService(AdminAccessGuard adminAccessGuard,
                                UserRepository users,
                                UserProfileService profiles,
                                AvatarService avatars,
                                CoverService covers,
                                TwoFactorService twoFactor,
                                DeviceTokenRepository deviceTokens,
                                MessageRepository messages,
                                MessagePurgeService purgeService,
                                AttachmentReferenceCleaner attachmentCleaner,
                                AuditRecorder auditRecorder) {
        this.adminAccessGuard = adminAccessGuard;
        this.users = users;
        this.profiles = profiles;
        this.avatars = avatars;
        this.covers = covers;
        this.twoFactor = twoFactor;
        this.deviceTokens = deviceTokens;
        this.messages = messages;
        this.purgeService = purgeService;
        this.attachmentCleaner = attachmentCleaner;
        this.auditRecorder = auditRecorder;
    }

    public record EraseResult(int deletedMessages) {}

    public EraseResult erase(String callerUserId, String targetUserId, boolean deleteSentMessages) {
        adminAccessGuard.requireActiveAdmin(callerUserId);
        User target = users.findById(targetUserId).orElseThrow(() -> ApiException.notFound("User not found"));
        if (target.isActive()) {
            throw ApiException.badRequest(MUST_BE_DEACTIVATED,
                    "Phải khoá tài khoản trước khi xoá dữ liệu cá nhân.");
        }
        // Nhật ký ghi TRƯỚC khi đổi tên để còn biết đã xoá dữ liệu của ai.
        auditRecorder.record(AuditEntry.adminAction(AuditAction.USER_DATA_ERASED, callerUserId, target,
                deleteSentMessages ? "Xoá hồ sơ và tin đã gửi" : "Xoá hồ sơ, giữ tin đã gửi"));
        anonymizeProfile(target);
        int deleted = deleteSentMessages ? purgeSentMessages(target.id()) : 0;
        log.info("Đã xoá dữ liệu cá nhân userId={} tinĐãXoá={}", target.id(), deleted);
        return new EraseResult(deleted);
    }

    private void anonymizeProfile(User target) {
        avatars.deleteUserAvatar(target.id());
        covers.deleteMyCover(target.id());
        profiles.updateProfile(target.id(), ERASED_DISPLAY_NAME, null, null, null);
        users.renameUsername(target.id(), erasedUsername(target.id()));
        twoFactor.forgetUser(target.id());
        deviceTokens.findByUserId(target.id()).forEach(deviceTokens::delete);
    }

    /** Duy nhất theo id, không còn dấu vết tên cũ (tên đăng nhập thường là họ tên). */
    private static String erasedUsername(String userId) {
        String suffix = userId.startsWith(USER_ID_PREFIX) ? userId.substring(USER_ID_PREFIX.length()) : userId;
        return ERASED_USERNAME_PREFIX + suffix.toLowerCase();
    }

    private int purgeSentMessages(String userId) {
        Instant afterCreatedAt = Instant.EPOCH;
        String afterId = "";
        int purged = 0;
        List<MessageEntity> page;
        do {
            page = messages.findSentByAfter(userId, afterCreatedAt, afterId, Limit.of(PAGE_SIZE));
            for (MessageEntity message : page) {
                attachmentCleaner.cleanupAttachmentOf(message);
                purgeService.purge(message.getId(), message.getCreatedAt());
                purged++;
            }
            if (!page.isEmpty()) {
                afterCreatedAt = page.get(page.size() - 1).getCreatedAt();
                afterId = page.get(page.size() - 1).getId();
            }
        } while (page.size() == PAGE_SIZE);
        return purged;
    }
}
