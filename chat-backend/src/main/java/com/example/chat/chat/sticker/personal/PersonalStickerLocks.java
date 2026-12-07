package com.example.chat.chat.sticker.personal;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Feature 039 — Khoá advisory cấp transaction cho sticker cá nhân (research R5, R7).
 *
 * <ul>
 *   <li><b>Khoá người dùng</b>: mọi thao tác ghi bộ sưu tập của một người (tạo, lưu,
 *       khôi phục, xoá) xếp hàng. Không có nó, hai máy cùng đếm thấy 99/100 và cùng
 *       thêm — bộ sưu tập lọt lên 101 (FR-021).</li>
 *   <li><b>Khoá ảnh</b>: thêm và xoá cùng một ảnh xếp hàng, để bên xoá không xoá
 *       object ngay sau khi bên tạo vừa quyết định dùng lại nó.</li>
 * </ul>
 *
 * <p>Thứ tự lấy khoá luôn là người dùng → ảnh, nên không có vòng chờ. Va chạm hash chỉ
 * làm hai việc khác nhau chờ nhau một nhịp, không làm sai kết quả.
 *
 * <p>{@code MANDATORY}: khoá cấp transaction mà không có transaction bao ngoài thì nhả
 * ngay khi câu lệnh xong — gọi như thế là lỗi lập trình, phải nổ.
 */
@Component
public class PersonalStickerLocks {

    private static final String LOCK_SQL = "SELECT pg_advisory_xact_lock(hashtextextended(?, 0))";
    private static final String USER_KEY_PREFIX = "personal-sticker:";
    private static final String IMAGE_KEY_PREFIX = "sticker-image:";

    private final JdbcTemplate jdbc;

    public PersonalStickerLocks(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Transactional(propagation = Propagation.MANDATORY)
    public void lockUser(String userId) {
        jdbc.query(LOCK_SQL, resultSet -> null, USER_KEY_PREFIX + userId);
    }

    @Transactional(propagation = Propagation.MANDATORY)
    public void lockImage(String imageHash) {
        jdbc.query(LOCK_SQL, resultSet -> null, IMAGE_KEY_PREFIX + imageHash);
    }
}
