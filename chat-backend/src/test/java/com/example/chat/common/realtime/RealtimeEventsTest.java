package com.example.chat.common.realtime;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

@DisplayName("RealtimeEvents.messageNotify — payload báo tin đầu hội thoại")
class RealtimeEventsTest {

    @Nested
    @DisplayName("attachmentName (tên file cho tin dạng file)")
    class AttachmentName {

        @Test
        @DisplayName("Tin file có tên → payload mang attachmentName để client hiện tên file")
        void fileMessage_includesAttachmentName() {
            // when — tin file "a.pdf"
            Map<String, Object> payload = RealtimeEvents.messageNotify(
                    "c_1", false, "u_alice", "Alice",
                    "m_1", "file", "", "a.pdf");

            // then
            assertThat(payload).containsEntry("attachmentName", "a.pdf");
            assertThat(payload).containsEntry("contentType", "file");
        }

        @Test
        @DisplayName("Không có tên file (null) → attachmentName rỗng (Map.of không nhận null)")
        void noAttachmentName_defaultsToEmpty() {
            Map<String, Object> payload = RealtimeEvents.messageNotify(
                    "c_1", false, "u_alice", "Alice",
                    "m_1", "text", "Xin chào", null);

            assertThat(payload).containsEntry("attachmentName", "");
        }
    }

    @Nested
    @DisplayName("Người được nhắc (@mention) trong tin nhóm")
    class Mentions {

        @Test
        @DisplayName("Tin nhóm có nhắc tên → payload mang đúng userId được nhắc + cờ nhắc cả nhóm")
        void roomMessage_includesMentionedUserIds() {
            // when — nhắc u_huong_a, không nhắc cả nhóm
            Map<String, Object> payload = RealtimeEvents.messageNotify(
                    "r_1", true, "u_alice", "Alice",
                    "m_1", "text", "@Hoàng Thị Hương ơi", null,
                    List.of("u_huong_a"), false);

            // then — client dựa vào userId, không dò tên (có thể trùng) trong text
            assertThat(payload).containsEntry("mentionedUserIds", List.of("u_huong_a"));
            assertThat(payload).containsEntry("mentionsAll", false);
        }

        @Test
        @DisplayName("Không truyền người được nhắc (tin DM) → danh sách rỗng, không nhắc cả nhóm")
        void withoutMentions_defaultsToEmpty() {
            Map<String, Object> payload = RealtimeEvents.messageNotify(
                    "c_1", false, "u_alice", "Alice",
                    "m_1", "text", "Xin chào", null);

            assertThat(payload).containsEntry("mentionedUserIds", List.of());
            assertThat(payload).containsEntry("mentionsAll", false);
        }
    }
}
