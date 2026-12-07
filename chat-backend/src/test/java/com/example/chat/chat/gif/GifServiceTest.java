package com.example.chat.chat.gif;

import com.example.chat.chat.attachment.AttachmentDtos;
import com.example.chat.chat.attachment.AttachmentService;
import com.example.chat.common.ApiException;
import com.example.chat.config.AppProperties;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@DisplayName("GifService — tìm GIF ở KLIPY và đưa về kho lưu trữ của hệ thống")
class GifServiceTest {

    private static final long MAX_SEND_BYTES = 5L * 1024 * 1024;
    private static final byte[] GIF_BYTES = "GIF89a-noi-dung-gia".getBytes();

    private KlipyGifClient klipy;
    private AttachmentService attachmentService;
    private GifService service;

    @BeforeEach
    void setUp() {
        klipy = mock(KlipyGifClient.class);
        attachmentService = mock(AttachmentService.class);
        when(klipy.isConfigured()).thenReturn(true);
        service = new GifService(klipy, attachmentService, new GifPageCache(),
                propsWithMaxSendBytes(MAX_SEND_BYTES));
    }

    @Nested
    @DisplayName("Chọn GIF để gửi")
    class ImportGif {

        @Test
        @DisplayName("Slug hợp lệ → tải bản đã chọn về storage và trả attachment để gắn vào tin nhắn")
        void importToAttachment_validSlug_uploadsToStorage() {
            // given
            var sendable = new KlipyGifClient.SendableGif(
                    "https://static.klipy.test/sm.gif", 314_884, 220, 220);
            when(klipy.findSendable("hello-hi-662", MAX_SEND_BYTES)).thenReturn(Optional.of(sendable));
            when(klipy.download(sendable.url(), MAX_SEND_BYTES)).thenReturn(GIF_BYTES);
            when(attachmentService.uploadBytes(any(), anyString(), anyString()))
                    .thenReturn(uploadResponse());

            // when
            var attachment = service.importToAttachment("hello-hi-662", "user_1");

            // then
            assertThat(attachment.id()).isEqualTo("att_1");
            var filenameCaptor = ArgumentCaptor.forClass(String.class);
            verify(attachmentService).uploadBytes(eq(GIF_BYTES), filenameCaptor.capture(), eq("user_1"));
            assertThat(filenameCaptor.getValue())
                    .as("tên file hiển thị khi người nhận tải về")
                    .isEqualTo("hello-hi-662.gif");
        }

        @Test
        @DisplayName("Gửi xong mới báo lượt chia sẻ cho KLIPY (tải hỏng thì không báo)")
        void importToAttachment_downloadFails_doesNotReportShare() {
            var sendable = new KlipyGifClient.SendableGif(
                    "https://static.klipy.test/sm.gif", 314_884, 220, 220);
            when(klipy.findSendable(anyString(), anyLong())).thenReturn(Optional.of(sendable));
            when(klipy.download(anyString(), anyLong()))
                    .thenThrow(ApiException.badRequest("GIF_UNAVAILABLE", "Không tải được ảnh GIF"));

            assertThatThrownBy(() -> service.importToAttachment("hello-hi-662", "user_1"))
                    .isInstanceOf(ApiException.class);

            verify(klipy, never()).notifyShared(anyString(), anyString());
            verify(attachmentService, never()).uploadBytes(any(), anyString(), anyString());
        }

        @Test
        @DisplayName("GIF đã bị KLIPY gỡ → 404 GIF_NOT_FOUND")
        void importToAttachment_removedGif_returns404() {
            when(klipy.findSendable(anyString(), anyLong())).thenReturn(Optional.empty());

            assertThatThrownBy(() -> service.importToAttachment("da-bi-go", "user_1"))
                    .isInstanceOf(ApiException.class)
                    .satisfies(ex -> assertThat(((ApiException) ex).getCode()).isEqualTo("GIF_NOT_FOUND"));
        }

        @Test
        @DisplayName("Slug rỗng → 400 EMPTY_SLUG, không gọi ra ngoài")
        void importToAttachment_blankSlug_returns400() {
            assertThatThrownBy(() -> service.importToAttachment("  ", "user_1"))
                    .isInstanceOf(ApiException.class)
                    .satisfies(ex -> assertThat(((ApiException) ex).getCode()).isEqualTo("EMPTY_SLUG"));

            verify(klipy, never()).findSendable(anyString(), anyLong());
        }
    }

    @Nested
    @DisplayName("Tìm kiếm")
    class Search {

