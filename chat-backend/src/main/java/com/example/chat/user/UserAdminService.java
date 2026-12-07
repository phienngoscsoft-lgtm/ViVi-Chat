package com.example.chat.user;

import com.example.chat.audit.AuditAction;
import com.example.chat.audit.AuditEntry;
import com.example.chat.audit.AuditRecorder;
import com.example.chat.auth.AuthService;

import com.example.chat.auth.AuthDtos;
import com.example.chat.auth.PasswordHasher;
import com.example.chat.auth.SessionRevoker;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.room.RoomOwnershipReassigner;
import com.example.chat.common.ApiException;
import com.example.chat.license.LicenseSeatGuard;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.stream.Collectors;

/**
 * Business logic quản trị người dùng dành cho admin: liệt kê (có phân trang + tìm
 * kiếm), tạo, cập nhật, phân quyền, khoá và mở khoá tài khoản.
 *
 * <p>Mọi quy tắc nghiệp vụ sống ở đây; {@link UserController} chỉ delegate.
 * Quyền admin đọc từ cột {@code users.role} theo từng request thay vì từ claim
 * trong JWT: thu quyền một admin phải có hiệu lực ngay, không đợi token cũ
 * (TTL 15 phút) hết hạn.
 */
@Service
public class UserAdminService {

    /** Số bản ghi mặc định và tối đa cho một trang danh sách nhân sự. */
    static final int DEFAULT_PAGE_LIMIT = 30;
    static final int MAX_PAGE_LIMIT = 100;

    /** Độ dài tối thiểu của mật khẩu admin đặt hộ — khớp với ràng buộc lúc đăng ký. */
    private static final int MIN_PASSWORD_LENGTH = 8;
    private static final String USERNAME_TAKEN_MESSAGE = "Username already exists";

    private final UserRepository userRepository;
    private final UserAdminRepository userAdminRepository;
    private final PasswordHasher passwordHasher;
    private final AvatarProperties avatarProperties;
    private final LicenseSeatGuard licenseSeatGuard;
    private final UserProfileService userProfileService;
    private final TemporaryPasswordGenerator temporaryPasswordGenerator;
    private final AccountStatusCache accountStatusCache;
    private final SessionRevoker sessionRevoker;
    private final RoomOwnershipReassigner roomOwnershipReassigner;
    private final AccountStatusChangePropagator accountStatusChangePropagator;
    private final AuditRecorder auditRecorder;

    /** Chi tiết nhật ký khi admin đặt mật khẩu kèm thao tác — không bao giờ ghi bản thân mật khẩu. */
    private static final String PASSWORD_SET_DETAIL = "Admin đặt mật khẩu mới";

    public UserAdminService(UserRepository userRepository,
                            UserAdminRepository userAdminRepository,
                            PasswordHasher passwordHasher,
                            AvatarProperties avatarProperties,
                            LicenseSeatGuard licenseSeatGuard,
                            UserProfileService userProfileService,
                            TemporaryPasswordGenerator temporaryPasswordGenerator,
                            AccountStatusCache accountStatusCache,
                            SessionRevoker sessionRevoker,
                            RoomOwnershipReassigner roomOwnershipReassigner,
                            AccountStatusChangePropagator accountStatusChangePropagator,
                            AuditRecorder auditRecorder) {
        this.userRepository = userRepository;
        this.userAdminRepository = userAdminRepository;
        this.passwordHasher = passwordHasher;
        this.avatarProperties = avatarProperties;
        this.licenseSeatGuard = licenseSeatGuard;
        this.userProfileService = userProfileService;
        this.temporaryPasswordGenerator = temporaryPasswordGenerator;
        this.accountStatusCache = accountStatusCache;
        this.sessionRevoker = sessionRevoker;
        this.roomOwnershipReassigner = roomOwnershipReassigner;
        this.accountStatusChangePropagator = accountStatusChangePropagator;
        this.auditRecorder = auditRecorder;
    }

