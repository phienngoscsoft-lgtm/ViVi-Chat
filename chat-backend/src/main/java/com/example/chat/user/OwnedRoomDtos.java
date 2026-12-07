package com.example.chat.user;

import java.util.List;

/**
 * Những gì admin cần thấy trước khi khoá một tài khoản: các nhóm người đó đang làm
 * trưởng, và trong mỗi nhóm có thể trao quyền cho ai.
 *
 * <p>Đây là lối duy nhất admin đọc được thành viên của nhóm mà họ không tham gia,
 * nên cố ý hẹp: chỉ các nhóm của đúng người sắp bị khoá, và chỉ đủ thông tin để
 * chọn một cái tên — không tin nhắn, không cài đặt nhóm.
 */
public final class OwnedRoomDtos {

    private OwnedRoomDtos() {}

    /**
     * @param defaultSuccessorId người mà luật tự động sẽ chọn nếu admin không chỉ định
     *                           ai; {@code null} khi nhóm không còn ai ngoài trưởng nhóm
     */
    public record OwnedRoomDto(
            String roomId,
            String name,
            int memberCount,
            String defaultSuccessorId,
            List<SuccessorCandidateDto> candidates
    ) {}

    /** Một người có thể nhận quyền trưởng nhóm, kèm thứ hạng ưu tiên của luật tự động. */
    public record SuccessorCandidateDto(
            String userId,
            String displayName,
            String username,
            /** {@code true} = đang là phó nhóm, nhóm ưu tiên đầu tiên của luật tự động. */
            boolean isDeputy,
            /** {@code false} = tài khoản này cũng đang bị khoá, chọn vào là nhóm kẹt tiếp. */
            boolean active
    ) {}
}
