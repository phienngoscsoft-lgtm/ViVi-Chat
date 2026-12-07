package com.example.chat.chat.sticker;

import com.example.chat.auth.AppJwtService;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.time.Instant;
import java.util.UUID;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 011 — Integration test {@link StickerController} qua MockMvc với
 * Postgres test container (auto-cấu hình bởi profile `test`).
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class StickerControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private AppJwtService jwt;
    @Autowired private StickerPackRepository packRepo;
    @Autowired private StickerRepository stickerRepo;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;

    private String aliceToken;

    @BeforeEach
    void setUp() {
        // Clean theo thứ tự FK: messages → members → conversations → stickers → packs → users.
        // (Test khác cùng JVM có thể đã tạo conversations với created_by trỏ về users).
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        stickerRepo.deleteAll();
        packRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice");
        aliceToken = jwt.issue(alice.getId(), alice.getUsername());

        var packActive = packRepo.save(new StickerPackEntity(
                "sp_active", "cuteness", "Cuteness",
                "http://localhost:9000/chat-attachments/sticker/cuteness/01.png",
                1, true, 1, Instant.now()));
        var packDisabled = packRepo.save(new StickerPackEntity(
                "sp_old", "old", "Old Pack",
                "http://localhost:9000/chat-attachments/sticker/old/01.png",
                2, false, 1, Instant.now()));

        // 2 sticker trong pack active
        stickerRepo.save(new StickerEntity(
                "st_active_1", packActive.getId(), 0,
                "http://localhost:9000/chat-attachments/sticker/cuteness/01.png",
                "image/png", 256, 256, Instant.now()));
        stickerRepo.save(new StickerEntity(
                "st_active_2", packActive.getId(), 1,
                "http://localhost:9000/chat-attachments/sticker/cuteness/02.png",
                "image/png", 256, 256, Instant.now()));
        // 1 sticker trong pack disable — không lộ qua catalog
        stickerRepo.save(new StickerEntity(
                "st_old_1", packDisabled.getId(), 0,
                "http://localhost:9000/chat-attachments/sticker/old/01.png",
                "image/png", 256, 256, Instant.now()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("GET /api/stickers/packs")
    class ListPacks {

        @Test
        @DisplayName("Có JWT → 200, chỉ trả pack active (filter pack disable)")
        void listsOnlyActivePacks() throws Exception {
            mvc.perform(get("/api/stickers/packs")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].slug").value("cuteness"))
                    .andExpect(jsonPath("$.items[0].stickerCount").value(2));
        }

        @Test
        @DisplayName("Thiếu JWT → 401")
        void unauthorizedWithoutToken() throws Exception {
            mvc.perform(get("/api/stickers/packs"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("GET /api/stickers/packs/{packId}")
    class GetPack {

        @Test
        @DisplayName("Pack active có JWT → 200, kèm danh sách sticker theo sort_order")
        void detailActivePack() throws Exception {
            mvc.perform(get("/api/stickers/packs/sp_active")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pack.slug").value("cuteness"))
                    .andExpect(jsonPath("$.stickers.length()").value(2))
                    .andExpect(jsonPath("$.stickers[0].id").value("st_active_1"))
                    .andExpect(jsonPath("$.stickers[1].id").value("st_active_2"))
                    .andExpect(jsonPath("$.stickers[0].personal").value(false));
        }

        @Test
        @DisplayName("Tìm theo slug active → 200")
        void detailBySlug() throws Exception {
            mvc.perform(get("/api/stickers/packs/cuteness")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pack.id").value("sp_active"));
        }

        @Test
        @DisplayName("Pack disable (sp_old) → 404 (catalog filter)")
        void disabledPackReturns404() throws Exception {
            mvc.perform(get("/api/stickers/packs/sp_old")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Pack không tồn tại → 404")
        void notFound() throws Exception {
            mvc.perform(get("/api/stickers/packs/sp_nope")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Thiếu JWT → 401")
        void unauthorizedWithoutToken() throws Exception {
            mvc.perform(get("/api/stickers/packs/sp_active"))
                    .andExpect(status().isUnauthorized());
        }
    }
}