    /**
     * Một trang nhân sự khớp {@code query} và {@code status}.
     *
     * @param query  chuỗi tìm trên username, tên hiển thị, phòng ban, chức danh, email;
     *               null hoặc rỗng = không lọc
     * @param status {@link UserListStatus}; null = ACTIVE (mặc định của màn hình)
     */
    public AdminUserPageResponse listUsers(String callerUserId,
                                           String query,
                                           UserListStatus status,
                                           Integer limit,
                                           Integer offset) {
        requireAdmin(callerUserId);

        int pageLimit = clampLimit(limit);
        int pageOffset = Math.max(0, offset == null ? 0 : offset);
        String statusFilter = (status == null ? UserListStatus.ACTIVE : status).name();
        String pattern = likePatternOf(query);

        List<UserDto> items = userAdminRepository
                .findPage(statusFilter, pattern, pageLimit, pageOffset)
                .stream()
                .map(entity -> toDto(entity.toDomain()))
                .toList();
        long total = userAdminRepository.countMatching(statusFilter, pattern);

        return new AdminUserPageResponse(
                items, total, pageOffset, pageLimit, pageOffset + items.size() < total);
    }

    public UserDto createUser(String callerUserId, AuthDtos.RegisterRequest req) {
        requireAdmin(callerUserId);
        if (userRepository.existsByUsername(req.username())) {
            throw ApiException.conflict(USERNAME_TAKEN_MESSAGE);
        }
        licenseSeatGuard.ensureSeatAvailable();
        String displayName = (req.displayName() == null || req.displayName().isBlank())
                ? req.username() : req.displayName();
        try {
            User created = userRepository.save(req.username(), passwordHasher.hash(req.password()), displayName);
            auditRecorder.record(AuditEntry.adminAction(AuditAction.USER_CREATED, callerUserId, created, null));
            return toDto(created);
        } catch (UsernameTakenException raceLost) {
            // Một lượt tạo song song cùng tên (khác hoa thường) vừa thắng sau bước kiểm tra trên.
            throw ApiException.conflict(USERNAME_TAKEN_MESSAGE);
        }
    }

    public UserDto updateUser(String callerUserId, String targetUserId, AdminUpdateUserRequest req) {
        requireAdmin(callerUserId);
        User target = requireExistingUser(targetUserId);
        if (hasNewPassword(req.password())) {
            // Chặn trước khi ghi hồ sơ để yêu cầu bị từ chối không để lại thay đổi dở dang.
            AuthService.requirePasswordManagedLocally(target);
        }

        // Qua UserProfileService để admin đổi tên hộ cũng lan tin như người dùng
        // tự đổi.
        User updated = userProfileService.updateProfile(
                targetUserId, req.displayName(), req.department(), req.jobTitle(), req.workEmail());
        if (hasNewPassword(req.password())) {
            requireValidPassword(req.password());
            // Mật khẩu do admin gõ là thứ admin biết → buộc chính chủ đổi lại.
            userRepository.updatePassword(targetUserId, passwordHasher.hash(req.password()), true);
            sessionRevoker.revokeAllSessions(targetUserId, SessionRevocationReason.PASSWORD_RESET);
        }
        auditRecorder.record(AuditEntry.adminAction(AuditAction.USER_UPDATED, callerUserId, updated,
                hasNewPassword(req.password()) ? PASSWORD_SET_DETAIL : null));
        return toDto(updated);
    }

