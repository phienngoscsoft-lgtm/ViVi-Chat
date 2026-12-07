package com.example.chat.chat.sticker.personal;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDate;
import java.util.List;

/**
 * Feature 039 — Lượt tạo sticker cá nhân trong ngày (FR-020).
 *
 * <p>Ghi chạy dưới {@link PersonalStickerLocks#lockUser} nên đọc-rồi-tăng không tranh
 * chấp. Mỗi lần tăng đều dọn các ngày cũ của chính người đó → bảng giữ tối đa một dòng
 * mỗi người mà không cần job dọn.
 */
@Repository
public class PersonalStickerDailyUsageRepository {

    private final JdbcTemplate jdbc;

    public PersonalStickerDailyUsageRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Số lượt {@code userId} đã dùng trong ngày {@code date}; chưa có dòng là 0. */
    public int usedOn(String userId, LocalDate date) {
        List<Integer> counts = jdbc.queryForList(
                "SELECT used_count FROM personal_sticker_daily_usage WHERE user_id = ? AND usage_date = ?",
                Integer.class, userId, date);
        return counts.isEmpty() ? 0 : counts.get(0);
    }

    /** Tăng một lượt cho ngày {@code today} và dọn mọi ngày trước đó của người này. */
    @Transactional(propagation = Propagation.MANDATORY)
    public void incrementAndPruneOlder(String userId, LocalDate today) {
        jdbc.update("DELETE FROM personal_sticker_daily_usage WHERE user_id = ? AND usage_date < ?",
                userId, today);
        jdbc.update("""
                INSERT INTO personal_sticker_daily_usage (user_id, usage_date, used_count)
                VALUES (?, ?, 1)
                ON CONFLICT (user_id, usage_date)
                DO UPDATE SET used_count = personal_sticker_daily_usage.used_count + 1
                """, userId, today);
    }
}
