package com.example.chat.common.task;

import com.example.chat.chat.linkpreview.LinkPreviewService;
import com.example.chat.chat.linkpreview.LinkPreviewTaskPayload;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.test.context.ActiveProfiles;
import java.util.List;
import java.util.concurrent.TimeUnit;
import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.doAnswer;

@SpringBootTest
@ActiveProfiles("test")
class BackgroundTaskIT {

    @Autowired
    private BackgroundTaskService taskService;

    @Autowired
    private BackgroundTaskRepository taskRepo;

    @Autowired
    private BackgroundTaskScheduler taskScheduler;

    @MockBean
    private LinkPreviewService linkPreviewService;

    @BeforeEach
    void setUp() {
        taskRepo.deleteAll();
    }

    @Test
    @DisplayName("Enqueue một background task -> Tác vụ được ghi vào DB và tự động xử lý thành PROCESSED")
    void enqueue_savesTaskToDbAndProcessesIt() {
        LinkPreviewTaskPayload payload = new LinkPreviewTaskPayload("msg_123", "http://example.com", "channel_123");

        // Gửi tác vụ vào queue
        taskService.enqueue("LINK_PREVIEW", payload);

        // Kiểm tra xem tác vụ đã được lưu vào database chưa
        List<BackgroundTaskEntity> tasks = taskRepo.findAll();
        assertThat(tasks).hasSize(1);
        assertThat(tasks.get(0).getTaskType()).isEqualTo("LINK_PREVIEW");
        assertThat(tasks.get(0).getStatus()).isEqualTo("PENDING");

        // Sử dụng Awaitility để kiểm tra xem tác vụ được tự động xử lý thành công không
        await().atMost(5, TimeUnit.SECONDS).untilAsserted(() -> {
            List<BackgroundTaskEntity> updatedTasks = taskRepo.findAll();
            assertThat(updatedTasks).hasSize(1);
            assertThat(updatedTasks.get(0).getStatus()).isEqualTo("PROCESSED");
            assertThat(updatedTasks.get(0).getRetryCount()).isEqualTo(1);
            assertThat(updatedTasks.get(0).getErrorMessage()).isNull();
        });
    }

    @Test
    @DisplayName("Nếu runner quăng ngoại lệ -> Tác vụ chuyển thành FAILED, sau đó đạt giới hạn max_retries chuyển thành DEAD_LETTER")
    void runnerThrowsException_transitionsToFailedThenToDeadLetter() {
        // Cấu hình mock để quăng ngoại lệ khi fetch
        doThrow(new RuntimeException("Network timeout error"))
                .when(linkPreviewService).fetchAndPersist(any(), any(), any());

        LinkPreviewTaskPayload payload = new LinkPreviewTaskPayload("msg_456", "http://fail.com", "channel_456");

        // Enqueue tác vụ với max_retries = 2
        taskService.enqueue("LINK_PREVIEW", payload, 2);

        // TEST-02: bám theo ĐÚNG task vừa enqueue thay vì findAll(). Scheduler nền
        // (@Scheduled) chạy song song với test, nên findAll() có thể bắt được task của
        // lượt xử lý khác và assertion nhìn như lỗi nghiệp vụ trong khi chỉ là đua thời
        // gian — đây là lý do test này đỏ khi chạy full suite nhưng xanh khi chạy riêng.
        String taskId = taskRepo.findAll().get(0).getId();

        // Đợi lượt chạy đầu tiên thất bại. Timeout rộng: trên CI/máy tải nặng, lượt
        // xử lý bất đồng bộ đầu tiên có thể tới muộn hơn nhiều so với máy dev rảnh.
        await().atMost(15, TimeUnit.SECONDS).untilAsserted(() -> {
            BackgroundTaskEntity task = taskRepo.findById(taskId).orElseThrow();
            assertThat(task.getStatus())
                    .as("lượt chạy đầu phải FAILED vì runner ném ngoại lệ")
                    .isEqualTo("FAILED");
            assertThat(task.getRetryCount()).isEqualTo(1);
            assertThat(task.getErrorMessage()).contains("Network timeout error");
        });

        // Trigger scheduler thủ công để retry lần 2 (đạt max_retries = 2)
        taskScheduler.processPendingTasks();

        // Kiểm tra xem tác vụ chuyển sang DEAD_LETTER chưa
        await().atMost(15, TimeUnit.SECONDS).untilAsserted(() -> {
            BackgroundTaskEntity task = taskRepo.findById(taskId).orElseThrow();
            assertThat(task.getStatus())
                    .as("đạt max_retries = 2 thì phải vào DEAD_LETTER, không retry tiếp")
                    .isEqualTo("DEAD_LETTER");
            assertThat(task.getRetryCount()).isEqualTo(2);
            assertThat(task.getErrorMessage()).contains("Network timeout error");
        });
    }
}
