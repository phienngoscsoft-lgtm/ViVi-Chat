package com.example.chat.user;

import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;

import java.util.List;

/**
 * Truy vấn tìm kiếm user. Tách khỏi {@link UserJpaRepository} để không pha trộn
 * mục đích (auth queries vs discovery queries).
 *
 * <p>Quy ước khớp (theo spec FR-002 + clarification Q1):
 * <ul>
 *   <li>{@code usernamePattern}: dạng {@code q + "%"} — khớp prefix username.</li>
 *   <li>{@code displayPattern}: dạng {@code "%" + q + "%"} — khớp substring display name.</li>
 *   <li>Ký tự đặc biệt LIKE ({@code \}, {@code %}, {@code _}) trong {@code q} phải
 *       được service ESCAPE thành {@code \\}, {@code \%}, {@code \_} TRƯỚC khi gọi.</li>
 *   <li>Hạ chữ thường và bỏ dấu do {@code search_normalize()} (V61) lo — service
 *       KHÔNG tự lower/bỏ dấu pattern, xem lý do ở dưới.</li>
 * </ul>
 *
 * <p>Truy vấn là native (thay vì JPQL) vì cần gọi {@code search_normalize()} — hàm
 * SQL do migration định nghĩa, JPQL không biết tới.
 */
public interface UserSearchRepository extends Repository<UserEntity, String> {

    /**
     * Khớp cả tên gợi nhớ mà CHÍNH người tìm đã đặt cho người khác: họ nhớ đồng
     * nghiệp bằng cái tên tự đặt, nên gõ tên đó phải ra người đó — dù tên hiển
     * thị toàn cục hoàn toàn khác.
     *
     * <p>Cả cột lẫn pattern đều đi qua {@code search_normalize()} nên tìm kiếm bỏ
     * dấu theo cả hai chiều: gõ "duc" ra "Đức", gõ "Đức" ra "duc". Bắt buộc dùng
     * CÙNG một hàm cho hai vế — chuẩn hoá pattern ở Java và cột ở SQL là cách chắc
     * chắn tạo ra sai lệch không ai nhìn thấy.
     *
     * <p>{@code username} vẫn so bằng {@code lower()} chứ không chuẩn hoá: nó đã
     * bị chặn ASCII-only từ lúc đăng ký nên bỏ dấu không đổi gì, mà giữ
     * {@code lower()} thì còn dùng được index {@code idx_users_username_lower}.
     *
     * <p>{@code deactivated_at is null}: tài khoản bị khoá không dùng app được nữa,
     * để họ nổi lên trong tìm kiếm chỉ dẫn người khác mở một hội thoại không bao giờ
     * có hồi âm. Hội thoại CŨ với họ vẫn còn nguyên trong danh sách — chỗ đó không lọc.
     *
     * <p>KHÔNG viết chú thích {@code --} bên trong chuỗi truy vấn: Hibernate nối
     * {@code fetch first ? rows only} vào cuối DÒNG đầu tiên nó thấy hợp lệ, và một
     * dòng {@code --} sẽ nuốt luôn mệnh đề phân trang → lỗi 500 lúc chạy.
     */
    @Query(value = """
            select u.*
            from users u
            where u.id <> :viewerId
              and u.deactivated_at is null
              and (
                    lower(u.username) like search_normalize(cast(:usernamePattern as text)) escape '!'
                 or search_normalize(u.display_name) like search_normalize(cast(:displayPattern as text)) escape '!'
                 or exists (
                        select 1 from user_nicknames n
                        where n.user_id = :viewerId
                          and n.target_id = u.id
                          and search_normalize(n.nickname) like search_normalize(cast(:displayPattern as text)) escape '!'
                    )
              )
            order by u.username asc
            """, nativeQuery = true)
    List<UserEntity> search(
            @Param("viewerId") String viewerId,
            @Param("usernamePattern") String usernamePattern,
            @Param("displayPattern") String displayPattern,
            Pageable pageable);
}
