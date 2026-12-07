package com.example.chat.chat.sticker.personal;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.attachment.StorageClient;
import com.example.chat.common.ApiException;
import com.example.chat.common.TestImages;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import reactor.core.publisher.Mono;

import java.awt.Color;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 039 — Giới hạn 100 sticker / 30 lượt mỗi ngày (FR-019/020/021). Hạ trần còn
 * 3 / 4 để kiểm biên mà không phải tạo 100 ảnh.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@TestPropertySource(properties = {
        "app.personal-sticker.max-active-per-user=3",
        "app.personal-sticker.daily-create-limit=4"
})
@DisplayName("Sticker cá nhân — giới hạn số lượng và lượt trong ngày")
class PersonalStickerLimitsIT {

    private static final ZoneId QUOTA_ZONE = ZoneId.of("Asia/Ho_Chi_Minh");
    private static final String USERNAME_PREFIX = "limits-";

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private AppJwtService jwt;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private PersonalStickerService service;

    @MockBean private StorageClient storage;
    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String aliceToken;

    @BeforeEach
    void setUp() {
        cleanDatabase();
        // Tên riêng của lớp test: DB test dùng chung, user "alice" của IT khác có thể còn đó.
        String username = USERNAME_PREFIX + UUID.randomUUID().toString().substring(0, 8);
        aliceId = userJpa.save(new UserEntity("u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                username, "$2a$10$dummyhashforditests000000000000000000000000000000000",
                "Alice", Instant.now())).getId();
        aliceToken = jwt.issue(aliceId, username);
        when(storage.upload(anyString(), any(byte[].class), anyString()))
                .thenAnswer(invocation -> "http://localhost:9000/chat-attachments/" + invocation.getArgument(0));
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @AfterEach
    void tearDown() {
        cleanDatabase();
    }

    @Test
    @DisplayName("Đã có 3/3 sticker → tạo thêm bị 409 STICKER_COLLECTION_FULL, không trừ lượt")
    void shouldReject_whenCollectionIsFull() throws Exception {
        // FR-019
        for (int i = 0; i < 3; i++) {
            upload(distinctImage(i)).andExpect(status().isOk());
        }

        upload(distinctImage(3))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.error").value("STICKER_COLLECTION_FULL"));
        assertThat(usedOn(today())).isEqualTo(3);
    }

    @Test
    @DisplayName("Xoá bớt thì tạo lại được, nhưng lượt thứ 5 trong ngày bị 429 STICKER_DAILY_LIMIT")
    void shouldReject_whenDailyLimitReached_evenAfterDeleting() throws Exception {
        // FR-020: xoá không trả lại lượt
        List<String> created = new ArrayList<>();
        for (int i = 0; i < 3; i++) {
            created.add(stickerIdOf(upload(distinctImage(i)).andExpect(status().isOk())));
        }
        deleteSticker(created.get(0));
        upload(distinctImage(3)).andExpect(status().isOk());   // lượt thứ 4
        deleteSticker(created.get(1));

        upload(distinctImage(4))
                .andExpect(status().isTooManyRequests())
                .andExpect(jsonPath("$.error").value("STICKER_DAILY_LIMIT"));
    }

    @Test
    @DisplayName("10 lượt tạo đồng thời khi còn 3 chỗ → đúng 3 thành công, không bao giờ vượt trần")
    void shouldNeverExceedLimits_whenRequestsAreConcurrent() throws Exception {
        // FR-021, SC-009
        ExecutorService pool = Executors.newFixedThreadPool(10);
        var start = new CountDownLatch(1);
        List<Future<Boolean>> outcomes = new ArrayList<>();
        try {
            for (int i = 0; i < 10; i++) {
                byte[] image = distinctImage(i);
                outcomes.add(pool.submit(() -> {
                    start.await();
                    try {
                        service.createFromUpload(aliceId, image);
                        return true;
                    } catch (ApiException rejected) {
                        return false;
                    }
                }));
            }
            start.countDown();

            int succeeded = 0;
            for (Future<Boolean> outcome : outcomes) {
                if (outcome.get(60, TimeUnit.SECONDS)) {
                    succeeded++;
                }
            }

            assertThat(succeeded).isEqualTo(3);
            assertThat(activeCount()).isEqualTo(3);
            assertThat(usedOn(today())).isEqualTo(3);
        } finally {
            pool.shutdownNow();
        }
    }

    @Test
    @DisplayName("Lượt của hôm qua không tính và bị dọn khi tạo sticker hôm nay")
    void shouldIgnoreAndPrunePreviousDays_whenCreatingToday() throws Exception {
        // FR-020: sang ngày mới đếm lại từ 0
        LocalDate yesterday = today().minusDays(1);
        jdbc.update("INSERT INTO personal_sticker_daily_usage (user_id, usage_date, used_count) VALUES (?, ?, 4)",
                aliceId, yesterday);

        upload(distinctImage(0))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.quota.usedToday").value(1));

        assertThat(usedOn(yesterday)).as("dòng hôm qua đã bị dọn").isZero();
    }

    private ResultActions upload(byte[] image) throws Exception {
        return mvc.perform(multipart("/api/stickers/mine")
                .file(new MockMultipartFile("file", "s.jpg", "image/jpeg", image))
                .header("Authorization", "Bearer " + aliceToken));
    }

    private void deleteSticker(String stickerId) throws Exception {
        mvc.perform(delete("/api/stickers/mine/" + stickerId).header("Authorization", "Bearer " + aliceToken))
                .andExpect(status().isNoContent());
    }

    private String stickerIdOf(ResultActions result) throws Exception {
        return json.readTree(result.andReturn().getResponse().getContentAsString())
                .get("sticker").get("id").asText();
    }

    /** Mỗi chỉ số một màu → mỗi ảnh một hash, không rơi vào nhánh "đã có sẵn". */
    private static byte[] distinctImage(int index) {
        return TestImages.solid(300, 300, new Color(20 * index, 255 - 20 * index, 90), "jpg");
    }

    private static LocalDate today() {
        return LocalDate.now(QUOTA_ZONE);
    }

    private int activeCount() {
        Integer count = jdbc.queryForObject(
                "SELECT count(*) FROM stickers WHERE owner_user_id = ? AND hidden_at IS NULL", Integer.class, aliceId);
        return count == null ? 0 : count;
    }

    private int usedOn(LocalDate date) {
        List<Integer> counts = jdbc.queryForList(
                "SELECT used_count FROM personal_sticker_daily_usage WHERE user_id = ? AND usage_date = ?",
                Integer.class, aliceId, date);
        return counts.isEmpty() ? 0 : counts.get(0);
    }

    private void cleanDatabase() {
        jdbc.update("DELETE FROM stickers WHERE owner_user_id IS NOT NULL");
        jdbc.update("DELETE FROM sticker_images");
        jdbc.update("DELETE FROM personal_sticker_daily_usage");
        jdbc.update("DELETE FROM users WHERE username LIKE ?", USERNAME_PREFIX + "%");
    }
}
