package com.example.chat.user;

import com.example.chat.auth.AppJwtService;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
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

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class UserSearchControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private com.example.chat.chat.conversation.UserNicknameRepository nicknameRepo;

    private String aliceToken;
    private String aliceId;

    @BeforeEach
    void seed() {
        // Phải clean theo thứ tự FK: messages → members → conversations → users.
        // Nếu chạy chung suite với DmControllerIT, dữ liệu DM còn sót lại sẽ gây FK violation
        // khi delete users.
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        nicknameRepo.deleteAll();

        var alice = saveUser("alice", "Alice Nguyễn");
        aliceId = alice.getId();
        aliceToken = jwt.issue(aliceId, "alice");

        saveUser("anh", "An Nguyễn");
        saveUser("anna", "Anna Smith");
        saveUser("bob", "Bob Trần");
        saveUser("carol", "Carol Lê");
        saveUser("hanv", "Hà Nguyễn Văn");
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforsearchtests0000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("GET /api/users/search — Tài khoản bị khoá")
    class DeactivatedAccounts {

        @Test
        @DisplayName("Người bị khoá không lọt vào kết quả tìm kiếm")
        void deactivatedUser_isHiddenFromSearch() throws Exception {
            deactivate("bob");

            mvc.perform(get("/api/users/search").param("q", "bob")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("Mở khoá xong tìm lại thấy ngay")
        void reactivatedUser_appearsAgain() throws Exception {
            deactivate("bob");
            reactivate("bob");

            mvc.perform(get("/api/users/search").param("q", "bob")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].username").value("bob"));
        }

        private void deactivate(String username) {
            var user = userJpa.findByUsernameIgnoreCase(username).orElseThrow();
            user.setDeactivatedAt(Instant.now());
            userJpa.save(user);
        }

        private void reactivate(String username) {
            var user = userJpa.findByUsernameIgnoreCase(username).orElseThrow();
            user.setDeactivatedAt(null);
            userJpa.save(user);
        }
    }

    @Nested
    @DisplayName("GET /api/users/search — Tên gợi nhớ (kiểu Zalo)")
    class Nickname {

        /** Alice gọi Bob là "Sếp"; Bob giữ nguyên tên hiển thị "Bob Trần". */
        private String givenAliceCallsBobSep() {
            var bobId = userJpa.findByUsernameIgnoreCase("bob").orElseThrow().getId();
            nicknameRepo.save(new com.example.chat.chat.conversation.UserNicknameEntity(
                    aliceId, bobId, "Sếp"));
            return bobId;
        }

        @Test
        @DisplayName("Gõ TÊN GỢI NHỚ → tìm ra người đó, dù tên hiển thị hoàn toàn khác")
        void matchesByNickname() throws Exception {
            givenAliceCallsBobSep();

            mvc.perform(get("/api/users/search").param("q", "Sếp")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].username").value("bob"));
        }

        @Test
        @DisplayName("Kết quả hiển thị TÊN GỢI NHỚ, không phải tên hiển thị toàn cục")
        void showsNicknameInResult() throws Exception {
            givenAliceCallsBobSep();

            mvc.perform(get("/api/users/search").param("q", "bob")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].displayName").value("Sếp"));
        }

        @Test
        @DisplayName("Gõ TÊN GỐC vẫn tìm ra, kể cả khi đã đặt tên gợi nhớ khác")
        void stillMatchesByOriginalDisplayName() throws Exception {
            givenAliceCallsBobSep();

            mvc.perform(get("/api/users/search").param("q", "Bob Trần")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].username").value("bob"));
        }

        @Test
        @DisplayName("Tên gợi nhớ của NGƯỜI KHÁC không lọt vào kết quả của mình")
        void nicknameIsPrivateToItsOwner() throws Exception {
            var carolId = userJpa.findByUsernameIgnoreCase("carol").orElseThrow().getId();
            var bobId = userJpa.findByUsernameIgnoreCase("bob").orElseThrow().getId();
            // Carol gọi Bob là "Sếp" — Alice không được hưởng tên đó.
            nicknameRepo.save(new com.example.chat.chat.conversation.UserNicknameEntity(
                    carolId, bobId, "Sếp"));

            mvc.perform(get("/api/users/search").param("q", "Sếp")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }
    }

    @Nested
    @DisplayName("GET /api/users/search — Tìm bỏ dấu (accent-insensitive)")
    class AccentInsensitive {

        @Test
        @DisplayName("Gõ 'd' → gợi ý cả tên bắt đầu bằng 'D' lẫn 'Đ'")
        void dSuggestsBothDAndDStroke() throws Exception {
            saveUser("ducnm", "Đức Nguyễn");
            saveUser("dungtv", "Dũng Trần");

            mvc.perform(get("/api/users/search").param("q", "d")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[*].username",
                            org.hamcrest.Matchers.containsInAnyOrder("ducnm", "dungtv")));
        }

        @Test
        @DisplayName("Gõ không dấu 'duc nguyen' → khớp tên có dấu 'Đức Nguyễn'")
        void unaccentedQueryMatchesAccentedName() throws Exception {
            saveUser("ducnm", "Đức Nguyễn");

            mvc.perform(get("/api/users/search").param("q", "duc nguyen")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].username").value("ducnm"));
        }

        @Test
        @DisplayName("Gõ có dấu 'Đức' → khớp tên viết không dấu 'Duc Le' (chiều ngược lại)")
        void accentedQueryMatchesUnaccentedName() throws Exception {
            saveUser("duclv", "Duc Le");

            mvc.perform(get("/api/users/search").param("q", "Đức")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].username").value("duclv"));
        }

        @Test
        @DisplayName("Gõ không dấu 'nguyen' → khớp cả 'Nguyễn' của tên hiển thị")
        void unaccentedQueryMatchesDisplayNameSubstring() throws Exception {
            mvc.perform(get("/api/users/search").param("q", "nguyen")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[*].username",
                            org.hamcrest.Matchers.containsInAnyOrder("anh", "hanv")));
        }

        @Test
        @DisplayName("Tên gợi nhớ cũng khớp bỏ dấu: gõ 'sep' → ra người được đặt tên 'Sếp'")
        void nicknameMatchesWithoutAccents() throws Exception {
            var bobId = userJpa.findByUsernameIgnoreCase("bob").orElseThrow().getId();
            nicknameRepo.save(new com.example.chat.chat.conversation.UserNicknameEntity(
                    aliceId, bobId, "Sếp"));

            mvc.perform(get("/api/users/search").param("q", "sep")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].username").value("bob"));
        }
    }

    @Nested
    @DisplayName("GET /api/users/search — Happy path")
    class Happy {

        @Test
        @DisplayName("Tìm 'an' → khớp prefix username ('anh', 'anna') và tên hiển thị bỏ dấu chứa 'an' ('Bob Trần' → 'bob tran', 'Hà Nguyễn Văn' → 'ha nguyen van')")
        void prefixUsernameMatch() throws Exception {
            mvc.perform(get("/api/users/search")
                            .param("q", "an")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.query").value("an"))
                    .andExpect(jsonPath("$.items[*].username",
                            org.hamcrest.Matchers.containsInAnyOrder("anh", "anna", "bob", "hanv")));
        }

        @Test
        @DisplayName("Substring displayName 'Nguyễn' → khớp 'An Nguyễn', 'Hà Nguyễn Văn' (loại trừ Alice)")
        void substringDisplayMatch() throws Exception {
            mvc.perform(get("/api/users/search")
                            .param("q", "Nguyễn")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[*].username",
                            org.hamcrest.Matchers.containsInAnyOrder("anh", "hanv")));
        }

        @Test
        @DisplayName("Loại trừ chính người gọi khỏi kết quả")
        void excludesCaller() throws Exception {
            mvc.perform(get("/api/users/search")
                            .param("q", "alice")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("Kết quả sắp xếp theo username tăng dần")
        void orderedByUsername() throws Exception {
            mvc.perform(get("/api/users/search")
                            .param("q", "a")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].username").value("anh"))
                    .andExpect(jsonPath("$.items[1].username").value("anna"));
        }

        @Test
        @DisplayName("Query không match ai → trả items rỗng (không lỗi)")
        void noMatch() throws Exception {
            mvc.perform(get("/api/users/search")
                            .param("q", "zzzznosuchuser")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("Cap 20 kết quả: seed 25 user khớp → chỉ trả 20")
        void capsAt20() throws Exception {
            for (int i = 0; i < 25; i++) {
                String suffix = String.format("%03d", i);
                saveUser("zuser" + suffix, "Z User " + suffix);
            }

            mvc.perform(get("/api/users/search")
                            .param("q", "zuser")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(UserSearchService.RESULT_LIMIT));
        }
    }

    @Nested
    @DisplayName("Wildcard literal (FR-002 escape)")
    class WildcardLiteral {

        @Test
        @DisplayName("Query '%' không bypass filter — chỉ khớp record chứa literal '%'")
        void percentDoesNotMatchAll() throws Exception {
            saveUser("weird1", "100% Off Sale");

            mvc.perform(get("/api/users/search")
                            .param("q", "%")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].username").value("weird1"));
        }

        @Test
        @DisplayName("Query '_' không bypass filter — chỉ khớp record có literal '_' trong username/displayName")
        void underscoreOnlyMatchesLiteral() throws Exception {
            // username "foo_bar" có '_'; display "Stuff_Here" cũng có '_' → record này khớp.
            // Các user khác trong seed (alice, anh, anna, bob, carol, hanv) không chứa '_' →
            // nếu '_' bị treat như wildcard "1 ký tự bất kỳ" thì sẽ khớp gần tất cả 6 user — sai.
            saveUser("foo_bar", "Stuff_Here");

            mvc.perform(get("/api/users/search")
                            .param("q", "_")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].username").value("foo_bar"));
        }
    }

    @Nested
    @DisplayName("Validation 400")
    class Validation {

        @Test
        @DisplayName("Thiếu tham số 'q' → 400 VALIDATION_FAILED")
        void missingQ() throws Exception {
            mvc.perform(get("/api/users/search")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("Query rỗng → 400 VALIDATION_FAILED")
        void emptyQ() throws Exception {
            mvc.perform(get("/api/users/search")
                            .param("q", "")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("Query chỉ whitespace → 400 VALIDATION_FAILED")
        void whitespaceOnly() throws Exception {
            mvc.perform(get("/api/users/search")
                            .param("q", "   ")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("Query > 64 ký tự → 400 VALIDATION_FAILED")
        void tooLong() throws Exception {
            String tooLong = "a".repeat(65);
            mvc.perform(get("/api/users/search")
                            .param("q", tooLong)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }
    }

    @Nested
    @DisplayName("Auth 401")
    class Auth {

        @Test
        @DisplayName("Thiếu Authorization header → 401 UNAUTHENTICATED")
        void missingToken() throws Exception {
            mvc.perform(get("/api/users/search").param("q", "a"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }

        @Test
        @DisplayName("Token sai → 401 UNAUTHENTICATED")
        void invalidToken() throws Exception {
            mvc.perform(get("/api/users/search")
                            .param("q", "a")
                            .header("Authorization", "Bearer not-a-valid-jwt"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }
    }

    @Nested
    @DisplayName("GET /api/users/{userId}")
    class GetProfile {

        @Test
        @DisplayName("Lấy profile thành công bằng token hợp lệ → 200 OK")
        void getProfileSuccess() throws Exception {
            var bob = userJpa.findByUsernameIgnoreCase("bob")
                    .orElseThrow(() -> new AssertionError("Bob should exist"));

            mvc.perform(get("/api/users/" + bob.getId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.id").value(bob.getId()))
                    .andExpect(jsonPath("$.username").value("bob"))
                    .andExpect(jsonPath("$.displayName").value("Bob Trần"));
        }

        @Test
        @DisplayName("Lấy profile của ID không tồn tại → 404 NOT_FOUND")
        void getProfileNotFound() throws Exception {
            mvc.perform(get("/api/users/u_notexist123")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));
        }

        @Test
        @DisplayName("Lấy profile thiếu Authorization header → 401 UNAUTHENTICATED")
        void getProfileUnauthenticated() throws Exception {
            mvc.perform(get("/api/users/u_someuser"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }
    }
}
