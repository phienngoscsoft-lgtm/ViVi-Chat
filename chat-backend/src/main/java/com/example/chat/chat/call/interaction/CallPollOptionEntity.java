package com.example.chat.chat.call.interaction;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/**
 * Feature 022 — một phương án của {@link CallPollEntity}. {@code position} giữ
 * thứ tự hiển thị đúng như host nhập.
 */
@Entity
@Table(name = "call_poll_options")
public class CallPollOptionEntity {

    @Id
    @Column(length = 64)
    private String id;

    @Column(name = "poll_id", nullable = false, length = 64)
    private String pollId;

    @Column(nullable = false, length = 200)
    private String text;

    @Column(nullable = false)
    private int position;

    public CallPollOptionEntity() {}

    public CallPollOptionEntity(String id, String pollId, String text, int position) {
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
