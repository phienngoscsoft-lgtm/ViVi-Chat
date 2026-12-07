package com.example.chat.auth;

import com.example.chat.user.UserDto;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

public final class AuthDtos {
    private AuthDtos() {}

    public record RegisterRequest(
            @NotBlank
            @Size(min = 3, max = 32)
            @Pattern(regexp = "^[a-zA-Z0-9_]+$", message = "username chỉ gồm chữ cái, số, dấu gạch dưới")
            String username,

            @NotBlank
            @Size(min = 8, max = 128, message = "password tối thiểu 8 ký tự")
            String password,

            @Size(max = 128) String displayName
    ) {}

    public record LoginRequest(
            @NotBlank String username,
            @NotBlank String password
    ) {}

    public record AuthResponse(
            String token,
            int expiresIn,
            String refreshToken,
            int refreshExpiresIn,
            UserDto user
    ) {}

    public record RefreshRequest(
            @NotBlank String refreshToken
    ) {}

    public record LogoutRequest(
            @NotBlank String refreshToken
    ) {}

    public record ChangePasswordRequest(
            @NotBlank(message = "Mật khẩu cũ không được để trống")
            String oldPassword,

            @NotBlank(message = "Mật khẩu mới không được để trống")
            @Size(min = 8, max = 128, message = "Mật khẩu mới tối thiểu 8 ký tự")
            String newPassword
    ) {}
}
