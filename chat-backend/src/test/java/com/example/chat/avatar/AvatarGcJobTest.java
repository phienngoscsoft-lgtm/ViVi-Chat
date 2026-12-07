package com.example.chat.avatar;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.time.Instant;
import java.util.List;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoMoreInteractions;
import static org.mockito.Mockito.when;

class AvatarGcJobTest {

    private final AvatarTrashRepository trashRepo = mock(AvatarTrashRepository.class);
    private final AvatarStorage storage = mock(AvatarStorage.class);
    private final AvatarProperties props = new AvatarProperties(
            "avatars", "http://localhost:9000/avatars", 5 * 1024 * 1024,
            new AvatarProperties.Gc(Duration.ofHours(24), "0 0 * * * *"));
    private final AvatarGcJob job = new AvatarGcJob(trashRepo, storage, props);

    @Test
    @DisplayName("Ảnh bìa cũ hết hạn chờ → xoá đúng 2 cỡ ảnh bìa (720, 1500), không đoán theo cỡ avatar")
    void cleanup_coverTrash_deletesCoverSizedObjects() {
        // given
        var expiredCover = new AvatarTrashEntity("at_1", AvatarTrashEntity.SCOPE_COVER,
                "old-cover", "image/jpeg", Instant.now().minus(Duration.ofDays(2)));
        when(trashRepo.findOlderThan(any())).thenReturn(List.of(expiredCover));

        // when
        job.cleanup();

        // then
        verify(storage).delete("cover/old-cover/720.jpg");
        verify(storage).delete("cover/old-cover/1500.jpg");
        verifyNoMoreInteractions(storage);
        verify(trashRepo).delete(expiredCover);
    }

    @Test
    @DisplayName("Avatar user cũ hết hạn chờ → vẫn xoá đủ 4 cỡ vuông như trước")
    void cleanup_userAvatarTrash_deletesFourSquareSizes() {
        var expiredAvatar = new AvatarTrashEntity("at_2", AvatarTrashEntity.SCOPE_USER,
                "old-avatar", "image/png", Instant.now().minus(Duration.ofDays(2)));
        when(trashRepo.findOlderThan(any())).thenReturn(List.of(expiredAvatar));

        job.cleanup();

        verify(storage).delete("user/old-avatar/64.png");
        verify(storage).delete("user/old-avatar/128.png");
        verify(storage).delete("user/old-avatar/256.png");
        verify(storage).delete("user/old-avatar/512.png");
        verifyNoMoreInteractions(storage);
    }
}