        @Test
        @DisplayName("Từ khoá thừa khoảng trắng → cắt gọn trước khi gọi KLIPY")
        void search_trimsQuery() {
            when(klipy.search(anyString(), anyInt(), anyInt(), anyString()))
                    .thenReturn(new GifDtos.GifPage(List.of(), 1, false));

            service.search("  mèo cười  ", 1, null, "user_1");

            verify(klipy).search(eq("mèo cười"), eq(1), eq(24), eq("user_1"));
        }

        @Test
        @DisplayName("Từ khoá rỗng → 400 EMPTY_QUERY")
        void search_blankQuery_returns400() {
            assertThatThrownBy(() -> service.search("   ", 1, null, "user_1"))
                    .isInstanceOf(ApiException.class)
                    .satisfies(ex -> assertThat(((ApiException) ex).getCode()).isEqualTo("EMPTY_QUERY"));
        }

        @Test
        @DisplayName("perPage ngoài khoảng cho phép → kẹp về biên KLIPY chấp nhận (8..50)")
        void search_perPageOutOfRange_isClamped() {
            when(klipy.search(anyString(), anyInt(), anyInt(), anyString()))
                    .thenReturn(new GifDtos.GifPage(List.of(), 1, false));

            service.search("mèo", 1, 500, "user_1");
            verify(klipy).search(eq("mèo"), eq(1), eq(50), eq("user_1"));

            service.search("mèo", 0, 1, "user_1");
            verify(klipy).search(eq("mèo"), eq(1), eq(8), eq("user_1"));
        }
    }

    @Nested
    @DisplayName("Tiết kiệm lượt gọi ra KLIPY")
    class Caching {

        @Test
        @DisplayName("Nhiều người mở tab GIF trong vài phút → chỉ một lượt gọi ra ngoài")
        void trending_repeatedCalls_hitCache() {
            // given — quota key Testing chỉ 100 lượt/giờ nên mỗi lần mở tab đều
            // gọi thẳng ra ngoài là không dùng được.
            when(klipy.fetchTrending(anyInt(), anyInt(), anyString()))
                    .thenReturn(new GifDtos.GifPage(List.of(), 1, false));

            service.trending(1, null, "user_1");
            service.trending(1, null, "user_2");
            service.trending(1, null, "user_3");

            verify(klipy, times(1)).fetchTrending(eq(1), eq(24), anyString());
        }

        @Test
        @DisplayName("Cùng từ khoá khác hoa/thường → dùng chung bản đã cache")
        void search_sameQueryDifferentCase_hitsCache() {
            when(klipy.search(anyString(), anyInt(), anyInt(), anyString()))
                    .thenReturn(new GifDtos.GifPage(List.of(), 1, false));

            service.search("Mèo", 1, null, "user_1");
            service.search("mèo", 1, null, "user_2");

            verify(klipy, times(1)).search(anyString(), anyInt(), anyInt(), anyString());
        }

        @Test
        @DisplayName("Trang khác nhau là bản ghi khác nhau — cuộn xuống vẫn nạp tiếp được")
        void trending_differentPages_areCachedSeparately() {
            when(klipy.fetchTrending(anyInt(), anyInt(), anyString()))
                    .thenReturn(new GifDtos.GifPage(List.of(), 1, true));

            service.trending(1, null, "user_1");
            service.trending(2, null, "user_1");

            verify(klipy).fetchTrending(eq(1), eq(24), anyString());
            verify(klipy).fetchTrending(eq(2), eq(24), anyString());
        }
    }

    @Nested
    @DisplayName("Chưa cấu hình API key")
    class NotConfigured {

        @Test
        @DisplayName("Thiếu key → 503 GIF_DISABLED cho mọi thao tác, không gọi ra ngoài")
        void anyOperation_withoutApiKey_returns503() {
            when(klipy.isConfigured()).thenReturn(false);

            assertThatThrownBy(() -> service.trending(1, null, "user_1"))
                    .isInstanceOf(ApiException.class)
                    .satisfies(ex -> assertThat(((ApiException) ex).getCode()).isEqualTo("GIF_DISABLED"));
            assertThat(service.isEnabled()).isFalse();
        }
    }

    private static AppProperties propsWithMaxSendBytes(long maxSendBytes) {
        var gif = new AppProperties.Gif("test-key", null, null, null, maxSendBytes);
        return new AppProperties(null, null, null, null, null, null,
                AppProperties.defaultRoom(), AppProperties.defaultAttachment(), gif);
    }

    private static AttachmentDtos.UploadResponse uploadResponse() {
        return new AttachmentDtos.UploadResponse(
                "att_1", "https://storage.test/att_1.gif", 0L,
                "image/gif", GIF_BYTES.length, "hello-hi-662.gif", 220, 220, null);
    }
}
