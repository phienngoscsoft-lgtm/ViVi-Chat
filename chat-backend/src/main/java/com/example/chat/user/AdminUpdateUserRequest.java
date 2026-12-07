package com.example.chat.user;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/**
 * Payload admin cập nhật thông tin một user. {@code password} tuỳ chọn — chỉ đổi khi có giá trị.
 */
public record AdminUpdateUserRequest(
        @NotBlank @Size(max = 128) String displayName,
        @Size(max = 255) String department,
        @Size(max = 255) String jobTitle,
        @Size(max = 255) String workEmail,
        String password
) {}
