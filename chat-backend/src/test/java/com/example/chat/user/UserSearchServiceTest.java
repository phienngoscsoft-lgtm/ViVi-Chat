package com.example.chat.user;

import com.example.chat.common.ApiException;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.Pageable;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@DisplayName("UserSearchService")
class UserSearchServiceTest {

    private final UserSearchRepository repo = mock(UserSearchRepository.class);
    private final com.example.chat.avatar.AvatarProperties avatarProperties = mock(com.example.chat.avatar.AvatarProperties.class);
    private final com.example.chat.chat.conversation.UserNicknameRepository nicknameRepo =
            mock(com.example.chat.chat.conversation.UserNicknameRepository.class);
    private final UserSearchService service = new UserSearchService(
            repo, avatarProperties, new ViewerFacingNames(nicknameRepo));

    {
        when(avatarProperties.publicBaseUrl()).thenReturn("http://localhost:9000/avatars");
    }

    @Nested
    @DisplayName("Validate input query")
    class Validate {

        @Test
        @DisplayName("Query null → 400 VALIDATION_FAILED")
        void rejectsNull() {
            assertThatThrownBy(() -> service.search(null, "u_viewer"))
                    .isInstanceOf(ApiException.class)
                    .hasMessageContaining("1-64 ký tự");
        }

        @Test
        @DisplayName("Query rỗng → 400 VALIDATION_FAILED")
        void rejectsEmpty() {
            assertThatThrownBy(() -> service.search("", "u_viewer"))
                    .isInstanceOf(ApiException.class);
        }

        @Test
        @DisplayName("Query chỉ có khoảng trắng → 400 VALIDATION_FAILED")
        void rejectsWhitespaceOnly() {
            assertThatThrownBy(() -> service.search("    ", "u_viewer"))
                    .isInstanceOf(ApiException.class);
        }

        @Test
        @DisplayName("Query dài > 64 ký tự (sau trim) → 400 VALIDATION_FAILED")
        void rejectsTooLong() {
            String tooLong = "a".repeat(65);
            assertThatThrownBy(() -> service.search(tooLong, "u_viewer"))
                    .isInstanceOf(ApiException.class)
                    .hasMessageContaining("1-64 ký tự");
        }

        @Test
        @DisplayName("Query có khoảng trắng đầu/cuối được trim trước khi check độ dài")
        void trimsBeforeLengthCheck() {
            // 64 ký tự non-space giữa 4 khoảng trắng → vẫn hợp lệ sau trim
            String padded = "  " + "a".repeat(64) + "  ";
            when(repo.search(anyString(), anyString(), anyString(), any())).thenReturn(List.of());

            var resp = service.search(padded, "u_viewer");

            assertThat(resp.query()).isEqualTo("a".repeat(64));
        }
    }

    @Nested
    @DisplayName("Escape ký tự đặc biệt LIKE (escape char = '!')")
    class EscapeLike {

        @Test
        @DisplayName("Dấu chấm than trong query → escape thành '!!' (phải escape đầu tiên)")
        void escapesBang() {
            assertThat(UserSearchService.escapeLikePattern("a!b")).isEqualTo("a!!b");
        }

        @Test
        @DisplayName("Phần trăm trong query → escape thành '!%'")
        void escapesPercent() {
            assertThat(UserSearchService.escapeLikePattern("100%off")).isEqualTo("100!%off");
        }

        @Test
        @DisplayName("Underscore trong query → escape thành '!_'")
        void escapesUnderscore() {
            assertThat(UserSearchService.escapeLikePattern("my_user")).isEqualTo("my!_user");
        }

        @Test
        @DisplayName("Pattern truyền xuống repo giữ NGUYÊN hoa/thường và dấu — chỉ escape + thêm wildcard")
        void buildsCorrectPatternsForRepo() {
            when(repo.search(anyString(), anyString(), anyString(), any())).thenReturn(List.of());

            service.search("MY_Đức", "u_viewer");

            ArgumentCaptor<String> userPat = ArgumentCaptor.forClass(String.class);
            ArgumentCaptor<String> dispPat = ArgumentCaptor.forClass(String.class);
            verify(repo).search(eq("u_viewer"), userPat.capture(), dispPat.capture(), any(Pageable.class));

            // Hạ chữ thường và bỏ dấu là việc của `search_normalize()` trong SQL —
            // làm trước ở đây thì hai vế của phép so khớp đi qua hai cách chuẩn
            // hoá khác nhau.
            assertThat(userPat.getValue()).isEqualTo("MY!_Đức%");
            assertThat(dispPat.getValue()).isEqualTo("%MY!_Đức%");
        }
    }

    @Nested
    @DisplayName("Happy path")
    class Happy {

        @Test
        @DisplayName("Query hợp lệ → forward đúng viewerId + trả về list từ repo + echo lại query đã trim")
        void forwardsArgsAndReturnsList() {
            var alice = new UserEntity("u_alice", "alice", "pass", "Alice Nguyễn", java.time.Instant.now());
            var bob = new UserEntity("u_bob", "bob", "pass", "Bob Trần", java.time.Instant.now());
            when(repo.search(eq("u_viewer"), eq("a%"), eq("%a%"), any(Pageable.class)))
                    .thenReturn(List.of(alice, bob));

            var resp = service.search("  a  ", "u_viewer");

            assertThat(resp.query()).isEqualTo("a");
            assertThat(resp.items()).containsExactly(
                    new UserSummary("u_alice", "alice", "Alice Nguyễn"),
                    new UserSummary("u_bob", "bob", "Bob Trần")
            );
        }

        @Test
        @DisplayName("Pageable truyền xuống repo có size = RESULT_LIMIT (20)")
        void sendsRightPageSize() {
            when(repo.search(anyString(), anyString(), anyString(), any())).thenReturn(List.of());

            service.search("a", "u_viewer");

            ArgumentCaptor<Pageable> pageCap = ArgumentCaptor.forClass(Pageable.class);
            verify(repo).search(anyString(), anyString(), anyString(), pageCap.capture());
            assertThat(pageCap.getValue().getPageSize()).isEqualTo(UserSearchService.RESULT_LIMIT);
            assertThat(pageCap.getValue().getPageNumber()).isZero();
        }
    }
}
