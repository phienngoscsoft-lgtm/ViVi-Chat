package com.example.chat.user;

/**
 * Kết quả admin đặt lại mật khẩu hộ một nhân viên.
 *
 * <p>{@code temporaryPassword} là lần DUY NHẤT chuỗi này xuất hiện — server chỉ lưu
 * hash. Admin đọc nó cho nhân viên, và nhân viên buộc phải đổi ngay ở lần đăng nhập
 * kế tiếp.
 */
public record ResetPasswordResponse(
        String userId,
        String username,
        String temporaryPassword
) {}