    /**
     * Đặt lại mật khẩu hộ nhân viên quên mật khẩu: sinh mật khẩu tạm, ép đăng xuất
     * mọi thiết bị, và bật cờ buộc đổi.
     *
     * <p>Mật khẩu tạm được trả về đúng một lần cho admin đọc lại cho nhân viên;
     * server không lưu bản rõ.
     *
     * <p>"Ép đăng xuất" ở đây là thật nhờ {@link SessionRevoker}: mật khẩu cũ mất
     * hiệu lực thì access token phát bằng mật khẩu cũ cũng phải mất theo, nếu không
     * người đang cầm máy vẫn dùng app bình thường tới hết TTL của token.
     */
    public ResetPasswordResponse resetPassword(String callerUserId, String targetUserId) {
        requireAdmin(callerUserId);
        User target = requireExistingUser(targetUserId);
        AuthService.requirePasswordManagedLocally(target);

        String temporaryPassword = temporaryPasswordGenerator.generate();
        userRepository.updatePassword(targetUserId, passwordHasher.hash(temporaryPassword), true);
        sessionRevoker.revokeAllSessions(targetUserId, SessionRevocationReason.PASSWORD_RESET);
        auditRecorder.record(AuditEntry.adminAction(AuditAction.USER_PASSWORD_RESET, callerUserId, target, null));

        return new ResetPasswordResponse(target.id(), target.username(), temporaryPassword);
    }

    /**
     * Cấp hoặc thu quyền quản trị.
     *
     * <p>Chốt chặn duy nhất là "không tự thu quyền của chính mình" — và nó cũng đủ
     * để hệ thống không bao giờ hết admin: người gọi bắt buộc là admin đang hoạt
     * động, nên sau bất kỳ thao tác thu quyền nào chính họ vẫn còn quyền.
     */
    public UserDto updateRole(String callerUserId, String targetUserId, UserRole newRole) {
        requireAdmin(callerUserId);
        User target = requireExistingUser(targetUserId);

        if (target.role() == newRole) {
            return toDto(target);
        }
        if (newRole == UserRole.USER) {
            requireNotSelf(callerUserId, targetUserId, "Không thể tự thu quyền quản trị của chính mình.");
        }
        if (newRole == UserRole.ADMIN && !target.isActive()) {
            throw ApiException.badRequest("USER_DEACTIVATED",
                    "Tài khoản đang bị khoá. Mở khoá trước khi cấp quyền quản trị.");
        }

        User updated = userRepository.updateRole(targetUserId, newRole);
        auditRecorder.record(AuditEntry.adminAction(AuditAction.USER_ROLE_CHANGED, callerUserId, updated,
                target.role() + " → " + newRole));
        return toDto(updated);
    }

    /**
     * Khoá tài khoản và đẩy người dùng ra khỏi mọi thiết bị.
     *
     * <p>Đánh dấu {@code deactivatedAt} là phần riêng của việc khoá — {@link AccountStatusCache}
     * đọc cờ này nên mọi request HTTP kế tiếp bị chặn, kể cả khi access token còn hạn.
     * Phần "đá ra khỏi mọi thiết bị" thì dùng chung với luồng đặt lại mật khẩu, xem
     * {@link SessionRevoker}.
     *
     * <p>Kèm theo: chuyển quyền trưởng nhóm sang người khác ở những nhóm người này
     * đang làm trưởng, nếu không các nhóm đó kẹt không ai quản lý được. Admin chỉ
     * định người kế nhiệm qua {@code successorByRoomId}; nhóm nào không chỉ định thì
     * {@link RoomOwnershipReassigner} tự chọn. Đây là phần DUY NHẤT của thao tác khoá
     * không đảo ngược khi mở khoá.
     *
     * <p>Chỉ định được kiểm TRƯỚC khi đụng vào dữ liệu: một chỉ định sai mà phát hiện
     * giữa chừng sẽ để lại tài khoản đã khoá với các nhóm chuyển quyền dở dang.
     *
     * <p>Không xoá cứng (giữ toàn vẹn lịch sử tin nhắn) và cũng không đụng vào
     * mật khẩu hay tên hiển thị nữa — nhờ vậy mở khoá là thao tác đảo ngược hoàn
     * toàn, người dùng đăng nhập lại bằng đúng mật khẩu cũ.
     */
    public void deactivateUser(String callerUserId, String targetUserId,
                               Map<String, String> successorByRoomId) {
        requireAdmin(callerUserId);
        User target = requireExistingUser(targetUserId);
        requireNotSelf(callerUserId, targetUserId, "Không thể tự khoá tài khoản của chính mình.");

        if (!target.isActive()) {
            return; // idempotent — khoá lại tài khoản đã khoá không phải lỗi
        }
        roomOwnershipReassigner.validateSuccessorChoices(targetUserId, successorByRoomId);
        userRepository.updateDeactivatedAt(targetUserId, Instant.now());
        sessionRevoker.revokeAllSessions(targetUserId, SessionRevocationReason.ACCOUNT_DEACTIVATED);
        roomOwnershipReassigner.reassignRoomsOwnedBy(targetUserId, successorByRoomId);
        // Sau khi ngắt realtime của chính họ, để tín hiệu không bay ngược về máy
        // vừa bị đá ra.
        accountStatusChangePropagator.propagate(targetUserId, false);
        auditRecorder.record(AuditEntry.adminAction(AuditAction.USER_DEACTIVATED, callerUserId, target, null));
    }

