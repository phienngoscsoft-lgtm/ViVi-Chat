package com.example.chat.common.ratelimit;

import com.example.chat.auth.AppJwtService;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.time.Duration;
import java.time.Instant;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Kiểm thử tích hợp Rate Limit Interceptor (RateLimitInterceptorIT)")
class RateLimitInterceptorIT {

    @Autowired private MockMvc mvc;
    @Autowired private RateLimiterRegistry registry;
    @Autowired private RateLimitInterceptor rateLimitInterceptor;
    
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private UserJpaRepository userJpa;
    
    @Autowired private AppJwtService jwt;

    private String aliceId;
    private String aliceToken;
    private String bobId;
    private String bobToken;

    @BeforeEach
    void setUp() {
        // Kích hoạt rate limiting riêng cho test suite này
        rateLimitInterceptor.setEnabled(true);
        registry.clear();

        // Xóa sạch DB theo đúng thứ tự FK
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice Nguyễn");
        aliceId = alice.getId();
        aliceToken = jwt.issue(aliceId, "alice");

        var bob = saveUser("bob", "Bob Trần");
        bobId = bob.getId();
        bobToken = jwt.issue(bobId, "bob");
    }

    @AfterEach
    void tearDown() {
        // Tắt rate limiting sau khi kết thúc test suite để tránh ảnh hưởng các bài test khác
        rateLimitInterceptor.setEnabled(false);
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforsearchtests0000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("Rate limit theo IP (IP-based Rate Limiting)")
    class IpRateLimiting {

        @Test
        @DisplayName("Gửi liên tiếp các yêu cầu đăng nhập từ cùng một IP vượt ngưỡng giới hạn -> Chặn bằng HTTP 429")
        void ipRateLimiting_tooManyRequests_returns429() throws Exception {
            // Gửi 5 request login không hợp lệ từ cùng IP 1.2.3.4 (giới hạn là 5 req/phút)
            for (int i = 0; i < 5; i++) {
                mvc.perform(post("/api/auth/login")
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("{\"username\":\"invalid\",\"password\":\"invalid\"}")
                                .with(req -> {
                                    req.setRemoteAddr("1.2.3.4");
                                    return req;
                                }))
                        .andExpect(status().isUnauthorized()); // unauthenticated vì account không khớp, không phải 429
            }

            // Lần thứ 6 từ cùng IP 1.2.3.4 phải bị chặn bởi HTTP 429
            mvc.perform(post("/api/auth/login")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"username\":\"invalid\",\"password\":\"invalid\"}")
                            .with(req -> {
                                req.setRemoteAddr("1.2.3.4");
                                return req;
                            }))
                    .andExpect(status().isTooManyRequests())
                    .andExpect(jsonPath("$.error").value("TOO_MANY_REQUESTS"))
                    .andExpect(jsonPath("$.message").value("Too many requests. Please try again later."));

            // Nhưng IP 1.2.3.5 khác vẫn gửi đi được bình thường
            mvc.perform(post("/api/auth/login")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"username\":\"invalid\",\"password\":\"invalid\"}")
                            .with(req -> {
                                req.setRemoteAddr("1.2.3.5");
                                return req;
                            }))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("SEC-04: Giả mạo X-Forwarded-For khác nhau mỗi request từ cùng một IP thật -> vẫn bị chặn 429 (không bypass)")
        void ipRateLimiting_spoofedXForwardedFor_stillBlockedByRealIp() throws Exception {
            // given — kẻ tấn công ở IP thật 9.9.9.9 cố né rate-limit bằng cách đổi XFF giả mỗi lần
            for (int i = 0; i < 5; i++) {
                String forgedXff = "10.0.0." + i;
                mvc.perform(post("/api/auth/login")
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("{\"username\":\"invalid\",\"password\":\"invalid\"}")
                                .header("X-Forwarded-For", forgedXff)
                                .with(req -> {
                                    req.setRemoteAddr("9.9.9.9");
                                    return req;
                                }))
                        .andExpect(status().isUnauthorized());
            }

            // when / then — request thứ 6 vẫn đổi XFF giả nhưng cùng IP thật 9.9.9.9 → phải 429.
            // Nếu key vẫn lấy từ XFF (lỗ hổng cũ) thì đây là bucket mới và sẽ KHÔNG bị chặn.
            mvc.perform(post("/api/auth/login")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"username\":\"invalid\",\"password\":\"invalid\"}")
                            .header("X-Forwarded-For", "10.0.0.99")
                            .with(req -> {
                                req.setRemoteAddr("9.9.9.9");
                                return req;
                            }))
                    .andExpect(status().isTooManyRequests())
                    .andExpect(jsonPath("$.error").value("TOO_MANY_REQUESTS"));
        }
    }

    @Nested
    @DisplayName("Rate limit theo User (User-based Rate Limiting)")
    class UserRateLimiting {

        @Test
        @DisplayName("Gửi liên tiếp các yêu cầu tìm kiếm từ một User vượt ngưỡng giới hạn -> Chặn bằng HTTP 429")
        void userRateLimiting_tooManyRequests_returns429() throws Exception {
            // Gửi 15 request search hợp lệ từ Alice (giới hạn 15 req/phút)
            for (int i = 0; i < 15; i++) {
                mvc.perform(get("/api/search")
                                .param("q", "hello")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk());
            }

            // Lần thứ 16 Alice gửi phải bị chặn bởi HTTP 429
            mvc.perform(get("/api/search")
                            .param("q", "hello")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isTooManyRequests())
                    .andExpect(jsonPath("$.error").value("TOO_MANY_REQUESTS"));

            // Bob vẫn search bình thường
            mvc.perform(get("/api/search")
                            .param("q", "hello")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk());
        }
    }

    @Nested
    @DisplayName("Dọn dẹp Bucket hết hạn (Bucket Cleanup)")
    class BucketCleanup {

        @Test
        @DisplayName("Kích hoạt dọn dẹp -> Xóa các bucket không hoạt động lâu ngày và giữ lại các bucket mới")
        void cleanup_staleBuckets_removesOldAndKeepsNew() {
            registry.tryAcquire("key1", 5, 5, 60, Instant.now().minus(Duration.ofMinutes(70)));
            registry.tryAcquire("key2", 5, 5, 60, Instant.now());

            assertThat(registry.size()).isEqualTo(2);

            registry.cleanup(Instant.now());

            // key1 đã không hoạt động hơn 1 tiếng nên bị dọn dẹp, key2 được giữ lại
            assertThat(registry.size()).isEqualTo(1);
        }
    }
}
