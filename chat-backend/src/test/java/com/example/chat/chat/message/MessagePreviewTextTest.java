package com.example.chat.chat.message;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Mô tả ngắn của một tin nhắn — dùng chung cho nội dung push và snippet trích
 * dẫn của tin trả lời.
 */
@DisplayName("MessagePreviewText")
class MessagePreviewTextTest {

    @Nested
    @DisplayName("Tin có text")
    class WithText {

        @Test
        @DisplayName("Có text → lấy nguyên text, không quan tâm loại nội dung")
        void hasText_returnsTextItself() {
            assertThat(MessagePreviewText.of("ảnh chuyến đi", MessageContentType.IMAGE, null))
                    .isEqualTo("ảnh chuyến đi");
        }

        @Test
        @DisplayName("Text toàn khoảng trắng → coi như không có text, quy về nhãn loại")
        void blankText_fallsBackToTypeLabel() {
            assertThat(MessagePreviewText.of("   ", MessageContentType.IMAGE, null))
                    .isEqualTo("[Hình ảnh]");
        }
    }

    @Nested
    @DisplayName("Tin có định dạng kiểu mới (feature 040)")
    class WithTextFormat {

        @Test
        @DisplayName("hasFormat=true → giữ nguyên dấu `*` người gửi cố ý gõ, không bóc")
        void hasFormat_keepsLiteralDelimiters() {
            // FR-022
            assertThat(MessagePreviewText.of("Gõ *abc* để in đậm", MessageContentType.TEXT, null, true))
                    .isEqualTo("Gõ *abc* để in đậm");
        }

        @Test
        @DisplayName("Thông báo đẩy của tin có định dạng → giữ dấu thô, vẫn đổi :v thành emoji")
        void forNotification_hasFormat_keepsDelimitersButConvertsEmoticon() {
            assertThat(MessagePreviewText.forNotification("*abc* :v", MessageContentType.TEXT, null, true))
                    .isEqualTo("*abc* 😃");
        }

        @Test
        @DisplayName("containsInlineFormatting nhận ra cặp dấu, bỏ qua tên kiểu NGO_VAN_PHIEN")
        void containsInlineFormatting_followsWordBoundaryRule() {
            assertThat(MessagePreviewText.containsInlineFormatting("a *b* c")).isTrue();
            assertThat(MessagePreviewText.containsInlineFormatting("NGO_VAN_PHIEN 2*3*4")).isFalse();
        }
    }

    @Nested
    @DisplayName("Bóc dấu định dạng inline khỏi text")
    class StripInlineFormatting {

        @Test
        @DisplayName("Đậm lồng nghiêng *_a_* → chỉ còn nội dung, không lộ dấu")
        void nestedBoldItalic_returnsPlainContent() {
            assertThat(MessagePreviewText.of("*_xin chào_*", MessageContentType.TEXT, null))
                    .isEqualTo("xin chào");
        }

        @Test
        @DisplayName("Ba tầng *_~a~_* → bóc hết mọi tầng dấu")
        void tripleNested_stripsEveryLayer() {
            assertThat(MessagePreviewText.of("*_~cả ba~_*", MessageContentType.TEXT, null))
                    .isEqualTo("cả ba");
        }

        @Test
        @DisplayName("Từng loại dấu đơn lẻ đều được bóc")
        void singleDelimiters_areStripped() {
            assertThat(MessagePreviewText.of("*đậm*", MessageContentType.TEXT, null)).isEqualTo("đậm");
            assertThat(MessagePreviewText.of("_nghiêng_", MessageContentType.TEXT, null)).isEqualTo("nghiêng");
            assertThat(MessagePreviewText.of("~gạch~", MessageContentType.TEXT, null)).isEqualTo("gạch");
            assertThat(MessagePreviewText.of("`code`", MessageContentType.TEXT, null)).isEqualTo("code");
        }

        @Test
        @DisplayName("Định dạng nằm giữa câu → phần text quanh nó giữ nguyên")
        void formattingInsideSentence_keepsSurroundingText() {
            assertThat(MessagePreviewText.of("báo cáo *quan trọng* nhé", MessageContentType.TEXT, null))
                    .isEqualTo("báo cáo quan trọng nhé");
        }

        @Test
        @DisplayName("Dấu không đóng → giữ nguyên văn, không cắt xén nội dung")
        void unclosedDelimiter_leavesTextUntouched() {
            assertThat(MessagePreviewText.of("giá 5*3 và a_b", MessageContentType.TEXT, null))
                    .isEqualTo("giá 5*3 và a_b");
        }

        @Test
        @DisplayName("Dấu nằm giữa từ (NGO_VAN_PHIEN, 2*3*4) → không phải dấu định dạng, giữ nguyên văn")
        void delimiterInsideWord_leavesTextUntouched() {
            assertThat(MessagePreviewText.of("NGO_VAN_PHIEN", MessageContentType.TEXT, null))
                    .isEqualTo("NGO_VAN_PHIEN");
            assertThat(MessagePreviewText.of("APNS_KEY_ID=abc", MessageContentType.TEXT, null))
                    .isEqualTo("APNS_KEY_ID=abc");
            assertThat(MessagePreviewText.of("tên_biến_dài", MessageContentType.TEXT, null))
                    .isEqualTo("tên_biến_dài");
            assertThat(MessagePreviewText.of("2*3*4", MessageContentType.TEXT, null))
                    .isEqualTo("2*3*4");
            assertThat(MessagePreviewText.of("a~b~c", MessageContentType.TEXT, null))
                    .isEqualTo("a~b~c");
        }

