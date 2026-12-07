package com.example.chat.chat.message;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RestController;

/**
 * {@code GET /api/retention-policy} — cho người dùng biết tin nhắn của họ được giữ bao
 * lâu (feature 044). Minh bạch thời hạn lưu dữ liệu với chủ thể dữ liệu là yêu cầu của
 * luật bảo vệ dữ liệu cá nhân.
 */
@RestController
public class RetentionPolicyController {

    private final MessageRetentionProperties props;

    public RetentionPolicyController(MessageRetentionProperties props) {
        this.props = props;
    }

    /** @param messageRetentionDays 0 = giữ vĩnh viễn */
    public record RetentionPolicyDto(int messageRetentionDays) {}

    @GetMapping("/api/retention-policy")
    public RetentionPolicyDto policy(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        return new RetentionPolicyDto(props.days());
    }
}
