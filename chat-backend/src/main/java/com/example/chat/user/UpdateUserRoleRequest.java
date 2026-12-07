package com.example.chat.user;

import jakarta.validation.constraints.NotNull;

/** Payload admin cấp hoặc thu quyền quản trị của một tài khoản. */
public record UpdateUserRoleRequest(
        @NotNull(message = "role phải là USER hoặc ADMIN") UserRole role
) {}
