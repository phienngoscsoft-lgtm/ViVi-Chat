package com.example.chat.user;

import org.springframework.jdbc.core.JdbcTemplate;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.UUID;

/**
 * Tạo user test mang chung một tiền tố riêng của lượt chạy, và dọn đúng những gì
 * họ sở hữu khi test xong.
 *
 * <p>Vì sao không {@code deleteAll()} như nhiều IT khác: DB {@code chat_test} dùng
 * chung giữa các lượt chạy, và xoá toàn bảng phụ thuộc thứ tự khoá ngoại
 * ({@code messages.sender_id}, {@code conversations.created_by} đều NO ACTION) —
 * một lượt bị ngắt giữa chừng là lượt sau đỏ giả. Dọn theo tiền tố thì chỉ đụng
 * dữ liệu của chính test này.
 */
public final class TaggedTestUsers {

    private static final String DUMMY_BCRYPT_HASH =
            "$2a$10$dummyhashforditests000000000000000000000000000000000";

    private final UserJpaRepository userJpa;
    private final JdbcTemplate jdbc;
    private final String tag;
    private final Instant startedAt = Instant.now();

    public TaggedTestUsers(UserJpaRepository userJpa, JdbcTemplate jdbc, String purpose) {
        this.userJpa = userJpa;
        this.jdbc = jdbc;
        this.tag = purpose + UUID.randomUUID().toString().replace("-", "").substring(0, 6);
    }

    /** Username mang tiền tố của lượt chạy — dùng khi test tự đăng ký qua service. */
    public String username(String name) {
        return tag + "_" + name;
    }

    /** Tạo user trực tiếp trong DB, trả về id. */
    public String create(String name) {
        String id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        userJpa.save(new UserEntity(id, username(name), DUMMY_BCRYPT_HASH, name, Instant.now()));
        return id;
    }

    /**
     * Xoá hội thoại có dính tới user của lượt chạy (cascade kéo theo tin nhắn, cuộc
     * gọi, bình chọn…), rồi xoá chính các user đó. Outbox/background task là tác dụng
     * phụ không mang tiền tố nên dọn theo mốc thời gian bắt đầu.
     */
    public void deleteAll() {
        String prefix = tag.toLowerCase();
        jdbc.update("""
                delete from conversations
                where created_by in (select id from users where starts_with(lower(username), ?))
                   or id in (select m.conversation_id from conversation_members m
                             join users u on u.id = m.user_id
                             where starts_with(lower(u.username), ?))
                """, prefix, prefix);
        jdbc.update("delete from users where starts_with(lower(username), ?)", prefix);
        jdbc.update("delete from outbox_events where created_at >= ?", Timestamp.from(startedAt));
        jdbc.update("delete from background_tasks where created_at >= ?", Timestamp.from(startedAt));
    }
}
