package com.example.chat.common.outbox;

import com.example.chat.common.logging.TraceIdTaskDecorator;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.concurrent.ThreadPoolTaskExecutor;

import java.util.concurrent.Executor;
import java.util.concurrent.ThreadPoolExecutor;

/**
 * Executor cho hai đường dispatch của outbox: publish realtime (đơn luồng, giữ
 * thứ tự) và push notification (đa luồng, không ràng buộc thứ tự).
 *
 * <p><b>Publish realtime (RT-02).</b> Trước đây {@link OutboxEventListener} chạy
 * trên pool {@code @Async} mặc định của Spring Boot (đa luồng, core = 8). Hai
 * event commit sát nhau được đẩy sang hai thread khác nhau nên có thể publish tới
 * Centrifugo <b>sai thứ tự</b> — ví dụ reaction/recall tới trước message nó tham
 * chiếu. Pool <b>đơn luồng</b> đảm bảo mọi event được publish tuần tự theo đúng
 * thứ tự commit (FIFO), khôi phục thứ tự ở tầng server thay vì chỉ dựa vào việc
 * client sort theo {@code ts}. Đồng thời chỉ có tối đa 1 {@code processEvent}
 * chạy cùng lúc nên không còn nhiều connection/row-lock DB bị giữ song song khi
 * gọi mạng (giảm áp lực nêu ở RT-03).
 *
 * <p><b>Push notification (PERF-01).</b> Push từng nằm <i>trong</i> luồng đơn ở
 * trên. Với nhóm N thành viên, {@code MessagePushHandler} lặp tuần tự N lần, mỗi
 * lần chờ Firebase trả lời — một tin nhắn nhóm đông người chiếm giữ luồng dispatch
 * hàng chục giây và chặn realtime của <b>toàn bộ</b> hệ thống (head-of-line
 * blocking). Push nay chạy trên pool riêng đa luồng.
 *
 * <p>Tách được vì RT-02 chỉ ràng buộc thứ tự <b>publish lên Centrifugo</b>. Push
 * là thông báo, không phải state đồng bộ: nội dung thật luôn lấy từ realtime hoặc
 * history, nên push tới lệch thứ tự không gây sai dữ liệu.
 */
@Configuration
public class OutboxAsyncConfig {

    public static final String EXECUTOR_BEAN = "outboxDispatchExecutor";

    public static final String PUSH_EXECUTOR_BEAN = "pushDispatchExecutor";

    private static final Logger log = LoggerFactory.getLogger(OutboxAsyncConfig.class);

    /**
     * BẤT BIẾN: pool phải đơn luồng để giữ thứ tự publish. Không đưa ra config để
     * tránh vô tình chỉnh &gt; 1 làm hỏng bảo đảm thứ tự của RT-02.
     */
    private static final int SINGLE_THREAD = 1;

    /** Số event tối đa xếp hàng chờ dispatch tức thì trước khi nhường cho scheduler. */
    @Value("${app.outbox.dispatch.queue-capacity:1000}")
    private int queueCapacity;

    @Value("${app.push.dispatch.core-size:4}")
    private int pushCoreSize;

    @Value("${app.push.dispatch.max-size:8}")
    private int pushMaxSize;

    @Value("${app.push.dispatch.queue-capacity:500}")
    private int pushQueueCapacity;

    // Kiểu trả về là ThreadPoolTaskExecutor (không phải Executor) để Spring Boot
    // tự gắn metric cho pool — độ sâu hàng đợi ở đây là tín hiệu sớm của PERF-01
    // (xem OutboxMetrics).
    @Bean(name = EXECUTOR_BEAN)
    public ThreadPoolTaskExecutor outboxDispatchExecutor() {
        ThreadPoolTaskExecutor executor = new ThreadPoolTaskExecutor();
        executor.setCorePoolSize(SINGLE_THREAD);
        executor.setMaxPoolSize(SINGLE_THREAD);
        executor.setQueueCapacity(queueCapacity);
        executor.setThreadNamePrefix("outbox-dispatch-");
        executor.setTaskDecorator(new TraceIdTaskDecorator());

        // Khi hàng đợi đầy (thường do Centrifugo chậm/sập), bỏ lần dispatch tức thì:
        // event vẫn nằm PENDING trong outbox và OutboxEventScheduler sẽ xử lý lại
        // theo created_at ASC. Đường tức thì chỉ là tối ưu độ trễ, không phải đường
        // bảo đảm giao — nên discard là an toàn, tránh ném lỗi ồn ào.
        //
        // Nhưng KHÔNG discard im lặng: hàng đợi đầy nghĩa là realtime đang trễ từ
        // mili-giây lên hàng phút (phải chờ scheduler), và trước đây không có tín
        // hiệu nào cho biết điều đó đang xảy ra.
        executor.setRejectedExecutionHandler(logAndDiscard(
                "outbox-dispatch", "event vẫn PENDING, OutboxEventScheduler sẽ xử lý lại"));

        // Chờ event đang dispatch hoàn tất khi shutdown để không mất thứ tự/ghi dở.
        executor.setWaitForTasksToCompleteOnShutdown(true);
        executor.setAwaitTerminationSeconds(10);

        executor.initialize();
        return executor;
    }

    /**
     * Pool cho push notification (PERF-01) — đa luồng vì mỗi tác vụ chờ Firebase
     * trả lời, và push không có ràng buộc thứ tự như publish realtime.
     */
    @Bean(name = PUSH_EXECUTOR_BEAN)
    public ThreadPoolTaskExecutor pushDispatchExecutor() {
        ThreadPoolTaskExecutor executor = new ThreadPoolTaskExecutor();
        executor.setCorePoolSize(pushCoreSize);
        executor.setMaxPoolSize(pushMaxSize);
        executor.setQueueCapacity(pushQueueCapacity);
        executor.setThreadNamePrefix("push-dispatch-");
        executor.setTaskDecorator(new TraceIdTaskDecorator());

        // Hàng đợi đầy → bỏ lượt push này thay vì chạy trên luồng gọi. CallerRuns sẽ
        // đẩy công việc ngược về outbox-dispatch và tái lập đúng head-of-line blocking
        // mà PERF-01 vừa gỡ. Mất một thông báo đẩy là chấp nhận được: người dùng vẫn
        // thấy tin nhắn qua realtime hoặc khi mở lại app.
        executor.setRejectedExecutionHandler(logAndDiscard(
                "push-dispatch", "bỏ lượt push này để không chặn đường realtime"));

        executor.setWaitForTasksToCompleteOnShutdown(true);
        executor.setAwaitTerminationSeconds(10);

        executor.initialize();
        return executor;
    }

    /**
     * Discard kèm cảnh báo. Micrometer sẽ đo số lần bị bỏ qua metric của executor
     * (xem OBS-01); log ở đây để có tín hiệu ngay cả khi chưa có dashboard.
     */
    private static ThreadPoolExecutor.DiscardPolicy logAndDiscard(String poolName, String consequence) {
        return new ThreadPoolExecutor.DiscardPolicy() {
            @Override
            public void rejectedExecution(Runnable r, ThreadPoolExecutor executor) {
                log.warn("Hàng đợi {} đầy (queue={}, active={}) — {}",
                        poolName, executor.getQueue().size(), executor.getActiveCount(), consequence);
            }
        };
    }
}
