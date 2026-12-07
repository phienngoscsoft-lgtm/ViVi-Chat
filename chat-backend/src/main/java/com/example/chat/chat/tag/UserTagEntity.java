package com.example.chat.chat.tag;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/**
 * Feature 028 — một thẻ phân loại hội thoại của riêng một user.
 *
 * Thẻ là dữ liệu người dùng tự quản (tên, màu, thứ tự), không phải enum hệ
 * thống: 6 thẻ mặc định chỉ là dữ liệu seed và sửa/xoá được như thẻ tự tạo.
 */
@Entity
@Table(name = "user_tags")
public class UserTagEntity {

    @Id
    @Column(name = "id", nullable = false, length = 40)
    private String id;

    @Column(name = "user_id", nullable = false, length = 40)
    private String userId;

    @Column(name = "name", nullable = false, length = 50)
    private String name;

    /** Mã màu dạng {@code #RRGGBB} — frontend vẽ icon thẻ bằng màu này. */
    @Column(name = "color", nullable = false, length = 9)
    private String color;

    /** Thứ tự người dùng tự sắp bằng kéo thả; nhỏ hơn hiện trước. */
    @Column(name = "order_index", nullable = false)
    private int orderIndex;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected UserTagEntity() {}

    public UserTagEntity(String id, String userId, String name, String color,
                         int orderIndex, Instant createdAt) {
        this.id = id;
        this.userId = userId;
        this.name = name;
        this.color = color;
        this.orderIndex = orderIndex;
        this.createdAt = createdAt;
    }

    public String getId() { return id; }
    public String getUserId() { return userId; }

    public String getName() { return name; }
    public void setName(String name) { this.name = name; }

    public String getColor() { return color; }
    public void setColor(String color) { this.color = color; }

    public int getOrderIndex() { return orderIndex; }
    public void setOrderIndex(int orderIndex) { this.orderIndex = orderIndex; }

    public Instant getCreatedAt() { return createdAt; }
}
