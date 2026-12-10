package com.example.chat.appupdate;

import com.example.chat.appupdate.AppUpdateDtos.AppReleaseDto;
import com.example.chat.appupdate.AppUpdateDtos.LatestVersionResponse;
import com.example.chat.appupdate.AppUpdateDtos.PublishReleaseRequest;
import com.example.chat.audit.AuditAction;
import com.example.chat.audit.AuditEntry;
import com.example.chat.audit.AuditRecorder;
import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import com.example.chat.common.task.BackgroundTaskService;
import com.example.chat.user.AdminAccessGuard;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.Optional;

/**
 * Cho app biết nó đã cũ hay chưa, và cho admin công bố bản phát hành mới.
 *
 * <p>Phép so sánh phiên bản nằm ở đây chứ không ở client: mỗi nền tảng có một
 * bản app riêng, nếu để client tự quyết thì mỗi bản cũ lại mang một quy tắc cũ
 * và không sửa được nữa.
 */
@Service
public class AppUpdateService {

    private static final Logger log = LoggerFactory.getLogger(AppUpdateService.class);

    private final AppReleaseJpaRepository releaseRepository;
    private final AdminAccessGuard adminAccessGuard;
    private final BackgroundTaskService backgroundTaskService;
    private final AuditRecorder auditRecorder;

    public AppUpdateService(AppReleaseJpaRepository releaseRepository,
                            AdminAccessGuard adminAccessGuard,
                            BackgroundTaskService backgroundTaskService,
                            AuditRecorder auditRecorder) {
        this.releaseRepository = releaseRepository;
        this.adminAccessGuard = adminAccessGuard;
        this.backgroundTaskService = backgroundTaskService;
        this.auditRecorder = auditRecorder;
    }

    /**
     * Bản mới nhất của {@code platform}, kèm kết luận máy gọi đã cũ hay chưa.
     * Rỗng khi nền tảng đó chưa công bố bản nào.
     */
    @Transactional(readOnly = true)
    public Optional<LatestVersionResponse> findLatestFor(AppPlatform platform, int currentVersionCode) {
        return releaseRepository
                .findFirstByPlatformOrderByVersionCodeDesc(platform.storedValue())
                .map(latest -> toLatestVersionResponse(latest, currentVersionCode));
    }

    /** @throws ApiException 403 khi không phải admin, 409 khi version_code đã công bố */
    @Transactional
    public AppReleaseDto publishRelease(String callerUserId, PublishReleaseRequest req) {
        adminAccessGuard.requireActiveAdmin(callerUserId);

        AppPlatform platform = AppPlatform.parse(req.platform());
        if (releaseRepository.existsByPlatformAndVersionCode(platform.storedValue(), req.versionCode())) {
            throw ApiException.conflict("CONFLICT",
                    "Nền tảng %s đã công bố versionCode %d.".formatted(platform.storedValue(), req.versionCode()));
        }
        if (req.minSupportedVersionCode() > req.versionCode()) {
            throw ApiException.badRequest("VALIDATION_FAILED",
                    "minSupportedVersionCode không được lớn hơn versionCode — bản vừa công bố sẽ tự coi mình là hết hỗ trợ.");
        }

        var saved = releaseRepository.save(new AppReleaseEntity(
                "rel_" + UlidCreator.nextUlid(),
                platform,
                req.versionName(),
                req.versionCode(),
                req.minSupportedVersionCode(),
                blankToNull(req.downloadUrl()),
                blankToNull(req.releaseNotes()),
                Instant.now(),
                callerUserId));

        log.info("Công bố bản phát hành {} {} (versionCode={})",
                saved.getPlatform(), saved.getVersionName(), saved.getVersionCode());
        enqueueUpdatePush(platform, saved);
        auditRecorder.record(AuditEntry.adminOperation(
                AuditAction.APP_RELEASE_PUBLISHED, callerUserId, describeRelease(saved)));
        return toDto(saved);
    }

    /**
     * Xếp hàng push "có bản mới" cho các máy đang chạy bản cũ. Chạy sau khi transaction
     * commit (xem {@code BackgroundTaskEventListener}) nên việc gọi FCM không giữ kết
     * nối DB, và hỏng thì được thử lại thay vì mất hẳn.
     */
    private void enqueueUpdatePush(AppPlatform platform, AppReleaseEntity saved) {
        if (!AppReleasePushRunner.isPushablePlatform(platform)) {
            // Desktop/web không có FCM: những nền tảng đó chỉ thấy dải thông báo khi
            // người dùng mở app, không có cách nào đánh thức từ xa.
            log.info("Nền tảng {} không nhận được push — bỏ qua bước báo bản mới",
                    platform.storedValue());
            return;
        }
        backgroundTaskService.enqueue(
                AppReleasePushRunner.TASK_TYPE,
                new AppReleasePushRunner.Payload(
                        platform.storedValue(), saved.getVersionName(), saved.getVersionCode()));
    }

    private LatestVersionResponse toLatestVersionResponse(AppReleaseEntity latest, int currentVersionCode) {
        boolean updateAvailable = currentVersionCode < latest.getVersionCode();
        boolean updateRequired = currentVersionCode < latest.getMinSupportedVersionCode();
        return new LatestVersionResponse(
                latest.getPlatform(),
                latest.getVersionName(),
                latest.getVersionCode(),
                updateAvailable,
                updateRequired,
                latest.getDownloadUrl(),
                latest.getReleaseNotes(),
                latest.getPublishedAt());
    }

    private AppReleaseDto toDto(AppReleaseEntity entity) {
        return new AppReleaseDto(
                entity.getId(),
                entity.getPlatform(),
                entity.getVersionName(),
                entity.getVersionCode(),
                entity.getMinSupportedVersionCode(),
                entity.getDownloadUrl(),
                entity.getReleaseNotes(),
                entity.getPublishedAt());
    }

    private static String blankToNull(String value) {
        return (value == null || value.isBlank()) ? null : value;
    }

    /**
     * Chi tiết nhật ký của một lần công bố. Hệ thống không nhận tệp cài đặt — chỉ lưu đường
     * tải — nên đường tải chính là thứ định danh tệp người dùng sẽ cài.
     */
    private static String describeRelease(AppReleaseEntity release) {
        return "platform=%s; version=%s (%d); minSupported=%d; url=%s".formatted(
                release.getPlatform(), release.getVersionName(), release.getVersionCode(),
                release.getMinSupportedVersionCode(),
                release.getDownloadUrl() == null ? "-" : release.getDownloadUrl());
    }
}
