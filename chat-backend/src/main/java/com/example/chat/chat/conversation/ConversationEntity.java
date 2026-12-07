package com.example.chat.chat.conversation;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import org.hibernate.annotations.DynamicUpdate;

import java.time.Instant;

/**
 * {@code @DynamicUpdate}: đổi tên nhóm, đổi ảnh, chuyển quyền trưởng nhóm, tự đặt
 * lại tên và giải tán đều ghi dòng này — mỗi luồng chỉ được ghi cột của mình, không
 * ghi lại giá trị cũ của các cột khác (cùng lớp lỗi với P1/P2, rà soát DB 2026-09-26).
 */
@Entity
@Table(name = "conversations")
@DynamicUpdate
public class ConversationEntity {

    public static final String TYPE_DM = "dm";
    public static final String TYPE_ROOM = "room";

    /**
     * Feature 030 — Kho cá nhân "My Documents": hội thoại chỉ có một thành viên
     * là chính chủ. Là loại thứ ba chứ không phải DM tự nói chuyện, vì mọi giả
     * định của DM (có đối phương, avatar đối phương, dm-key hai chiều) đều sai
     * với nó — cho type riêng thì các nhánh {@link #isDm()} tự động không áp
     * dụng, an toàn theo mặc định.
     */
    public static final String TYPE_SELF = "self";

    @Id
    private String id;

    @Column(nullable = false, length = 8)
    private String type;

    @Column(name = "dm_key", unique = true, length = 96)
    private String dmKey;

    @Column(length = 128)
    private String name;

    /**
     * Trưởng nhóm HIỆN TẠI (DM: người mở DM; kho cá nhân: chủ kho) — đổi khi chuyển quyền,
     * nên không phải người tạo gốc. Cột vẫn tên {@code created_by} vì lịch sử: đổi tên
     * cột chạm mọi truy vấn native mà không thêm gì ngoài cái tên (rà soát DB 2026-09-26).
     */
    @Column(name = "created_by", length = 40)
    private String ownerId;

    @org.hibernate.annotations.Generated(event = org.hibernate.generator.EventType.INSERT)
    @Column(name = "created_at", nullable = false, insertable = false, updatable = false)
    private Instant createdAt;

    // Feature 014 — Avatar nhóm. Phase 1 luôn null (client render placeholder).
    @Column(name = "avatar_url", length = 512)
    private String avatarUrl;

    // Feature 015 — Avatar nhóm thực sự. Khi admin upload, `avatar_base_key`
    // được set thành UUID-string, `avatar_mime` lưu MIME để biết extension.
    // Đối với DM (type=dm), 2 cột này luôn null — DM lấy avatar đối phương.
    @Column(name = "avatar_base_key")
    private String avatarBaseKey;

    @Column(name = "avatar_mime")
    private String avatarMime;

    // Feature 014 — Idempotency key cho createRoom (chống tạo trùng do retry mạng).
    @Column(name = "client_room_id", length = 64)
    private String clientRoomId;

    // Feature 014 — Soft-delete timestamp. NULL = đang hoạt động.
    @Column(name = "deleted_at")
    private Instant deletedAt;

    // Tên nhóm được tự sinh từ tên thành viên (nhóm không đặt tên) → phải ghép
    // lại mỗi khi một thành viên đổi tên hiển thị. Nhóm đặt tên tay = false,
    // không bao giờ bị ghi đè.
    @Column(name = "name_is_auto", nullable = false)
    private boolean nameIsAuto;

    protected ConversationEntity() {}

    public ConversationEntity(String id, String type, String dmKey, String name, String ownerId, Instant createdAt) {
        this.id = id;
        this.type = type;
        this.dmKey = dmKey;
        this.name = name;
        this.ownerId = ownerId;
        this.createdAt = createdAt;
    }

    public String getId() { return id; }
    public String getType() { return type; }
    public String getDmKey() { return dmKey; }
    public String getName() { return name; }
    public String getOwnerId() { return ownerId; }
    public Instant getCreatedAt() { return createdAt; }

    public String getAvatarUrl() { return avatarUrl; }
    public void setAvatarUrl(String avatarUrl) { this.avatarUrl = avatarUrl; }

    public String getAvatarBaseKey() { return avatarBaseKey; }
    public void setAvatarBaseKey(String avatarBaseKey) { this.avatarBaseKey = avatarBaseKey; }

    public String getAvatarMime() { return avatarMime; }
    public void setAvatarMime(String avatarMime) { this.avatarMime = avatarMime; }

    public String getClientRoomId() { return clientRoomId; }
    public void setClientRoomId(String clientRoomId) { this.clientRoomId = clientRoomId; }

    public Instant getDeletedAt() { return deletedAt; }
    public void setDeletedAt(Instant deletedAt) { this.deletedAt = deletedAt; }

    public boolean isNameIsAuto() { return nameIsAuto; }
    public void setNameIsAuto(boolean nameIsAuto) { this.nameIsAuto = nameIsAuto; }

    public void setName(String name) { this.name = name; }
    public void setOwnerId(String ownerId) { this.ownerId = ownerId; }

    public boolean isRoom()        { return TYPE_ROOM.equals(type); }
    public boolean isDm()          { return TYPE_DM.equals(type); }
    public boolean isSelf()        { return TYPE_SELF.equals(type); }
    public boolean isActive()      { return deletedAt == null; }
    public boolean isSoftDeleted() { return deletedAt != null; }
}
