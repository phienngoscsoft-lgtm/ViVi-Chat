package com.example.chat.chat.gif;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.attachment.AttachmentDtos;
import com.example.chat.common.ApiException;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Biên HTTP của tab GIF. {@link GifService} bị mock — kho GIF là dịch vụ ngoài,
 * test này chỉ kiểm hợp đồng của endpoint chứ không gọi mạng thật.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("GifController — tab GIF (kho KLIPY)")
class GifControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private AppJwtService jwt;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private GifService gifService;

    private String token;

    @BeforeEach
    void setUp() {
        // Các IT khác để lại hội thoại tham chiếu tới users qua FK created_by;
        // xóa thẳng users sẽ ném DataIntegrityViolation nên phải dọn từ bảng
        // con lên. CASCADE gỡ luôn messages/members của những hội thoại đó.
        jdbc.execute("TRUNCATE TABLE conversations CASCADE");
        userJpa.deleteAll();
        var userId = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        var user = userJpa.save(new UserEntity(userId, "nguoi-gui-gif",
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                "Người gửi GIF", Instant.now()));
        token = jwt.issue(user.getId(), user.getUsername());

        when(gifService.isEnabled()).thenReturn(true);
    }

    @Nested
    @DisplayName("GET /api/gifs/trending")
    class Trending {

        @Test
        @DisplayName("Token hợp lệ → 200 kèm danh sách GIF và cờ còn trang sau")
        void trending_validToken_returns200WithItems() throws Exception {
            when(gifService.trending(anyInt(), any(), anyString()))
                    .thenReturn(new GifDtos.GifPage(List.of(
                            new GifDtos.GifItem("hello-hi-662", "Hello",
                                    "https://static.klipy.test/sm.gif", 220, 220)), 1, true));

            mvc.perform(get("/api/gifs/trending").header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].slug").value("hello-hi-662"))
                    .andExpect(jsonPath("$.items[0].previewUrl").value("https://static.klipy.test/sm.gif"))
                    .andExpect(jsonPath("$.hasNext").value(true));
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void trending_missingToken_returns401() throws Exception {
            mvc.perform(get("/api/gifs/trending"))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Chưa cấu hình API key → 503 GIF_DISABLED")
        void trending_featureDisabled_returns503() throws Exception {
            when(gifService.trending(anyInt(), any(), anyString()))
                    .thenThrow(new ApiException(org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE,
                            "GIF_DISABLED", "Tính năng GIF chưa được cấu hình"));

            mvc.perform(get("/api/gifs/trending").header("Authorization", "Bearer " + token))
                    .andExpect(status().isServiceUnavailable())
                    .andExpect(jsonPath("$.error").value("GIF_DISABLED"));
        }
    }

    @Nested
    @DisplayName("GET /api/gifs/search")
    class Search {

        @Test
        @DisplayName("Có từ khoá → 200 kèm kết quả")
        void search_withQuery_returns200() throws Exception {
            when(gifService.search(anyString(), anyInt(), any(), anyString()))
                    .thenReturn(new GifDtos.GifPage(List.of(
                            new GifDtos.GifItem("meo-cuoi-1", "Mèo cười",
                                    "https://static.klipy.test/meo.gif", 220, 165)), 1, false));

            mvc.perform(get("/api/gifs/search").param("q", "mèo cười")
                            .header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].slug").value("meo-cuoi-1"))
                    .andExpect(jsonPath("$.hasNext").value(false));
        }

        @Test
        @DisplayName("Thiếu tham số q → 400")
        void search_missingQueryParam_returns400() throws Exception {
            mvc.perform(get("/api/gifs/search").header("Authorization", "Bearer " + token))
                    .andExpect(status().isBadRequest());
        }
    }

    @Nested
    @DisplayName("POST /api/gifs/{slug}/import")
    class ImportGif {

        @Test
        @DisplayName("Chọn GIF → 200 kèm attachment đã nằm trong kho lưu trữ của hệ thống")
        void importGif_validSlug_returnsAttachment() throws Exception {
            when(gifService.importToAttachment(anyString(), anyString()))
                    .thenReturn(new AttachmentDtos.UploadResponse(
                            "att_1", "https://storage.test/att_1.gif", 1_000L,
                            "image/gif", 314_884, "hello-hi-662.gif", 220, 220, null));

            mvc.perform(post("/api/gifs/hello-hi-662/import")
                            .header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.id").value("att_1"))
                    .andExpect(jsonPath("$.mime").value("image/gif"));
        }

        @Test
        @DisplayName("GIF đã bị gỡ khỏi kho → 404 GIF_NOT_FOUND")
        void importGif_removedGif_returns404() throws Exception {
            when(gifService.importToAttachment(anyString(), anyString()))
                    .thenThrow(ApiException.notFound("GIF_NOT_FOUND", "GIF không còn tồn tại"));

            mvc.perform(post("/api/gifs/da-bi-go/import")
                            .header("Authorization", "Bearer " + token))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("GIF_NOT_FOUND"));
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void importGif_missingToken_returns401() throws Exception {
            mvc.perform(post("/api/gifs/hello-hi-662/import"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("GET /api/gifs/config")
    class Config {

        @Test
        @DisplayName("Chưa cấu hình API key → enabled=false để client ẩn tab GIF")
        void config_withoutApiKey_returnsDisabled() throws Exception {
            when(gifService.isEnabled()).thenReturn(false);

            mvc.perform(get("/api/gifs/config").header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.enabled").value(false));
        }
    }
}
