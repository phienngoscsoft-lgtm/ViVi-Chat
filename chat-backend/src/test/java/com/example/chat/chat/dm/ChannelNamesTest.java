package com.example.chat.chat.dm;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Unit test cho {@link ChannelNames} — tập trung vào {@code peerFromDmKey},
 * hàm nghịch đảo của {@code dmKey}. Điểm dễ sai: user id thật có dạng
 * "u_&lt;ULID&gt;" nên bản thân id đã chứa "_" → không thể tách bằng split.
 */
class ChannelNamesTest {

    private static final String ALICE = "u_01HALICE0000000000000000";
    private static final String BOB = "u_01HBOB00000000000000000";

    @Nested
    @DisplayName("peerFromDmKey")
    class PeerFromDmKey {

        @Test
        @DisplayName("Viewer ở vị trí đầu dm-key → trả id phía đối diện")
        void viewerIsFirstPart() {
            var dmKey = ChannelNames.dmKey(ALICE, BOB);

            assertThat(ChannelNames.peerFromDmKey(dmKey, ALICE)).isEqualTo(BOB);
        }

        @Test
        @DisplayName("Viewer ở vị trí sau dm-key → trả id phía đối diện")
        void viewerIsSecondPart() {
            var dmKey = ChannelNames.dmKey(ALICE, BOB);

            assertThat(ChannelNames.peerFromDmKey(dmKey, BOB)).isEqualTo(ALICE);
        }

        @Test
        @DisplayName("Id conversation thật (tiền tố c_) → null")
        void realConversationId() {
            assertThat(ChannelNames.peerFromDmKey("c_01HCONV000000000", ALICE)).isNull();
        }

        @Test
        @DisplayName("dm-key của hai người khác → null (viewer không thuộc cặp)")
        void dmKeyOfOtherPair() {
            var dmKey = ChannelNames.dmKey(ALICE, BOB);

            assertThat(ChannelNames.peerFromDmKey(dmKey, "u_01HMALLORY00000000")).isNull();
        }

        @Test
        @DisplayName("Input null → null (không ném)")
        void nullInput() {
            assertThat(ChannelNames.peerFromDmKey(null, ALICE)).isNull();
            assertThat(ChannelNames.peerFromDmKey(ChannelNames.dmKey(ALICE, BOB), null)).isNull();
        }
    }
}
