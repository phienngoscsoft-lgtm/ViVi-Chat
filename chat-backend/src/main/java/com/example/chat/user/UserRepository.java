package com.example.chat.user;

import com.example.chat.common.UlidCreator;
import org.hibernate.exception.ConstraintViolationException;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;

/**
 * Facade trên JPA repository — giữ nguyên API mà service layer đang dùng (giai đoạn 1).
 * Trả về {@link User} record để các package khác không phụ thuộc vào JPA entity.
 */
@Repository
public class UserRepository {

    /** UNIQUE(username) từ V1 và unique lower(username) từ V70. */
    private static final Set<String> USERNAME_UNIQUE_CONSTRAINTS =
            Set.of("users_username_key", "uq_users_username_lower");

    private final UserJpaRepository jpa;

    public UserRepository(UserJpaRepository jpa) {
        this.jpa = jpa;
    }

    /**
     * Tạo tài khoản mới.
     *
     * <p>Flush ngay để va chạm username nổ tại đây — nếu dồn tới lúc commit thì lỗi
     * rơi ra ngoài service và thành 500.
     *
     * @throws UsernameTakenException username (không phân biệt hoa thường) đã có
     */
    public User save(String username, String passwordHash, String displayName) {
        var id = "u_" + UlidCreator.nextUlid();
        var entity = new UserEntity(id, username, passwordHash, displayName, Instant.now());
        try {
            return jpa.saveAndFlush(entity).toDomain();
        } catch (DataIntegrityViolationException e) {
            if (violatesUsernameUniqueness(e)) {
                throw new UsernameTakenException(username, e);
            }
            throw e;
        }
    }

    /**
     * Tạo tài khoản nguồn {@link AuthSource#LDAP} ở lần đăng nhập danh bạ đầu tiên (feature 041).
     *
     * @param unusablePasswordHash giá trị không phải BCrypt — tài khoản không bao giờ đăng nhập
     *                             được bằng mật khẩu nội bộ
     * @throws UsernameTakenException một tài khoản cùng tên (không phân biệt hoa thường) vừa được tạo
     */
    public User saveLdapUser(String username, String unusablePasswordHash, String displayName,
                             String department, String jobTitle, String workEmail) {
        var id = "u_" + UlidCreator.nextUlid();
        var entity = UserEntity.newLdapUser(id, username, unusablePasswordHash, displayName, Instant.now());
        entity.setDepartment(department);
        entity.setJobTitle(jobTitle);
        entity.setWorkEmail(workEmail);
        try {
            return jpa.saveAndFlush(entity).toDomain();
        } catch (DataIntegrityViolationException e) {
            if (violatesUsernameUniqueness(e)) {
                throw new UsernameTakenException(username, e);
            }
            throw e;
        }
    }

    private static boolean violatesUsernameUniqueness(DataIntegrityViolationException e) {
        return e.getCause() instanceof ConstraintViolationException violation
                && USERNAME_UNIQUE_CONSTRAINTS.contains(violation.getConstraintName());
    }

    public Optional<User> findByUsername(String username) {
        return jpa.findByUsernameIgnoreCase(username).map(UserEntity::toDomain);
    }

    public Optional<User> findById(String id) {
        return jpa.findById(id).map(UserEntity::toDomain);
    }

    public java.util.List<User> findAllById(java.util.Collection<String> ids) {
        return jpa.findAllById(ids).stream().map(UserEntity::toDomain).toList();
    }

    public boolean existsByUsername(String username) {
        return jpa.existsByUsernameIgnoreCase(username);
    }

    /**
     * @param mustChangePassword {@code true} khi mật khẩu này do admin đặt hộ — người
     *                           dùng sẽ bị chặn ở màn đổi mật khẩu tới khi tự đặt lại.
     *                           {@code false} khi chính chủ đổi.
     */
    @Transactional
    public void updatePassword(String userId, String newPasswordHash, boolean mustChangePassword) {
        var entity = requireEntity(userId);
        entity.setPasswordHash(newPasswordHash);
        entity.setMustChangePassword(mustChangePassword);
        entity.setUpdatedAt(Instant.now());
        jpa.save(entity);
    }

    @Transactional
    public User updateProfile(String userId, String displayName, String department, String jobTitle, String workEmail) {
        var entity = jpa.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("User not found"));
        entity.setDisplayName(displayName);
        entity.setDepartment(department);
        entity.setJobTitle(jobTitle);
        entity.setWorkEmail(workEmail);
        entity.setUpdatedAt(Instant.now());
        return jpa.save(entity).toDomain();
    }

    public java.util.List<User> findAll() {
        return jpa.findAll(org.springframework.data.domain.Sort.by(org.springframework.data.domain.Sort.Direction.ASC, "username"))
                .stream()
                .map(UserEntity::toDomain)
                .toList();
    }

    /** Feature 045 — đổi tên đăng nhập khi xoá dữ liệu cá nhân (tên cũ thường là họ tên). */
    @Transactional
    public void renameUsername(String userId, String newUsername) {
        var entity = requireEntity(userId);
        entity.setUsername(newUsername);
        entity.setUpdatedAt(Instant.now());
        jpa.save(entity);
    }

    @Transactional
    public User updateRole(String userId, UserRole role) {
        var entity = requireEntity(userId);
        entity.setRole(role);
        entity.setUpdatedAt(Instant.now());
        return jpa.save(entity).toDomain();
    }

    /** Đặt cờ khoá. {@code deactivatedAt = null} nghĩa là mở khoá lại. */
    @Transactional
    public User updateDeactivatedAt(String userId, Instant deactivatedAt) {
        var entity = requireEntity(userId);
        entity.setDeactivatedAt(deactivatedAt);
        entity.setUpdatedAt(Instant.now());
        return jpa.save(entity).toDomain();
    }

    /**
     * Vô hiệu hoá mọi access token đã phát cho người dùng này.
     *
     * <p>Mốc được cắt xuống giây vì {@code iat} của JWT chỉ có độ phân giải giây —
     * xem {@link AccountStatus#revokedTokenIssuedAt(Instant)} để hiểu vì sao cặp
     * "cắt xuống giây + so sánh trước hẳn" là cần thiết cho token phát lại ngay sau
     * thao tác này.
     */
    @Transactional
    public void revokeSessions(String userId, SessionRevocationReason reason) {
        jpa.updateSessionsRevocation(userId, Instant.now().truncatedTo(ChronoUnit.SECONDS), reason);
    }

    /** Số admin còn hoạt động — dùng để không cho hạ/khoá admin cuối cùng. */
    public long countActiveAdmins() {
        return jpa.countByRoleAndDeactivatedAtIsNull(UserRole.ADMIN);
    }

    private UserEntity requireEntity(String userId) {
        return jpa.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("User not found"));
    }
}
