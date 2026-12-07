package com.example.chat.appupdate;

import com.example.chat.appupdate.AppUpdateDtos.AppReleaseDto;
import com.example.chat.appupdate.AppUpdateDtos.LatestVersionResponse;
import com.example.chat.appupdate.AppUpdateDtos.PublishReleaseRequest;
import com.example.chat.auth.AuthFilter;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/app")
public class AppUpdateController {

    /**
     * Đường dẫn kiểm tra phiên bản — {@link com.example.chat.auth.AuthEnforcementFilter}
     * cho qua không cần token, vì app quá cũ phải hiện được thông báo "buộc cập
     * nhật" ngay ở màn đăng nhập, trước khi có token.
     */
    public static final String LATEST_VERSION_PATH = "/api/app/latest-version";

    private final AppUpdateService appUpdateService;

    public AppUpdateController(AppUpdateService appUpdateService) {
        this.appUpdateService = appUpdateService;
    }

    /** 204 khi nền tảng đó chưa công bố bản nào — không phải lỗi, chỉ là chưa có gì để so. */
    @GetMapping("/latest-version")
    public ResponseEntity<LatestVersionResponse> latestVersion(
            @RequestParam("platform") String platform,
            @RequestParam("currentVersionCode") int currentVersionCode) {
        return appUpdateService
                .findLatestFor(AppPlatform.parse(platform), currentVersionCode)
                .map(ResponseEntity::ok)
                .orElseGet(() -> ResponseEntity.noContent().build());
    }

    @PostMapping("/releases")
    public AppReleaseDto publishRelease(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId,
            @Valid @RequestBody PublishReleaseRequest req) {
        return appUpdateService.publishRelease(callerUserId, req);
    }
}