    /**
     * Các nhóm mà một người đang làm trưởng, kèm ứng viên kế nhiệm — để admin chọn
     * người thay trước khi bấm khoá.
     *
     * <p>Chỉ ADMIN gọi được. Đây là ngoại lệ có chủ đích của luật "chỉ thành viên mới
     * đọc được danh sách thành viên nhóm": không có nó thì admin phải chọn người kế
     * nhiệm mà không nhìn thấy ai đang ở trong nhóm.
     */
    public List<OwnedRoomDtos.OwnedRoomDto> listRoomsOwnedBy(String callerUserId, String targetUserId) {
        requireAdmin(callerUserId);
        requireExistingUser(targetUserId);

        return roomOwnershipReassigner.roomsOwnedBy(targetUserId).stream()
                .map(room -> toOwnedRoomDto(room, targetUserId))
                .toList();
    }

    private OwnedRoomDtos.OwnedRoomDto toOwnedRoomDto(ConversationEntity room, String targetUserId) {
        var candidates = roomOwnershipReassigner.successorCandidates(room.getId(), targetUserId);
        var usersById = userRepository.findAllById(
                        candidates.stream().map(ConversationMemberEntity::getUserId).toList()).stream()
                .collect(Collectors.toMap(User::id, user -> user));

        var candidateDtos = candidates.stream()
                .map(member -> {
                    User user = usersById.get(member.getUserId());
                    if (user == null) return null; // user đã bị xoá khỏi hệ thống
                    return new OwnedRoomDtos.SuccessorCandidateDto(
                            user.id(), user.displayName(), user.username(),
                            member.isAdmin(), user.isActive());
                })
                .filter(Objects::nonNull)
                .toList();

        return new OwnedRoomDtos.OwnedRoomDto(
                room.getId(), room.getName(), candidateDtos.size() + 1,
                defaultSuccessorIdOf(candidateDtos), candidateDtos);
    }

    /**
     * Gợi ý người kế nhiệm cho màn quản trị — {@code null} khi nhóm không còn ứng
     * viên nào đang hoạt động.
     *
     * <p>Gợi ý là thứ hộp thoại điền sẵn rồi gửi thẳng lên như một chỉ định tường
     * minh, mà chỉ định tường minh vào tài khoản bị khoá thì bị từ chối
     * ({@code INVALID_SUCCESSOR}). Gợi ý một người như thế là tự đẩy admin vào một
     * lỗi 400 họ không gây ra. Trả {@code null} để hộp thoại không điền gì, nhóm đó
     * rơi về luật tự động — luật ấy vẫn nhận người bị khoá vì đó là lựa chọn tốt
     * nhất còn lại, chứ không phải một lựa chọn admin phải chịu trách nhiệm.
     */
    private String defaultSuccessorIdOf(List<OwnedRoomDtos.SuccessorCandidateDto> candidates) {
        return candidates.stream()
                .filter(OwnedRoomDtos.SuccessorCandidateDto::active)
                .findFirst()
                .map(OwnedRoomDtos.SuccessorCandidateDto::userId)
                .orElse(null);
    }

