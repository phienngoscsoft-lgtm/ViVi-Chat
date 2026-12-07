package com.example.chat.centrifugo;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

@DisplayName("CentrifugoClient — trích userId từ tên kênh system (feature 036)")
class CentrifugoSystemChannelTest {

    @Test
    @DisplayName("Kênh system hợp lệ → trả đúng userId")
    void shouldExtractUserId_whenSystemChannel() {
        // FR-003: trạng thái gắn với người dùng, lấy từ kênh riêng theo user
        assertThat(CentrifugoClient.userIdFromSystemChannel("system:u_01K8A")).isEqualTo("u_01K8A");
    }

    @Test
    @DisplayName("Kênh trò chuyện → bỏ qua, không nhầm thành userId")
    void shouldIgnore_whenChatChannel() {
        assertThat(CentrifugoClient.userIdFromSystemChannel("chat:dm:u_a_u_b")).isNull();
    }

    @Test
    @DisplayName("Kênh system rỗng phần userId → bỏ qua")
    void shouldIgnore_whenUserIdPartIsEmpty() {
        assertThat(CentrifugoClient.userIdFromSystemChannel("system:")).isNull();
    }

    @Test
    @DisplayName("Tên kênh null → bỏ qua, không ném lỗi")
    void shouldIgnore_whenChannelNameIsNull() {
        assertThat(CentrifugoClient.userIdFromSystemChannel(null)).isNull();
    }
}
