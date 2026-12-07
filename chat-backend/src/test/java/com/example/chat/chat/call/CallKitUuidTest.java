package com.example.chat.chat.call;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

@DisplayName("CallKitUuid — UUID của cuộc gọi cho CallKit (iOS)")
class CallKitUuidTest {

    @Test
    @DisplayName("call_<ULID> → UUID mang đúng 128 bit của ULID")
    void fromCallId_validCallId_returnsUuidOfUlid() {
        // Phải trùng giá trị mà app Flutter tính ở test/services/callkit_call_id_test.dart
        assertThat(CallKitUuid.fromCallId("call_01ARZ3NDEKTSV4RRFFQ69G5FAV"))
                .isEqualTo("01563e3a-b5d3-d676-4c61-efb99302bd5b");
    }

    @Test
    @DisplayName("Thiếu tiền tố call_ → IllegalArgumentException")
    void fromCallId_missingPrefix_throws() {
        assertThatThrownBy(() -> CallKitUuid.fromCallId("01ARZ3NDEKTSV4RRFFQ69G5FAV"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    @DisplayName("Phần sau tiền tố không phải ULID → IllegalArgumentException")
    void fromCallId_notUlid_throws() {
        assertThatThrownBy(() -> CallKitUuid.fromCallId("call_01ABC"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    @DisplayName("callId null → IllegalArgumentException")
    void fromCallId_null_throws() {
        assertThatThrownBy(() -> CallKitUuid.fromCallId(null))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
