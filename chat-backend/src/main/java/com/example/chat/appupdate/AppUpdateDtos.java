package com.example.chat.appupdate;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

import java.time.Instant;

/** DTO của luồng kiểm tra & công bố bản phát hành. */
public final class AppUpdateDtos {

    private AppUpdateDtos() {}

    /**
     * Trả lời cho câu hỏi "máy này đã cũ chưa". Việc so sánh do backend làm để
     * quy tắc chỉ nằm một chỗ — client chỉ hiển thị.
     */
    public record LatestVersionResponse(
            String platform,
            String latestVersionName,
            int latestVersionCode,
            boolean updateAvailable,
            boolean updateRequired,
            String downloadUrl,
            String releaseNotes,
            Instant publishedAt
    ) {}

    public record PublishReleaseRequest(
            @NotBlank String platform,
            @NotBlank @Size(max = 40) String versionName,
            @Min(1) int versionCode,
            @Min(0) int minSupportedVersionCode,
            @Size(max = 1000) String downloadUrl,
            String releaseNotes
    ) {}

    public record AppReleaseDto(
            String id,
            String platform,
            String versionName,
            int versionCode,
            int minSupportedVersionCode,
            String downloadUrl,
            String releaseNotes,
            Instant publishedAt
    ) {}
}
