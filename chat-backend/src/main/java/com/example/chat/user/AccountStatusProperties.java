package com.example.chat.user;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Cấu hình của {@link AccountStatusCache}.
 *
 * @param cacheTtlSeconds thời gian một câu trả lời về trạng thái tài khoản (bị khoá
 *                        chưa, phiên bị thu hồi từ lúc nào) được dùng lại. Đây chính
 *                        là độ trễ tối đa của thao tác khoá hoặc đặt lại mật khẩu khi
 *                        chạy nhiều instance backend; {@code 0} = luôn hỏi DB (hồ sơ
 *                        test dùng giá trị này).
 */
@ConfigurationProperties(prefix = "app.account-status")
public record AccountStatusProperties(int cacheTtlSeconds) {}
