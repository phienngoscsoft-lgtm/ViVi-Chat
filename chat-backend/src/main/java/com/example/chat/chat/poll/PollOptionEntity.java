package com.example.chat.chat.poll;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/**
 * Feature Bình chọn — một phương án của {@link PollEntity}. {@code position}
 * giữ thứ tự hiển thị đúng như người tạo nhập.
 */
@Entity
@Table(name = "poll_options")
public class PollOptionEntity {

    @Id
    @Column(length = 64)
    private String id;

    @Column(name = "poll_id", nullable = false, length = 64)
    private String pollId;

    @Column(nullable = false, length = 200)
    private String text;

    @Column(nullable = false)
    private int position;

    public PollOptionEntity() {}

    public PollOptionEntity(String id, String pollId, String text, int position) {
        this.id = id;
        this.pollId = pollId;
        this.text = text;
        this.position = position;
    }

    public String getId() { return id; }
    public void setId(String id) { this.id = id; }

    public String getPollId() { return pollId; }
    public void setPollId(String pollId) { this.pollId = pollId; }

    public String getText() { return text; }
    public void setText(String text) { this.text = text; }

    public int getPosition() { return position; }
    public void setPosition(int position) { this.position = position; }
}
