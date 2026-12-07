package com.example.chat.user;

import com.example.chat.auth.PasswordHasher;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.stereotype.Component;

/**
 * Bảo đảm hệ thống luôn có ít nhất một quản trị viên đăng nhập được.
 *
 * <p>Điều kiện xét là "không còn admin nào đang hoạt động" chứ không phải "chưa có
 * username admin": từ V62 quyền là dữ liệu, nên tài khoản quản trị có thể mang tên
 * bất kỳ và seed không được ghi đè lên tình trạng đó.
 */
@Component
public class AdminUserInitializer implements CommandLineRunner {
    private static final Logger log = LoggerFactory.getLogger(AdminUserInitializer.class);

    private static final String DEFAULT_ADMIN_USERNAME = "admin";

    private final UserRepository userRepo;
    private final PasswordHasher hasher;

    @Value("${app.auth.admin-password:admin123}")
    private String adminPassword;

    public AdminUserInitializer(UserRepository userRepo, PasswordHasher hasher) {
        this.userRepo = userRepo;
        this.hasher = hasher;
    }

    @Override
    public void run(String... args) {
        if (userRepo.countActiveAdmins() > 0) {
            log.debug("Đã có quản trị viên đang hoạt động. Bỏ qua bước seed.");
            return;
        }

        // Tài khoản 'admin' có sẵn nhưng mất quyền (bị thu nhầm, hoặc DB dựng tay):
        // nâng lại quyền thay vì tạo tài khoản trùng tên — username là unique.
        var existing = userRepo.findByUsername(DEFAULT_ADMIN_USERNAME);
        if (existing.isPresent()) {
            userRepo.updateRole(existing.get().id(), UserRole.ADMIN);
            userRepo.updateDeactivatedAt(existing.get().id(), null);
            log.warn("Không còn quản trị viên nào — đã cấp lại quyền ADMIN cho tài khoản '{}'.",
                    DEFAULT_ADMIN_USERNAME);
            return;
        }

        log.info("Không tìm thấy quản trị viên. Đang tạo tài khoản admin mặc định...");
        var created = userRepo.save(DEFAULT_ADMIN_USERNAME, hasher.hash(adminPassword), "System Admin");
        userRepo.updateRole(created.id(), UserRole.ADMIN);
        log.info("Đã tạo tài khoản quản trị mặc định với username '{}'.", DEFAULT_ADMIN_USERNAME);
    }
}
