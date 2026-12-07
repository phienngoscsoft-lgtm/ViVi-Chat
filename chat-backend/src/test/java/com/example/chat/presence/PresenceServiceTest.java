package com.example.chat.presence;

import com.example.chat.presence.PresenceDtos.UserPresenceDto;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.List;
import java.util.Set;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

@DisplayName("PresenceService — suy trạng thái hoạt động (feature 036)")
class PresenceServiceTest {

    private static final String NGUOI_XEM = "u_nguoi_xem";
    private static final String BAN_BE = "u_ban_be";
    private static final String NGUOI_LA = "u_nguoi_la";

    private static final int CHU_KY_QUET_MS = 20_000;
    private static final int KHOANG_AN_HAN_GIAY = 60;

    private UserPresenceRegistry registry;
    private ConversationPeerCache peerCache;
    private PresenceService service;

    @BeforeEach
    void setUp() {
        registry = new UserPresenceRegistry();
        peerCache = mock(ConversationPeerCache.class);
        when(peerCache.peersOf(any())).thenReturn(Set.of(BAN_BE));
        service = new PresenceService(registry, peerCache, presenceProps());
    }

    private static PresenceProperties presenceProps() {
        return new PresenceProperties(CHU_KY_QUET_MS, KHOANG_AN_HAN_GIAY, 30, 200, 60);
    }

    private UserPresenceDto trangThaiCua(String userId) {
        List<UserPresenceDto> items = service.presenceFor(NGUOI_XEM, List.of(userId)).items();
        return items.get(0);
    }

    @Nested
    @DisplayName("Suy trạng thái đang hoạt động")
    class SuyTrangThai {

        @Test
        @DisplayName("Mốc nằm trong khoảng ân hạn → đang hoạt động")
        void shouldReportOnline_whenWithinGracePeriod() {
            // FR-007: còn trong khoảng ân hạn thì vẫn coi là đang mở ứng dụng
            registry.markOnline(Set.of(BAN_BE), Instant.now().minusSeconds(5));

            assertThat(trangThaiCua(BAN_BE).online()).isTrue();
        }

        @Test
        @DisplayName("Mốc đã quá khoảng ân hạn → đã rời đi nhưng vẫn trả mốc để hiện 'Truy cập N phút trước'")
        void shouldReportOfflineWithTimestamp_whenBeyondGracePeriod() {
            // FR-008: ngoài khoảng ân hạn phải còn mốc thì mới hiện được khoảng thời gian
            Instant roiDiLuc = Instant.now().minusSeconds(KHOANG_AN_HAN_GIAY + 300);
            registry.markOnline(Set.of(BAN_BE), roiDiLuc);

            UserPresenceDto trangThai = trangThaiCua(BAN_BE);

            assertThat(trangThai.online()).isFalse();
            assertThat(trangThai.lastActiveAt()).isEqualTo(roiDiLuc);
        }

        @Test
        @DisplayName("Chưa từng được ghi nhận → đã rời đi và không có mốc")
        void shouldReportNoData_whenNeverSeen() {
            // FR-009: không bịa mốc thời gian khi không có dữ liệu
            UserPresenceDto trangThai = trangThaiCua(BAN_BE);

            assertThat(trangThai.online()).isFalse();
            assertThat(trangThai.lastActiveAt()).isNull();
        }

        @Test
        @DisplayName("Hỏi trùng một userId nhiều lần → chỉ trả về một mục")
        void shouldDeduplicate_whenSameUserIdRequestedTwice() {
            registry.markOnline(Set.of(BAN_BE), Instant.now());

            var response = service.presenceFor(NGUOI_XEM, List.of(BAN_BE, BAN_BE, BAN_BE));

            assertThat(response.items()).hasSize(1);
        }
    }

    @Nested
    @DisplayName("Khoảng ân hạn")
    class KhoangAnHan {

