package com.example.chat.health;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.license.LicenseCheckerService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import reactor.core.publisher.Mono;

import java.util.Optional;

import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Điểm chẩn đoán tồn tại để ứng dụng khách phân biệt "máy chủ chết" với "mạng
 * của tôi hỏng". Nó chỉ làm được việc đó nếu luôn trả lời được — kể cả khi
 * người dùng chưa đăng nhập hoặc bản quyền đang khoá hệ thống.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("GET /api/health — chẩn đoán kết nối")
class ServerHealthControllerIT {

    @Autowired private MockMvc mvc;

    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private LicenseCheckerService licenseChecker;

    @BeforeEach
    void setUp() {
        when(licenseChecker.lockReason()).thenReturn(Optional.empty());
        when(licenseChecker.currentUserLimit()).thenReturn(Optional.empty());
        when(licenseChecker.currentSnapshot()).thenReturn(Optional.empty());
        when(centrifugoClient.isReachable()).thenReturn(Mono.just(true));
    }

    @Nested
    @DisplayName("Luôn trả lời được")
    class AlwaysAnswers {

        @Test
        @DisplayName("Không có Authorization header → 200 (chẩn đoán không được đòi đăng nhập)")
        void withoutToken_returns200() throws Exception {
            mvc.perform(get(ServerHealthController.PATH))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.service").value("chat-backend"))
                    .andExpect(jsonPath("$.serverTime").isNumber());
        }

        @Test
        @DisplayName("Bản quyền đang khoá hệ thống → vẫn 200, để ứng dụng không kết luận nhầm là mất mạng")
        void whenLicenseLocked_stillReturns200() throws Exception {
            when(licenseChecker.lockReason()).thenReturn(Optional.of("License đã HẾT HẠN."));

            mvc.perform(get(ServerHealthController.PATH))
                    .andExpect(status().isOk());
        }
    }

    @Nested
    @DisplayName("Báo đúng thành phần hỏng")
    class ComponentReporting {

        @Test
        @DisplayName("Centrifugo không phản hồi → status DEGRADED và realtime DOWN")
        void whenRealtimeDown_reportsDegraded() throws Exception {
            when(centrifugoClient.isReachable()).thenReturn(Mono.just(false));
            // Bộ nhớ tạm của ServerHealthService giữ kết quả vài giây; chờ qua
            // cửa sổ đó để phép đo mới thật sự chạy lại.
            Thread.sleep(ServerHealthService.CACHE_TTL.toMillis() + 200);

            mvc.perform(get(ServerHealthController.PATH))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.status").value(ServerHealthResponse.DEGRADED))
                    .andExpect(jsonPath("$.components.realtime").value(ServerHealthResponse.DOWN));
        }
    }
}
