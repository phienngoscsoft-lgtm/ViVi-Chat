package com.example.chat.health;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Điểm chẩn đoán công khai: ứng dụng khách gọi để biết mất kết nối là do máy chủ
 * hay do mạng của chính máy đó.
 *
 * <p>Không yêu cầu đăng nhập, vì lúc cần hỏi nhất là lúc phiên đăng nhập cũng
 * không dùng được (mất mạng, máy chủ vừa khởi động lại).
 */
@RestController
public class ServerHealthController {

    /** Đường dẫn duy nhất — các filter dùng lại hằng số này để mở đường cho nó. */
    public static final String PATH = "/api/health";

    private final ServerHealthService serverHealthService;

    public ServerHealthController(ServerHealthService serverHealthService) {
        this.serverHealthService = serverHealthService;
    }

    @GetMapping(PATH)
    public ServerHealthResponse health() {
        return serverHealthService.currentHealth();
    }
}
