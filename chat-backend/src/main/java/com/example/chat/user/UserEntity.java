package com.example.chat.user;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import org.hibernate.annotations.DynamicUpdate;

import java.time.Instant;

/**
 * {@code @DynamicUpdate}: UPDATE chỉ ghi cột thật sự đổi. Mặc định Hibernate ghi
 * lại MỌI cột, nên lưu hồ sơ/avatar chạy song song với khoá tài khoản từng ghi
 * {@code deactivated_at}, {@code sessions_valid_from} cũ đè lên — tài khoản tự
 * mở khoá (rà soát DB 2026-09-26, P1).
 */
@Entity
@Table(name = "users")
@DynamicUpdate
public class UserEntity {

    @Id
    private String id;

    @Column(nullable = false, unique = true, length = 64)
    private String username;

    @Column(name = "password_hash", nullable = false)
    private String passwordHash;

    @Column(name = "display_name", nullable = false, length = 128)
    private String displayName;

    @Column(name = "avatar_url", length = 512)
    private String avatarUrl;

    // Feature 015 — Avatar. `avatar_base_key` là UUID-string định danh version
    // hiện hành; mỗi lần đổi avatar → base_key mới → URL mới (cache busting).
    // `avatar_mime` cần để biết extension khi sinh URL render-ready.
    // Cả hai NULL = user chưa đặt avatar, client render fallback chữ cái.
    @Column(name = "avatar_base_key")
    private String avatarBaseKey;

    @Column(name = "avatar_mime")
    private String avatarMime;

    // V82 — Ảnh bìa hồ sơ, cùng mô hình base_key + mime với avatar. Cả hai NULL =
    // chưa đặt, client vẽ dải màu mặc định.
    @Column(name = "cover_base_key")
    private String coverBaseKey;

    @Column(name = "cover_mime")
    private String coverMime;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "updated_at")
    private Instant updatedAt;

    @Column(name = "department")
    private String department;

    @Column(name = "job_title")
    private String jobTitle;

    @Column(name = "work_email")
    private String workEmail;

    // V62 — quyền quản trị là dữ liệu chứ không suy từ username nữa.
    @Enumerated(EnumType.STRING)
    @Column(name = "role", nullable = false, length = 16)
    private UserRole role = UserRole.USER;

    // V62 — NULL = đang hoạt động. Khác NULL = admin đã khoá; không đăng nhập được
    // nhưng dữ liệu lịch sử (tin nhắn, thành viên nhóm) giữ nguyên.
    @Column(name = "deactivated_at")
    private Instant deactivatedAt;

    // V63 — true khi mật khẩu hiện tại do admin đặt hộ; người dùng phải tự đổi
    // trước khi dùng được phần còn lại của app.
    @Column(name = "must_change_password", nullable = false)
    private boolean mustChangePassword = false;

    // V67 — mốc thu hồi phiên: access token có `iat` trước mốc này bị từ chối.
    // NULL = chưa thu hồi lần nào. Xem AccountStatusCache.
    @Column(name = "sessions_valid_from")
    private Instant sessionsValidFrom;

    // V68 — lý do của lần thu hồi phiên gần nhất, để thiết bị bị đăng xuất nói đúng
    // chuyện gì đã xảy ra. NULL = chưa thu hồi, hoặc thu hồi trước V68.
    @Enumerated(EnumType.STRING)
    @Column(name = "sessions_revoked_reason", length = 32)
    private SessionRevocationReason sessionsRevokedReason;

    // V83 — nguồn xác thực (feature 041). Không có setter: tài khoản không chuyển nguồn.
    @Enumerated(EnumType.STRING)
    @Column(name = "auth_source", nullable = false, length = 16)
    private AuthSource authSource = AuthSource.LOCAL;

    protected UserEntity() {}

    public UserEntity(String id, String username, String passwordHash, String displayName, Instant createdAt) {
        this.id = id;
        this.username = username;
        this.passwordHash = passwordHash;
        this.displayName = displayName;
        this.createdAt = createdAt;
        this.role = UserRole.USER;
    }

    /** Tài khoản tạo từ danh bạ công ty ở lần đăng nhập LDAP đầu tiên. */
    public static UserEntity newLdapUser(String id, String username, String unusablePasswordHash,
                                         String displayName, Instant createdAt) {
        var entity = new UserEntity(id, username, unusablePasswordHash, displayName, createdAt);
        entity.authSource = AuthSource.LDAP;
        return entity;
    }

    public User toDomain() {
        return new User(id, username, passwordHash, displayName, createdAt,
                avatarBaseKey, avatarMime,
                department, jobTitle, workEmail,
                role == null ? UserRole.USER : role, deactivatedAt, mustChangePassword,
                coverBaseKey, coverMime,
                authSource == null ? AuthSource.LOCAL : authSource);
    }

    public String getId() { return id; }
    public String getUsername() { return username; }
    public String getPasswordHash() { return passwordHash; }
    public String getDisplayName() { return displayName; }
    public String getAvatarUrl() { return avatarUrl; }
    public String getAvatarBaseKey() { return avatarBaseKey; }
    public String getAvatarMime() { return avatarMime; }
    public String getCoverBaseKey() { return coverBaseKey; }
    public String getCoverMime() { return coverMime; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getUpdatedAt() { return updatedAt; }
    public String getDepartment() { return department; }
    public String getJobTitle() { return jobTitle; }
    public String getWorkEmail() { return workEmail; }
    public UserRole getRole() { return role == null ? UserRole.USER : role; }
    public Instant getDeactivatedAt() { return deactivatedAt; }
    public boolean isActive() { return deactivatedAt == null; }
    public boolean isMustChangePassword() { return mustChangePassword; }
    public AuthSource getAuthSource() { return authSource == null ? AuthSource.LOCAL : authSource; }
    public Instant getSessionsValidFrom() { return sessionsValidFrom; }
    public SessionRevocationReason getSessionsRevokedReason() { return sessionsRevokedReason; }

    public void setDisplayName(String displayName) { this.displayName = displayName; }
    public void setAvatarUrl(String avatarUrl) { this.avatarUrl = avatarUrl; }
    public void setAvatarBaseKey(String avatarBaseKey) { this.avatarBaseKey = avatarBaseKey; }
    public void setAvatarMime(String avatarMime) { this.avatarMime = avatarMime; }
    public void setCoverBaseKey(String coverBaseKey) { this.coverBaseKey = coverBaseKey; }
    public void setCoverMime(String coverMime) { this.coverMime = coverMime; }
    public void setUpdatedAt(Instant updatedAt) { this.updatedAt = updatedAt; }
    public void setPasswordHash(String passwordHash) { this.passwordHash = passwordHash; }
    public void setDepartment(String department) { this.department = department; }
    public void setJobTitle(String jobTitle) { this.jobTitle = jobTitle; }
    public void setWorkEmail(String workEmail) { this.workEmail = workEmail; }
    public void setRole(UserRole role) { this.role = role; }
    public void setUsername(String username) { this.username = username; }
    public void setDeactivatedAt(Instant deactivatedAt) { this.deactivatedAt = deactivatedAt; }
    public void setMustChangePassword(boolean mustChangePassword) { this.mustChangePassword = mustChangePassword; }
}