        @Test
        @DisplayName("Vắng mặt ở đúng MỘT lượt quét → vẫn đang hoạt động, không nhấp nháy")
        void shouldStayOnline_whenMissingFromExactlyOneScan() {
            // SC-004: một lượt quét trượt không được làm trạng thái nhảy
            registry.markOnline(Set.of(BAN_BE), Instant.now().minusMillis(CHU_KY_QUET_MS + 1000));

            assertThat(trangThaiCua(BAN_BE).online())
                    .as("khoảng ân hạn 60s phải che được một chu kỳ quét 20s bị trượt")
                    .isTrue();
        }

        @Test
        @DisplayName("Vắng mặt quá khoảng ân hạn → mới chuyển sang đã rời đi")
        void shouldGoOffline_whenMissingBeyondGracePeriod() {
            registry.markOnline(Set.of(BAN_BE), Instant.now().minusSeconds(KHOANG_AN_HAN_GIAY + 1));

            assertThat(trangThaiCua(BAN_BE).online()).isFalse();
        }
    }

    @Nested
    @DisplayName("Lọc riêng tư")
    class LocRiengTu {

        @Test
        @DisplayName("Người có hội thoại chung → trả trạng thái thật")
        void shouldReturnRealStatus_whenSharesConversation() {
            // FR-021
            registry.markOnline(Set.of(BAN_BE), Instant.now());

            assertThat(trangThaiCua(BAN_BE).online()).isTrue();
        }

        @Test
        @DisplayName("Người lạ ĐANG online → vẫn trả về như chưa từng hoạt động")
        void shouldHideStatus_whenStrangerIsActuallyOnline() {
            // FR-022: đây là phép thử thật của quy tắc — người lạ đang online mà
            // vẫn lộ ra thì chính là kênh rò rỉ cần chặn
            registry.markOnline(Set.of(NGUOI_LA), Instant.now());

            UserPresenceDto trangThai = trangThaiCua(NGUOI_LA);

            assertThat(trangThai.online()).isFalse();
            assertThat(trangThai.lastActiveAt()).isNull();
        }

        @Test
        @DisplayName("Người lạ và người chưa từng hoạt động → phản hồi giống hệt nhau")
        void shouldBeIndistinguishable_betweenStrangerAndNeverSeenUser() {
            // FR-022: phân biệt được hai trường hợp này là đã rò rỉ
            registry.markOnline(Set.of(NGUOI_LA), Instant.now());

            UserPresenceDto nguoiLa = trangThaiCua(NGUOI_LA);
            UserPresenceDto chuaTungThay = trangThaiCua("u_chua_tung_thay");

            assertThat(nguoiLa.online()).isEqualTo(chuaTungThay.online());
            assertThat(nguoiLa.lastActiveAt()).isEqualTo(chuaTungThay.lastActiveAt());
        }
    }

    @Nested
    @DisplayName("Bất biến cấu hình")
    class BatBienCauHinh {

        @Test
        @DisplayName("Khoảng ân hạn nhỏ hơn 2 lần chu kỳ quét → từ chối khởi động")
        void shouldRefuseToStart_whenGracePeriodTooSmall() {
            // Nếu không chặn ở đây, một lượt quét trượt sẽ đẩy người đang online
            // thành đã rời đi — đúng cái lỗi mà tính năng này sinh ra để chữa
            org.assertj.core.api.Assertions
                    .assertThatThrownBy(() -> new PresenceProperties(20_000, 30, 30, 200, 60))
                    .isInstanceOf(IllegalArgumentException.class)
                    .hasMessageContaining("online-window-seconds");
        }

        @Test
        @DisplayName("Khoảng ân hạn đúng gấp đôi chu kỳ quét → chấp nhận")
        void shouldAccept_whenGracePeriodIsExactlyTwiceScanInterval() {
            assertThat(new PresenceProperties(20_000, 40, 30, 200, 60).onlineWindowSeconds()).isEqualTo(40);
        }
    }
}