    /**
     * Mở khoá tài khoản, kèm đặt lại mật khẩu nếu admin cung cấp. Bắt buộc đặt lại
     * với tài khoản bị khoá theo cách cũ (trước V62) vì mật khẩu khi đó đã bị ghi đè.
     */
    public UserDto reactivateUser(String callerUserId, String targetUserId, String newPassword) {
        requireAdmin(callerUserId);
        User target = requireExistingUser(targetUserId);

        if (hasNewPassword(newPassword)) {
            AuthService.requirePasswordManagedLocally(target);
            requireValidPassword(newPassword);
            userRepository.updatePassword(targetUserId, passwordHasher.hash(newPassword), true);
            // Tài khoản đang hoạt động thì các máy của họ vẫn còn phiên mở bằng mật
            // khẩu cũ — đổi mật khẩu ở đây cũng phải đăng xuất chúng như mọi lối khác.
            sessionRevoker.revokeAllSessions(targetUserId, SessionRevocationReason.PASSWORD_RESET);
        }
        if (target.isActive()) {
            return toDto(target); // idempotent
        }
        User reactivated = userRepository.updateDeactivatedAt(targetUserId, null);
        accountStatusCache.invalidate(targetUserId);
        accountStatusChangePropagator.propagate(targetUserId, true);
        auditRecorder.record(AuditEntry.adminAction(AuditAction.USER_REACTIVATED, callerUserId, reactivated,
                hasNewPassword(newPassword) ? PASSWORD_SET_DETAIL : null));
        return toDto(reactivated);
    }

    /** @throws ApiException 401 khi thiếu token, 403 khi người gọi không phải admin đang hoạt động */
    private void requireAdmin(String callerUserId) {
        if (callerUserId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        boolean isActiveAdmin = userRepository.findById(callerUserId)
                .map(caller -> caller.isAdmin() && caller.isActive())
                .orElse(false);
        if (!isActiveAdmin) {
            throw ApiException.forbidden("FORBIDDEN",
                    "Chỉ tài khoản quản trị mới có quyền thực hiện hành động này.");
        }
    }

    private void requireNotSelf(String callerUserId, String targetUserId, String message) {
        if (callerUserId.equals(targetUserId)) {
            throw ApiException.badRequest("FORBIDDEN_SELF_ACTION", message);
        }
    }

    private void requireValidPassword(String password) {
        if (password.length() < MIN_PASSWORD_LENGTH) {
            throw ApiException.badRequest("VALIDATION_FAILED",
                    "Mật khẩu tối thiểu " + MIN_PASSWORD_LENGTH + " ký tự.");
        }
    }

    private boolean hasNewPassword(String password) {
        return password != null && !password.isBlank();
    }

    private User requireExistingUser(String userId) {
        return userRepository.findById(userId)
                .orElseThrow(() -> ApiException.notFound("User not found"));
    }

    private int clampLimit(Integer limit) {
        if (limit == null || limit <= 0) return DEFAULT_PAGE_LIMIT;
        return Math.min(limit, MAX_PAGE_LIMIT);
    }

    /**
     * Dựng LIKE pattern cho ô tìm kiếm. Chuỗi rỗng thành {@code "%"} — repository
     * nhận ra và bỏ qua hẳn nhánh tìm kiếm.
     */
    private String likePatternOf(String rawQuery) {
        String trimmed = rawQuery == null ? "" : rawQuery.trim();
        if (trimmed.isEmpty()) return "%";
        return "%" + UserSearchService.escapeLikePattern(trimmed) + "%";
    }

    private UserDto toDto(User user) {
        return UserDto.from(user, avatarProperties.publicBaseUrl());
    }
}