        @Test
        @DisplayName("Tên có gạch dưới bên trong *…* → chỉ bóc cặp dấu ngoài")
        void underscoredNameInsideBold_stripsOuterDelimitersOnly() {
            assertThat(MessagePreviewText.of("*MY_VAR_NAME*", MessageContentType.TEXT, null))
                    .isEqualTo("MY_VAR_NAME");
        }

        @Test
        @DisplayName("Text không có dấu định dạng → trả nguyên vẹn")
        void plainText_returnsUnchanged() {
            assertThat(MessagePreviewText.of("ảnh chuyến đi", MessageContentType.IMAGE, null))
                    .isEqualTo("ảnh chuyến đi");
        }
    }

    @Nested
    @DisplayName("Tin không có text → nhãn theo loại nội dung")
    class WithoutText {

        @Test
        @DisplayName("Tệp kèm tên file → \"[Tài liệu] tên_file\"")
        void file_withName_returnsLabelAndName() {
            assertThat(MessagePreviewText.of(null, MessageContentType.FILE, "bao-cao-quy-3.pdf"))
                    .isEqualTo("[Tài liệu] bao-cao-quy-3.pdf");
        }

        @Test
        @DisplayName("Tệp không biết tên → chỉ nhãn \"[Tài liệu]\"")
        void file_withoutName_returnsLabelOnly() {
            assertThat(MessagePreviewText.of(null, MessageContentType.FILE, null))
                    .isEqualTo("[Tài liệu]");
        }

        @Test
        @DisplayName("Tên file quá dài → rút gọn ở giữa nhưng giữ phần mở rộng")
        void file_withLongName_keepsExtension() {
            String longName = "bao-cao-tong-ket-cuoi-nam-cua-phong-kinh-doanh-mien-bac.pdf";

            String preview = MessagePreviewText.of(null, MessageContentType.FILE, longName);

            assertThat(preview).startsWith("[Tài liệu] ").contains("…").endsWith(".pdf");
        }

        @Test
        @DisplayName("Ảnh / video / sticker / vị trí → nhãn tương ứng")
        void mediaTypes_returnMatchingLabels() {
            assertThat(MessagePreviewText.of(null, MessageContentType.IMAGE, null))
                    .isEqualTo("[Hình ảnh]");
            assertThat(MessagePreviewText.of(null, MessageContentType.VIDEO, null))
                    .isEqualTo("[Video]");
            assertThat(MessagePreviewText.of(null, MessageContentType.STICKER, null))
                    .isEqualTo("[Sticker]");
            assertThat(MessagePreviewText.of(null, MessageContentType.LOCATION, null))
                    .isEqualTo("[Vị trí]");
        }

        @Test
        @DisplayName("Loại chưa biết → \"[Phương tiện]\" thay vì chuỗi rỗng")
        void unknownType_returnsGenericLabel() {
            assertThat(MessagePreviewText.of(null, "loai_moi_chua_ho_tro", null))
                    .isEqualTo("[Phương tiện]");
        }
    }

    @Nested
    @DisplayName("Nội dung thông báo đẩy — :v thành emoji vì thông báo chỉ là chữ thuần")
    class ForNotification {

        @Test
        @DisplayName(":v đứng riêng → 😃 (app tự vẽ biểu tượng, thông báo không vẽ được)")
        void standaloneChompEmoticon_becomesEmoji() {
            assertThat(MessagePreviewText.forNotification("haha :v nhé", MessageContentType.TEXT, null))
                    .isEqualTo("haha 😃 nhé");
        }

        @Test
        @DisplayName(":V viết hoa, nhiều :v, tin chỉ có :v → đều đổi")
        void chompEmoticonVariants_allBecomeEmoji() {
            assertThat(MessagePreviewText.forNotification(":V", MessageContentType.TEXT, null))
                    .isEqualTo("😃");
            assertThat(MessagePreviewText.forNotification(":v :v", MessageContentType.TEXT, null))
                    .isEqualTo("😃 😃");
        }

        @Test
        @DisplayName(":v dính liền chữ (abc:v, :vv) → giữ nguyên chữ")
        void chompEmoticonInsideWord_unchanged() {
            assertThat(MessagePreviewText.forNotification("abc:v :vv", MessageContentType.TEXT, null))
                    .isEqualTo("abc:v :vv");
        }

        @Test
        @DisplayName("Snippet trích dẫn (of) vẫn giữ :v — trong app :v được vẽ thành biểu tượng")
        void replySnippet_keepsChompEmoticonText() {
            assertThat(MessagePreviewText.of("haha :v", MessageContentType.TEXT, null))
                    .isEqualTo("haha :v");
        }
    }
}
