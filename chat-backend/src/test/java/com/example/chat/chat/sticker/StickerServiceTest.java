package com.example.chat.chat.sticker;

import com.example.chat.common.ApiException;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Feature 011 — Unit test {@link StickerService}: mock 2 repository (boundary
 * với DB), cover catalog filter active + validate INVALID_STICKER + JOIN cho
 * serialize.
 */
class StickerServiceTest {

    private StickerPackRepository packRepo;
    private StickerRepository stickerRepo;
    private StickerService service;

    private StickerPackEntity packActive;
    private StickerPackEntity packDisabled;
    private StickerEntity stickerInActive;
    private StickerEntity stickerInDisabled;

    @BeforeEach
    void setUp() {
        packRepo = mock(StickerPackRepository.class);
        stickerRepo = mock(StickerRepository.class);
        service = new StickerService(packRepo, stickerRepo);

        packActive = new StickerPackEntity(
                "sp_active", "cuteness", "Cuteness",
                "http://cdn/cuteness/cover.png",
                1, true, 1, Instant.now());
        packDisabled = new StickerPackEntity(
                "sp_disabled", "old", "Old Pack",
                "http://cdn/old/cover.png",
                2, false, 1, Instant.now());
        stickerInActive = new StickerEntity(
                "st_active_1", packActive.getId(), 0,
                "http://cdn/cuteness/01.png", "image/png", 256, 256, Instant.now());
        stickerInDisabled = new StickerEntity(
                "st_disabled_1", packDisabled.getId(), 0,
                "http://cdn/old/01.png", "image/png", 256, 256, Instant.now());
    }

    @Nested
    @DisplayName("listActivePacks()")
    class ListActive {

        @Test
        @DisplayName("Chỉ pack active được trả; stickerCount populate đúng")
        void onlyActivePacksReturned() {
            when(packRepo.findByActiveTrueOrderBySortOrderAsc()).thenReturn(List.of(packActive));
            when(stickerRepo.countByPackId(packActive.getId())).thenReturn(8L);

            var res = service.listActivePacks();

            assertThat(res.items()).hasSize(1);
            var summary = res.items().get(0);
            assertThat(summary.slug()).isEqualTo("cuteness");
            assertThat(summary.stickerCount()).isEqualTo(8);
        }

        @Test
        @DisplayName("Không pack active nào → list rỗng (không lỗi)")
        void emptyWhenNoneActive() {
            when(packRepo.findByActiveTrueOrderBySortOrderAsc()).thenReturn(List.of());

            var res = service.listActivePacks();

            assertThat(res.items()).isEmpty();
        }
    }

    @Nested
    @DisplayName("getPackDetail(id)")
    class Detail {

        @Test
        @DisplayName("Pack active tồn tại → trả pack + danh sách sticker theo sort_order")
        void detailHappy() {
            when(packRepo.findByIdAndActiveTrue(packActive.getId()))
                    .thenReturn(Optional.of(packActive));
            when(stickerRepo.findByPackIdOrderBySortOrderAsc(packActive.getId()))
                    .thenReturn(List.of(stickerInActive));

            var res = service.getPackDetail(packActive.getId());

            assertThat(res.pack().slug()).isEqualTo("cuteness");
            assertThat(res.stickers()).hasSize(1);
            assertThat(res.stickers().get(0).id()).isEqualTo("st_active_1");
        }

        @Test
        @DisplayName("Tìm theo slug khi không match id → fallback findBySlug")
        void detailBySlug() {
            when(packRepo.findByIdAndActiveTrue("cuteness")).thenReturn(Optional.empty());
            when(packRepo.findBySlugAndActiveTrue("cuteness")).thenReturn(Optional.of(packActive));
            when(stickerRepo.findByPackIdOrderBySortOrderAsc(packActive.getId()))
                    .thenReturn(List.of());

            var res = service.getPackDetail("cuteness");

            assertThat(res.pack().id()).isEqualTo("sp_active");
        }

        @Test
        @DisplayName("Pack inactive hoặc không tồn tại → 404 (ApiException)")
        void detailNotFoundWhenInactive() {
            when(packRepo.findByIdAndActiveTrue(packDisabled.getId())).thenReturn(Optional.empty());
            when(packRepo.findBySlugAndActiveTrue(packDisabled.getId())).thenReturn(Optional.empty());

            assertThatThrownBy(() -> service.getPackDetail(packDisabled.getId()))
                    .isInstanceOf(ApiException.class);
        }
    }

    @Nested
    @DisplayName("findStickerForSend(stickerId, senderId)")
    class FindForSend {

        @Test
        @DisplayName("Sticker thuộc pack active → trả entity")
        void happy() {
            when(stickerRepo.findById(stickerInActive.getId()))
                    .thenReturn(Optional.of(stickerInActive));
            when(packRepo.findByIdAndActiveTrue(packActive.getId()))
                    .thenReturn(Optional.of(packActive));

            var res = service.findStickerForSend(stickerInActive.getId(), "u_alice");

            assertThat(res.getId()).isEqualTo("st_active_1");
        }

