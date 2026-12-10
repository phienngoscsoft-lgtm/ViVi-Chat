package com.example.chat.audit;

import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;

/**
 * Ghi một sự kiện vào nhật ký kiểm toán (feature 042).
 *
 * <p>{@code REQUIRES_NEW}: đăng nhập thất bại ném lỗi và huỷ giao dịch bao ngoài, nhưng
 * dòng nhật ký vẫn phải còn (FR-004). Ngược lại, nhật ký hỏng không được kéo thao tác
 * chính hỏng theo — lỗi chỉ được log.
 */
@Service
public class AuditRecorder {

    private static final Logger log = LoggerFactory.getLogger(AuditRecorder.class);

    private static final int MAX_USERNAME_LENGTH = 64;
    private static final int MAX_LABEL_LENGTH = 255;
    private static final int MAX_DETAIL_LENGTH = 500;
    private static final int MAX_IP_LENGTH = 64;
    private static final int MAX_USER_AGENT_LENGTH = 255;

    private final AuditEventRepository events;
    private final UserRepository users;

    public AuditRecorder(AuditEventRepository events, UserRepository users) {
        this.events = events;
        this.users = users;
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void record(AuditEntry entry) {
        try {
            var client = ClientRequestInfo.current();
            events.append(new AuditEventEntity(
                    Instant.now(),
                    entry.action(),
                    entry.outcome(),
                    entry.actorUserId(),
                    truncate(resolveActorUsername(entry), MAX_USERNAME_LENGTH),
                    entry.targetUserId(),
                    truncate(entry.targetLabel(), MAX_LABEL_LENGTH),
                    truncate(entry.detail(), MAX_DETAIL_LENGTH),
                    truncate(client.ipAddress(), MAX_IP_LENGTH),
                    truncate(client.userAgent(), MAX_USER_AGENT_LENGTH)));
        } catch (RuntimeException e) {
            log.error("Không ghi được nhật ký kiểm toán action={}", entry.action(), e);
        }
    }

    /**
     * Ghi một lần bị từ chối thao tác quản trị (403), kèm {@code METHOD /path} của request
     * đang xử lý — nơi kiểm quyền không cần biết mình đang chặn thao tác nào.
     *
     * <p>Tự khai báo {@code REQUIRES_NEW}: lời gọi {@link #record} bên trong là gọi nội bộ, không
     * đi qua proxy. Lần bị từ chối luôn kèm exception làm giao dịch bao ngoài rollback, nên dòng
     * nhật ký phải nằm trong giao dịch riêng mới còn lại.
     */
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void recordAdminAccessDenied(String callerUserId) {
        record(AuditEntry.adminAccessDenied(callerUserId, ClientRequestInfo.currentRequestLine()));
    }

    /** Thao tác admin chỉ truyền id người làm — tra tên để nhật ký đọc được dù tài khoản bị xoá sau này. */
    private String resolveActorUsername(AuditEntry entry) {
        if (entry.actorUsername() != null || entry.actorUserId() == null) {
            return entry.actorUsername();
        }
        return users.findById(entry.actorUserId()).map(User::username).orElse(null);
    }

    private static String truncate(String value, int maxLength) {
        if (value == null || value.length() <= maxLength) {
            return value;
        }
        return value.substring(0, maxLength);
    }
}
