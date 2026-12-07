package com.example.chat.chat.conversation;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import jakarta.persistence.Table;

import java.io.Serializable;
import java.util.Objects;

@Entity
@Table(name = "user_nicknames")
public class UserNicknameEntity {

    @EmbeddedId
    private Key id;

    @Column(nullable = false, length = 128)
    private String nickname;

    protected UserNicknameEntity() {}

    public UserNicknameEntity(String userId, String targetId, String nickname) {
        this.id = new Key(userId, targetId);
        this.nickname = nickname;
    }

    public Key getId() { return id; }
    public String getUserId() { return id.getUserId(); }
    public String getTargetId() { return id.getTargetId(); }
    public String getNickname() { return nickname; }
    public void setNickname(String nickname) { this.nickname = nickname; }

    @Embeddable
    public static class Key implements Serializable {

        @Column(name = "user_id", length = 40)
        private String userId;

        @Column(name = "target_id", length = 40)
        private String targetId;

        protected Key() {}

        public Key(String userId, String targetId) {
            this.userId = userId;
            this.targetId = targetId;
        }

        public String getUserId() { return userId; }
        public String getTargetId() { return targetId; }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof Key k)) return false;
            return Objects.equals(userId, k.userId)
                    && Objects.equals(targetId, k.targetId);
        }

        @Override
        public int hashCode() {
            return Objects.hash(userId, targetId);
        }
    }
}
