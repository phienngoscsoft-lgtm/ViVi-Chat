package com.example.chat.chat.room.joinrequest;

import com.example.chat.auth.AuthFilter;
import com.example.chat.chat.room.RoomDtos;
import com.example.chat.common.ApiException;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/**
 * Feature 037 — Hàng chờ duyệt thành viên mới.
 * Tham chiếu: specs/037-room-join-approval/contracts/room-join-requests-api.yaml.
 *
 * <p>Tạo yêu cầu KHÔNG ở đây mà đi qua {@code POST /api/rooms/{id}/member-additions}:
 * người thêm không cần biết người đó sẽ vào thẳng hay phải chờ.
 */
@RestController
@RequestMapping("/api/rooms/{roomId}/join-requests")
public class RoomJoinRequestController {

    private final RoomJoinRequestService joinRequestService;

    public RoomJoinRequestController(RoomJoinRequestService joinRequestService) {
        this.joinRequestService = joinRequestService;
    }

    /** GET — danh sách đang chờ, cũ nhất trước (mọi thành viên). */
    @GetMapping
    public List<RoomJoinRequestDtos.JoinRequestDto> list(
            @PathVariable String roomId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerId) {
        if (callerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return joinRequestService.list(callerId, roomId);
    }

    /** POST /{userId}/approve — duyệt (trưởng/phó nhóm). */
    @PostMapping("/{userId}/approve")
    public RoomDtos.RoomMemberDto approve(
            @PathVariable String roomId,
            @PathVariable String userId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerId) {
        if (callerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return joinRequestService.approve(callerId, roomId, userId);
    }

    /** DELETE /{userId} — từ chối (trưởng/phó nhóm). */
    @DeleteMapping("/{userId}")
    public ResponseEntity<Void> reject(
            @PathVariable String roomId,
            @PathVariable String userId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerId) {
        if (callerId == null) throw ApiException.unauthorized("Missing or invalid token");
        joinRequestService.reject(callerId, roomId, userId);
        return ResponseEntity.noContent().build();
    }
}
