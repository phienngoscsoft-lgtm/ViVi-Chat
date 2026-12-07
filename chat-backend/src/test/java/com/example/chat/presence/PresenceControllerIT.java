package com.example.chat.presence;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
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
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.time.Instant;
import java.util.Set;
import java.util.UUID;
import java.util.stream.IntStream;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("PresenceController — trạng thái hoạt động (feature 036)")
class PresenceControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private UserPresenceRegistry registry;
    @Autowired private ConversationPeerCache peerCache;

    @MockBean private CentrifugoClient centrifugoClient;

    private String nguoiXemId;
    private String banBeId;
    private String nguoiLaId;
    private String nguoiXemToken;

    @BeforeEach
    void setUp() {
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();
        registry.evictOlderThan(Instant.now().plusSeconds(60));

        var nguoiXem = saveUser("nguoixem", "Người xem");
        var banBe = saveUser("banbe", "Bạn bè");
        var nguoiLa = saveUser("nguoila", "Người lạ");
        nguoiXemId = nguoiXem.getId();
        banBeId = banBe.getId();
        nguoiLaId = nguoiLa.getId();
        nguoiXemToken = jwt.issue(nguoiXemId, "nguoixem");

        // Người xem và bạn bè có một hội thoại chung; người lạ thì không.
        var dm = conversationRepo.save(new ConversationEntity(
                "c_" + shortId(), "dm", null, null, nguoiXemId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(dm.getId(), nguoiXemId, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(dm.getId(), banBeId, "member", Instant.now()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + shortId();
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private String shortId() {
        return UUID.randomUUID().toString().replace("-", "").substring(0, 12);
    }

    @Nested
    @DisplayName("GET /api/presence")
    class LayTrangThai {

        @Test
        @DisplayName("Bạn bè vừa được ghi nhận online → 200 kèm online=true và mốc thời gian")
        void shouldReturnOnline_whenPeerRecentlySeen() throws Exception {
            // FR-002: mọi thiết bị hỏi cùng endpoint này nên nhận cùng câu trả lời
            registry.markOnline(Set.of(banBeId), Instant.now());

            mvc.perform(get("/api/presence").param("userIds", banBeId)
                            .header("Authorization", "Bearer " + nguoiXemToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].userId").value(banBeId))
                    .andExpect(jsonPath("$.items[0].online").value(true))
                    .andExpect(jsonPath("$.items[0].lastActiveAt").isNotEmpty())
                    .andExpect(jsonPath("$.serverTime").isNotEmpty());
        }

        @Test
        @DisplayName("Bạn bè chưa từng được ghi nhận → 200 với online=false và mốc null")
        void shouldReturnNoData_whenPeerNeverSeen() throws Exception {
            // FR-009
            mvc.perform(get("/api/presence").param("userIds", banBeId)
                            .header("Authorization", "Bearer " + nguoiXemToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].online").value(false))
                    .andExpect(jsonPath("$.items[0].lastActiveAt").doesNotExist());
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void shouldReturn401_whenAuthorizationHeaderMissing() throws Exception {
            mvc.perform(get("/api/presence").param("userIds", banBeId))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("userIds rỗng → 400 VALIDATION_FAILED")
        void shouldReturn400_whenUserIdsIsEmpty() throws Exception {
            mvc.perform(get("/api/presence").param("userIds", "")
                            .header("Authorization", "Bearer " + nguoiXemToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("Vượt số userIds tối đa → 400 VALIDATION_FAILED")
        void shouldReturn400_whenBatchTooLarge() throws Exception {
            String quaNhieuId = IntStream.range(0, 201)
                    .mapToObj(i -> "u_" + i)
                    .reduce((a, b) -> a + "," + b)
                    .orElseThrow();

            mvc.perform(get("/api/presence").param("userIds", quaNhieuId)
                            .header("Authorization", "Bearer " + nguoiXemToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }
    }

    @Nested
    @DisplayName("Riêng tư")
    class RiengTu {

        @Test
        @DisplayName("Hỏi người lạ ĐANG online → trả về y hệt người chưa từng hoạt động")
        void shouldHideStatus_whenAskingAboutStranger() throws Exception {
            // SC-010 / FR-022: người lạ đang online mà lộ ra là đã rò rỉ.
            // Phản hồi phải không phân biệt được với người chưa từng hoạt động.
            registry.markOnline(Set.of(nguoiLaId), Instant.now());

            mvc.perform(get("/api/presence").param("userIds", nguoiLaId)
                            .header("Authorization", "Bearer " + nguoiXemToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].online").value(false))
                    .andExpect(jsonPath("$.items[0].lastActiveAt").doesNotExist());
        }

        @Test
        @DisplayName("Hỏi lẫn bạn bè và người lạ → chỉ bạn bè lộ trạng thái thật")
        void shouldFilterOnlyStrangers_whenAskingAboutBoth() throws Exception {
            // FR-021
            registry.markOnline(Set.of(banBeId, nguoiLaId), Instant.now());

            mvc.perform(get("/api/presence").param("userIds", banBeId + "," + nguoiLaId)
                            .header("Authorization", "Bearer " + nguoiXemToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].online").value(true))
                    .andExpect(jsonPath("$.items[1].online").value(false));
        }
    }
}
