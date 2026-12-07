package com.example.chat.appupdate;

import jakarta.persistence.*;

import java.time.Instant;

/** Một bản phát hành đã công bố cho một nền tảng. Xem V65__app_releases.sql. */
@Entity
@Table(name = "app_releases")
public class AppReleaseEntity {

    @Id
    @Column(length = 40)
    private String id;

    @Column(nullable = false, length = 20)
    private String platform;

    @Column(name = "version_name", nullable = false, length = 40)
    private String versionName;

    @Column(name = "version_code", nullable = false)
    private int versionCode;

    @Column(name = "min_supported_version_code", nullable = false)
    private int minSupportedVersionCode;

    @Column(name = "download_url", length = 1000)
    private String downloadUrl;

    @Column(name = "release_notes", columnDefinition = "text")
    private String releaseNotes;

    @Column(name = "published_at", nullable = false)
    private Instant publishedAt;

    @Column(name = "published_by", nullable = false, length = 40)
    private String publishedBy;

    protected AppReleaseEntity() {}

    public AppReleaseEntity(String id,
                            AppPlatform platform,
                            String versionName,
                            int versionCode,
                            int minSupportedVersionCode,
                            String downloadUrl,
                            String releaseNotes,
                            Instant publishedAt,
                            String publishedBy) {
        this.id = id;
        this.platform = platform.storedValue();
        this.versionName = versionName;
        this.versionCode = versionCode;
        this.minSupportedVersionCode = minSupportedVersionCode;
        this.downloadUrl = downloadUrl;
        this.releaseNotes = releaseNotes;
        this.publishedAt = publishedAt;
        this.publishedBy = publishedBy;
    }

    public String getId() {
        return id;
    }

    public String getPlatform() {
        return platform;
    }

    public String getVersionName() {
        return versionName;
    }

    public int getVersionCode() {
        return versionCode;
    }

    public int getMinSupportedVersionCode() {
        return minSupportedVersionCode;
    }

    public String getDownloadUrl() {
        return downloadUrl;
    }

    public String getReleaseNotes() {
        return releaseNotes;
    }

    public Instant getPublishedAt() {
        return publishedAt;
    }

    public String getPublishedBy() {
        return publishedBy;
    }
}
