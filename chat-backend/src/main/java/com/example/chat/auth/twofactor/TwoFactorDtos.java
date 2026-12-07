package com.example.chat.auth.twofactor;

import jakarta.validation.constraints.NotBlank;

import java.util.List;

/** Request/response của API xác thực 2 lớp (feature 043). */
public final class TwoFactorDtos {

    private TwoFactorDtos() {}

    /**
     * @param setupRequired chính sách bắt buộc 2FA áp lên người này mà họ chưa bật —
     *                      app phải đưa họ vào màn thiết lập
     */
    public record Status(boolean enabled, int recoveryCodesRemaining, boolean setupRequired) {}

    /** Secret Base32 (để gõ tay) và URI {@code otpauth://} (để vẽ mã QR). */
    public record SetupResponse(String secret, String otpauthUri) {}

    public record CodeRequest(@NotBlank(message = "Vui lòng nhập mã xác thực") String code) {}

    /** Mã dự phòng — chỉ trả đúng một lần lúc bật 2FA. */
    public record RecoveryCodesResponse(List<String> recoveryCodes) {}
}
