package com.example.chat.license;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/license")
public class LicenseController {

    private final LicenseStatusService licenseStatusService;

    public LicenseController(LicenseStatusService licenseStatusService) {
        this.licenseStatusService = licenseStatusService;
    }

    /**
     * Trạng thái bản quyền của máy chủ. Mọi người dùng đã đăng nhập đều đọc được:
     * hết hạn là cả hệ thống dừng, nên ai cũng nên thấy cảnh báo trước.
     */
    @GetMapping("/status")
    public LicenseStatusResponse status() {
        return licenseStatusService.currentStatus();
    }
}
