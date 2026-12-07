package com.example.chat.common;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

@DisplayName("UlidCreator — đổi ULID sang UUID")
class UlidCreatorTest {

    @Nested
    @DisplayName("toUuid")
    class ToUuid {

        @Test
        @DisplayName("ULID toàn số 0 → UUID toàn số 0")
        void toUuid_allZeros_returnsNilUuid() {
            assertThat(UlidCreator.toUuid("00000000000000000000000000"))
                    .isEqualTo(new UUID(0L, 0L));
        }

        @Test
        @DisplayName("ULID lớn nhất (7ZZZ…Z) → UUID toàn bit 1")
        void toUuid_maxUlid_returnsAllOnes() {
            assertThat(UlidCreator.toUuid("7ZZZZZZZZZZZZZZZZZZZZZZZZZ"))
                    .isEqualTo(UUID.fromString("ffffffff-ffff-ffff-ffff-ffffffffffff"));
        }

        @Test
        @DisplayName("ULID mẫu của đặc tả → đúng UUID mang cùng 128 bit")
        void toUuid_knownVector_matches() {
            // Cặp giá trị mẫu trong đặc tả ULID (github.com/ulid/spec).
            assertThat(UlidCreator.toUuid("01ARZ3NDEKTSV4RRFFQ69G5FAV"))
                    .isEqualTo(UUID.fromString("01563e3a-b5d3-d676-4c61-efb99302bd5b"));
        }

        @Test
        @DisplayName("Chữ thường và chữ hoa cho cùng một UUID")
        void toUuid_lowercase_sameAsUppercase() {
            assertThat(UlidCreator.toUuid("01arz3ndektsv4rrffq69g5fav"))
                    .isEqualTo(UlidCreator.toUuid("01ARZ3NDEKTSV4RRFFQ69G5FAV"));
        }

        @Test
        @DisplayName("Hai ULID khác nhau → hai UUID khác nhau")
        void toUuid_distinctUlids_distinctUuids() {
            String first = UlidCreator.nextUlid();
            String second = UlidCreator.nextUlid();

            assertThat(UlidCreator.toUuid(first)).isNotEqualTo(UlidCreator.toUuid(second));
        }

        @Test
        @DisplayName("Sai độ dài → IllegalArgumentException")
        void toUuid_wrongLength_throws() {
            assertThatThrownBy(() -> UlidCreator.toUuid("01ARZ3NDEK"))
                    .isInstanceOf(IllegalArgumentException.class);
        }

        @Test
        @DisplayName("Ký tự ngoài bảng mã (U) → IllegalArgumentException")
        void toUuid_invalidSymbol_throws() {
            assertThatThrownBy(() -> UlidCreator.toUuid("01ARZ3NDEKTSV4RRFFQ69G5FAU"))
                    .isInstanceOf(IllegalArgumentException.class);
        }

        @Test
        @DisplayName("Ký tự đầu lớn hơn 7 (vượt 128 bit) → IllegalArgumentException")
        void toUuid_overflow_throws() {
            assertThatThrownBy(() -> UlidCreator.toUuid("80000000000000000000000000"))
                    .isInstanceOf(IllegalArgumentException.class);
        }
    }
}
