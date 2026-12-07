package com.example.chat.user;

import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;

import java.util.List;

/**
 * Truy vấn danh sách nhân sự cho màn quản trị: lọc theo trạng thái, tìm theo nhiều
 * cột hồ sơ, phân trang. Tách khỏi {@link UserSearchRepository} (tìm người để bắt
 * đầu hội thoại — khác cả tập cột lẫn quy tắc khớp) và khỏi {@link UserJpaRepository}
 * (truy vấn auth).
 *
 * <p>Quy ước khớp giống {@link UserSearchRepository}: pattern do service dựng và
 * ESCAPE bằng {@code !} trước khi gọi; chuẩn hoá bỏ dấu do {@code search_normalize()}
 * (V61) lo cho CẢ cột lẫn pattern nên hai vế không thể lệch nhau.
 *
 * <p>{@code status} là một trong {@code ALL | ACTIVE | DEACTIVATED}. Nhánh
 * {@code pattern = '%'} được viết tường minh để truy vấn "không tìm kiếm" đi vào
 * index {@code idx_users_active_username} thay vì quét trgm vô ích.
 */
public interface UserAdminRepository extends Repository<UserEntity, String> {

    String STATUS_FILTER = """
              (cast(:status as text) = 'ALL'
                or (cast(:status as text) = 'ACTIVE' and u.deactivated_at is null)
                or (cast(:status as text) = 'DEACTIVATED' and u.deactivated_at is not null))
            """;

    String QUERY_FILTER = """
              (cast(:pattern as text) = '%'
                or lower(u.username) like lower(cast(:pattern as text)) escape '!'
                or search_normalize(u.display_name) like search_normalize(cast(:pattern as text)) escape '!'
                or search_normalize(coalesce(u.department, '')) like search_normalize(cast(:pattern as text)) escape '!'
                or search_normalize(coalesce(u.job_title, '')) like search_normalize(cast(:pattern as text)) escape '!'
                or lower(coalesce(u.work_email, '')) like lower(cast(:pattern as text)) escape '!')
            """;

    @Query(value = "select u.* from users u where " + STATUS_FILTER + " and " + QUERY_FILTER
            + " order by u.username asc limit :limit offset :offset", nativeQuery = true)
    List<UserEntity> findPage(@Param("status") String status,
                              @Param("pattern") String pattern,
                              @Param("limit") int limit,
                              @Param("offset") int offset);

    @Query(value = "select count(*) from users u where " + STATUS_FILTER + " and " + QUERY_FILTER,
            nativeQuery = true)
    long countMatching(@Param("status") String status,
                       @Param("pattern") String pattern);
}
