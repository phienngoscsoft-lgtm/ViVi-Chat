package com.example.chat.user;

import java.util.List;

/**
 * Một trang danh sách nhân sự cho màn quản trị.
 *
 * @param items    nhân sự của trang này, sắp theo username tăng dần
 * @param total    tổng số bản ghi khớp bộ lọc (để hiện "N nhân viên")
 * @param offset   vị trí bắt đầu của trang này
 * @param limit    số bản ghi tối đa đã yêu cầu
 * @param hasMore  còn trang sau hay không — client cuộn vô hạn chỉ cần cờ này
 */
public record AdminUserPageResponse(
        List<UserDto> items,
        long total,
        int offset,
        int limit,
        boolean hasMore
) {}
