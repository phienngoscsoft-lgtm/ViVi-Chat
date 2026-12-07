package com.example.chat.userdata;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.servlet.mvc.method.annotation.StreamingResponseBody;

import java.nio.charset.StandardCharsets;

/** Xuất / xoá dữ liệu người dùng (feature 045, chỉ admin). */
@RestController
public class UserDataController {

    /** Tiền tố link tải — {@code AuthEnforcementFilter} cho đi qua vì token nằm trong đường dẫn. */
    public static final String EXPORT_DOWNLOAD_PREFIX = "/api/data-exports/";

    private final UserDataExportService exportService;
    private final UserDataEraseService eraseService;

    public UserDataController(UserDataExportService exportService, UserDataEraseService eraseService) {
        this.exportService = exportService;
        this.eraseService = eraseService;
    }

    public record ExportLinkResponse(String downloadPath, String fileName, long expiresIn) {}

    public record EraseRequest(boolean deleteSentMessages) {}

    /** Bước 1: admin xin link tải (kiểm quyền + ghi nhật ký ở đây). */
    @PostMapping("/api/users/{userId}/data-export")
    public ExportLinkResponse requestExport(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId,
            @PathVariable("userId") String targetUserId) {
        var link = exportService.requestExport(callerUserId, targetUserId);
        return new ExportLinkResponse(EXPORT_DOWNLOAD_PREFIX + link.token(), link.fileName(), link.expiresIn());
    }

    /** Bước 2: tải ZIP theo link (ResponseEntity vì cần header tải tệp). */
    @GetMapping(EXPORT_DOWNLOAD_PREFIX + "{token}")
    public ResponseEntity<StreamingResponseBody> download(@PathVariable("token") String token) {
        String targetUserId = exportService.targetOfLink(token)
                .orElseThrow(() -> ApiException.unauthorized("Link tải đã hết hạn. Vui lòng xuất lại."));
        StreamingResponseBody body = out -> exportService.writeExport(targetUserId, out);
        return ResponseEntity.ok()
                .contentType(MediaType.parseMediaType("application/zip"))
                .header(HttpHeaders.CONTENT_DISPOSITION, ContentDisposition.attachment()
                        .filename("vivichat-export.zip", StandardCharsets.UTF_8).build().toString())
                .body(body);
    }

    @PostMapping("/api/users/{userId}/erase")
    public UserDataEraseService.EraseResult erase(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId,
            @PathVariable("userId") String targetUserId,
            @RequestBody EraseRequest req) {
        return eraseService.erase(callerUserId, targetUserId, req.deleteSentMessages());
    }
}