        @Test
        @DisplayName("Sticker không tồn tại → 400 INVALID_STICKER")
        void missing() {
            when(stickerRepo.findById(anyString())).thenReturn(Optional.empty());

            assertThatThrownBy(() -> service.findStickerForSend("st_fake", "u_alice"))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("INVALID_STICKER");
        }

        @Test
        @DisplayName("Sticker thuộc pack disabled → 400 INVALID_STICKER (defense for clarify Q3)")
        void packDisabled() {
            when(stickerRepo.findById(stickerInDisabled.getId()))
                    .thenReturn(Optional.of(stickerInDisabled));
            when(packRepo.findByIdAndActiveTrue(packDisabled.getId()))
                    .thenReturn(Optional.empty());

            assertThatThrownBy(() -> service.findStickerForSend(stickerInDisabled.getId(), "u_alice"))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("INVALID_STICKER");
        }

        @Test
        @DisplayName("Chủ gửi sticker cá nhân đang có → hợp lệ, đánh dấu đã từng gửi")
        void shouldMarkSent_whenOwnerSendsActivePersonalSticker() {
            // FR-029: chủ gửi sticker cá nhân như sticker hệ thống
            var personal = personalSticker("ps_1", "u_alice");
            when(stickerRepo.findById("ps_1")).thenReturn(Optional.of(personal));
            when(stickerRepo.markPersonalSent("ps_1", "u_alice")).thenReturn(1);

            var res = service.findStickerForSend("ps_1", "u_alice");

            assertThat(res.getId()).isEqualTo("ps_1");
            verify(stickerRepo).markPersonalSent("ps_1", "u_alice");
            verify(packRepo, never()).findByIdAndActiveTrue(any());
        }

        @Test
        @DisplayName("Người khác gửi sticker cá nhân của Alice → 403 PERSONAL_STICKER_NOT_OWNED, không đánh dấu")
        void shouldReject_whenSenderIsNotOwner() {
            // FR-030: chỉ chủ được gửi như tin mới
            var personal = personalSticker("ps_1", "u_alice");
            when(stickerRepo.findById("ps_1")).thenReturn(Optional.of(personal));

            assertThatThrownBy(() -> service.findStickerForSend("ps_1", "u_bob"))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("PERSONAL_STICKER_NOT_OWNED");
            verify(stickerRepo, never()).markPersonalSent(anyString(), anyString());
        }

        @Test
        @DisplayName("Chủ gửi sticker đã xoá khỏi bộ sưu tập → 400 STICKER_DELETED")
        void shouldReject_whenPersonalStickerIsHidden() {
            // FR-030: sticker đã xoá không gửi mới được (vd từ "Gần đây" của máy chưa cập nhật)
            var personal = personalSticker("ps_1", "u_alice");
            when(stickerRepo.findById("ps_1")).thenReturn(Optional.of(personal));
            when(stickerRepo.markPersonalSent("ps_1", "u_alice")).thenReturn(0);

            assertThatThrownBy(() -> service.findStickerForSend("ps_1", "u_alice"))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("STICKER_DELETED");
        }
    }

    @Nested
    @DisplayName("refOrNullById(stickerId) — serialize JOIN")
    class RefOrNull {

        @Test
        @DisplayName("ID null → null (tin không phải sticker)")
        void nullId() {
            assertThat(service.refOrNullById(null)).isNull();
        }

        @Test
        @DisplayName("Sticker còn sống → trả StickerRef đầy đủ")
        void alive() {
            when(stickerRepo.findById(stickerInActive.getId()))
                    .thenReturn(Optional.of(stickerInActive));

            var ref = service.refOrNullById(stickerInActive.getId());

            assertThat(ref).isNotNull();
            assertThat(ref.url()).isEqualTo("http://cdn/cuteness/01.png");
            assertThat(ref.width()).isEqualTo(256);
            assertThat(ref.personal()).as("sticker hệ thống").isFalse();
        }

        @Test
        @DisplayName("Sticker cá nhân → StickerRef có personal = true")
        void shouldFlagPersonal_whenStickerIsPersonal() {
            // FR-024: client cần biết để hiện "Lưu thành sticker"
            when(stickerRepo.findById("ps_1")).thenReturn(Optional.of(personalSticker("ps_1", "u_alice")));

            assertThat(service.refOrNullById("ps_1").personal()).isTrue();
        }

        @Test
        @DisplayName("Sticker hard-delete (không tồn tại trong DB nữa) → null (FE fallback)")
        void hardDeleted() {
            when(stickerRepo.findById(anyString())).thenReturn(Optional.empty());

            assertThat(service.refOrNullById("st_deleted")).isNull();
        }
    }

    private static StickerEntity personalSticker(String id, String ownerId) {
        return StickerEntity.personal(id, ownerId, "a".repeat(64),
                new StickerEntity.StickerImageSnapshot("http://cdn/sticker/personal/a.png", "image/png", 512, 512),
                Instant.now());
    }
}
