package com.example.chat.chat.room;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/**
 * Feature 014 — REST controller cho Group Chat.
 * Tham chiếu OpenAPI: specs/014-group-chat/contracts/rooms-api.yaml.
 */
@RestController
@RequestMapping("/api/rooms")
public class RoomController {

    private final RoomService roomService;
    private final RoomMembershipService membershipService;

    public RoomController(RoomService roomService, RoomMembershipService membershipService) {
        this.roomService = roomService;
        this.membershipService = membershipService;
    }

    /** POST /api/rooms — tạo nhóm mới. */
    @PostMapping
    public RoomDtos.RoomDto create(
            @Valid @RequestBody RoomDtos.CreateRoomRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return roomService.createRoom(userId, body);
    }

    /** GET /api/rooms/{id} — info nhóm (member-only). */
    @GetMapping("/{id}")
    public RoomDtos.RoomDto getRoom(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return roomService.getRoom(userId, id);
    }

    /** GET /api/rooms/{id}/members — danh sách thành viên (member-only). */
    @GetMapping("/{id}/members")
    public List<RoomDtos.RoomMemberDto> listMembers(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return membershipService.listMembers(userId, id);
    }

    /** PUT /api/rooms/{id} — đổi tên / avatar nhóm (admin only). */
    @PutMapping("/{id}")
    public RoomDtos.RoomDto update(
            @PathVariable String id,
            @Valid @RequestBody RoomDtos.UpdateRoomRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return roomService.updateRoom(userId, id, body);
    }

    /** DELETE /api/rooms/{id} — giải tán nhóm (chỉ trưởng nhóm). */
    @DeleteMapping("/{id}")
    public ResponseEntity<Void> dissolve(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        roomService.dissolveRoom(userId, id);
        return ResponseEntity.noContent().build();
    }

    /** POST /api/rooms/{id}/leave — tự rời nhóm. */
    @PostMapping("/{id}/leave")
    public ResponseEntity<Void> leave(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        membershipService.leaveRoom(userId, id);
        return ResponseEntity.noContent().build();
    }

    /**
     * POST /api/rooms/{id}/member-additions — Feature 037: thêm người vào nhóm
     * (mọi thành viên). Kết quả chia ba nhóm: vào thẳng / chờ duyệt / bỏ qua.
     */
    @PostMapping("/{id}/member-additions")
    public RoomDtos.AddMembersResultDto addMembersWithApproval(
            @PathVariable String id,
            @Valid @RequestBody RoomDtos.AddMembersRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return membershipService.addMembers(userId, id, body);
    }

    /**
     * POST /api/rooms/{id}/members — <b>deprecated</b>, giữ cho bản app trước 037.
     *
     * <p>Cùng logic với {@code member-additions} nhưng chỉ trả người vào thẳng,
     * đúng hình dạng response cũ: bản cũ ép response thành mảng, đổi hình dạng
     * là trưởng nhóm thêm người thành công mà vẫn thấy báo lỗi (research.md QĐ-4).
     */
    @Deprecated
    @PostMapping("/{id}/members")
    public List<RoomDtos.RoomMemberDto> addMembers(
            @PathVariable String id,
            @Valid @RequestBody RoomDtos.AddMembersRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return membershipService.addMembers(userId, id, body).added();
    }

    /** DELETE /api/rooms/{id}/members/{userId} — kick (admin only). */
    @DeleteMapping("/{id}/members/{targetUserId}")
    public ResponseEntity<Void> kickMember(
            @PathVariable String id,
            @PathVariable String targetUserId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        membershipService.kickMember(userId, id, targetUserId);
        return ResponseEntity.noContent().build();
    }

    /** PUT /api/rooms/{id}/members/{userId}/role — đổi vai trò (admin only). */
    @PutMapping("/{id}/members/{targetUserId}/role")
    public RoomDtos.RoomMemberDto changeRole(
            @PathVariable String id,
            @PathVariable String targetUserId,
            @Valid @RequestBody RoomDtos.ChangeRoleRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return membershipService.changeRole(userId, id, targetUserId, body);
    }

    /** PUT /api/rooms/{id}/transfer-ownership — owner chuyển quyền trưởng nhóm. */
    @PutMapping("/{id}/transfer-ownership")
    public RoomDtos.RoomDto transferOwnership(
            @PathVariable String id,
            @Valid @RequestBody RoomDtos.TransferOwnershipRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return membershipService.transferOwnership(userId, id, body);
    }

    /** GET /api/rooms/{id}/blocked-members — lấy danh sách thành viên bị chặn (admin only). */
    @GetMapping("/{id}/blocked-members")
    public List<RoomDtos.BlockedMemberDto> listBlockedMembers(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return membershipService.listBlockedMembers(userId, id);
    }

    /** POST /api/rooms/{id}/blocked-members — chặn người dùng khỏi nhóm (admin only). */
    @PostMapping("/{id}/blocked-members")
    public ResponseEntity<Void> blockMember(
            @PathVariable String id,
            @Valid @RequestBody RoomDtos.BlockMemberRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        membershipService.blockMember(userId, id, body.userId());
        return ResponseEntity.noContent().build();
    }

    /** DELETE /api/rooms/{id}/blocked-members/{targetUserId} — bỏ chặn người dùng (admin only). */
    @DeleteMapping("/{id}/blocked-members/{targetUserId}")
    public ResponseEntity<Void> unblockMember(
            @PathVariable String id,
            @PathVariable String targetUserId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        membershipService.unblockMember(userId, id, targetUserId);
        return ResponseEntity.noContent().build();
    }
}

