package com.example.chat.user;

import com.example.chat.auth.AuthFilter;
import com.example.chat.auth.AuthDtos;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/users")
public class UserController {

    private final UserSearchService searchService;
    private final UserRepository userRepository;
    private final AvatarProperties avatarProperties;
    private final UserAdminService userAdminService;
    private final UserProfileService userProfileService;

    public UserController(UserSearchService searchService,
                          UserRepository userRepository,
                          AvatarProperties avatarProperties,
                          UserAdminService userAdminService,
                          UserProfileService userProfileService) {
        this.searchService = searchService;
        this.userRepository = userRepository;
        this.avatarProperties = avatarProperties;
        this.userAdminService = userAdminService;
        this.userProfileService = userProfileService;
    }

    @GetMapping("/search")
    public UserSearchResponse search(
            @RequestParam("q") String q,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return searchService.search(q, viewerId);
    }

    @GetMapping("/{userId}")
    public UserDto getUserProfile(
            @PathVariable("userId") String targetUserId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        User targetUser = userRepository.findById(targetUserId)
                .orElseThrow(() -> ApiException.notFound("User not found"));
        return UserDto.from(targetUser, avatarProperties.publicBaseUrl());
    }

    @PutMapping("/profile")
    public UserDto updateProfile(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @Valid @RequestBody UpdateProfileRequest req) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");

        User updated = userProfileService.updateProfile(
                userId,
                req.displayName(),
                req.department(),
                req.jobTitle(),
                req.workEmail()
        );
        return UserDto.from(updated, avatarProperties.publicBaseUrl());
    }

    /**
     * Danh sách nhân sự cho màn quản trị — phân trang, tìm kiếm và lọc trạng thái
     * đều làm ở server. Trước đây endpoint này trả toàn bộ user một lần.
     */
    @GetMapping
    public AdminUserPageResponse listUsers(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId,
            @RequestParam(name = "query", required = false) String query,
            @RequestParam(name = "status", required = false) UserListStatus status,
            @RequestParam(name = "limit", required = false) Integer limit,
            @RequestParam(name = "offset", required = false) Integer offset) {
        return userAdminService.listUsers(callerUserId, query, status, limit, offset);
    }

    @PostMapping
    public UserDto createUser(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId,
            @Valid @RequestBody AuthDtos.RegisterRequest req) {
        return userAdminService.createUser(callerUserId, req);
    }

    @PutMapping("/{userId}")
    public UserDto adminUpdateUser(
            @PathVariable("userId") String targetUserId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId,
            @Valid @RequestBody AdminUpdateUserRequest req) {
        return userAdminService.updateUser(callerUserId, targetUserId, req);
    }

    /** Cấp hoặc thu quyền quản trị. */
    @PutMapping("/{userId}/role")
    public UserDto adminUpdateUserRole(
            @PathVariable("userId") String targetUserId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId,
            @Valid @RequestBody UpdateUserRoleRequest req) {
        return userAdminService.updateRole(callerUserId, targetUserId, req.role());
    }

    /**
     * Đặt lại mật khẩu hộ nhân viên quên mật khẩu. Trả mật khẩu tạm đúng một lần
     * để admin đọc lại cho họ.
     */
    @PostMapping("/{userId}/reset-password")
    public ResetPasswordResponse adminResetPassword(
            @PathVariable("userId") String targetUserId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId) {
        return userAdminService.resetPassword(callerUserId, targetUserId);
    }

    /**
     * Các nhóm mà người này đang làm trưởng, kèm ứng viên kế nhiệm — màn quản trị gọi
     * trước khi mở hộp thoại khoá, để admin chọn người thay cho từng nhóm.
     */
    @GetMapping("/{userId}/owned-rooms")
    public List<OwnedRoomDtos.OwnedRoomDto> adminListOwnedRooms(
            @PathVariable("userId") String targetUserId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId) {
        return userAdminService.listRoomsOwnedBy(callerUserId, targetUserId);
    }

    /**
     * Khoá tài khoản (đảo ngược được bằng {@link #adminReactivateUser}).
     *
     * <p>Body tuỳ chọn {@code {"successorByRoomId": {"<roomId>": "<userId>"}}} để admin
     * chỉ định người nhận quyền trưởng nhóm cho từng nhóm. Nhóm không được chỉ định thì
     * hệ thống tự chọn — xem {@code RoomOwnershipReassigner}.
     */
    @DeleteMapping("/{userId}")
    public void adminDeactivateUser(
            @PathVariable("userId") String targetUserId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId,
            @RequestBody(required = false) DeactivateUserRequest req) {
        userAdminService.deactivateUser(callerUserId, targetUserId,
                req == null ? null : req.successorByRoomId());
    }

    /** Mở khoá tài khoản, kèm đặt lại mật khẩu nếu body có {@code password}. */
    @PostMapping("/{userId}/reactivate")
    public UserDto adminReactivateUser(
            @PathVariable("userId") String targetUserId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId,
            @Valid @RequestBody(required = false) ReactivateUserRequest req) {
        return userAdminService.reactivateUser(
                callerUserId, targetUserId, req == null ? null : req.password());
    }

    public record UpdateProfileRequest(
            @NotBlank @Size(max = 128) String displayName,
            @Size(max = 255) String department,
            @Size(max = 255) String jobTitle,
            @Size(max = 255) String workEmail
    ) {}
}
