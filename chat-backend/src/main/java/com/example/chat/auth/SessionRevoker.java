package com.example.chat.auth;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.common.task.BackgroundTaskService;
import com.example.chat.notification.DeviceTokenService;
import com.example.chat.user.AccountStatusCache;
import com.example.chat.user.SessionRevocationReason;
import com.example.chat.user.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.util.Collection;
import java.util.List;

/**
 * Chấm dứt phiên đăng nhập đang sống của một người dùng — trên mọi thiết bị
 * ({@link #revokeAllSessions}), hoặc chỉ một vài phiên ({@link #revokeSessions}).
 *
 * <p>Gom vào một chỗ vì "đăng xuất khỏi mọi thiết bị" cần năm việc và bỏ sót việc nào
 * cũng để lại một đường sống — ba nơi cần nó (khoá tài khoản, admin đặt lại mật khẩu,
 * chính chủ đổi mật khẩu) trước đây mỗi nơi làm một phần khác nhau:
 * <ol>
 *   <li>đẩy mốc {@code sessions_valid_from} — access token là JWT tự chứng thực,
 *       không có mốc này thì token đã phát vẫn gọi API được tới hết TTL (7 ngày);</li>
 *   <li>xoá refresh token — không thiết bị nào tự gia hạn phiên được nữa;</li>
 *   <li>gỡ thiết bị nhận push — máy đã đăng xuất mà còn nhận push thì nội dung tin
 *       nhắn vẫn hiện trên màn khoá của nó;</li>
 *   <li>làm mới cache trạng thái — để các bước trên có hiệu lực ngay, không đợi TTL;</li>
 *   <li>ngắt kết nối realtime — socket đã mở không chết theo các bước trên.</li>
 * </ol>
 *
 * <p>Ba bước đầu ghi DB; hai bước sau chỉ chạy <b>sau khi commit</b> — xem
 * {@link #afterCommit(Runnable)} để biết vì sao thứ tự đó là bắt buộc chứ không
 * phải cho gọn.
 */
@Service
public class SessionRevoker {

    private static final Logger log = LoggerFactory.getLogger(SessionRevoker.class);

    private final UserRepository userRepository;
    private final RefreshTokenRepository refreshTokenRepository;
    private final DeviceTokenService deviceTokenService;
    private final BackgroundTaskService backgroundTaskService;
    private final AccountStatusCache accountStatusCache;
    private final LoginSessionStatusCache loginSessionStatusCache;
    private final CentrifugoClient centrifugoClient;

    public SessionRevoker(UserRepository userRepository,
                          RefreshTokenRepository refreshTokenRepository,
                          DeviceTokenService deviceTokenService,
                          BackgroundTaskService backgroundTaskService,
                          AccountStatusCache accountStatusCache,
                          LoginSessionStatusCache loginSessionStatusCache,
                          CentrifugoClient centrifugoClient) {
        this.userRepository = userRepository;
        this.refreshTokenRepository = refreshTokenRepository;
        this.deviceTokenService = deviceTokenService;
        this.backgroundTaskService = backgroundTaskService;
        this.accountStatusCache = accountStatusCache;
        this.loginSessionStatusCache = loginSessionStatusCache;
        this.centrifugoClient = centrifugoClient;
    }

    /**
     * Gọi <b>trước</b> khi phát token mới cho cùng người dùng (luồng đổi mật khẩu):
     * mốc thu hồi được cắt xuống giây nên token phát ngay sau đó vẫn sống, nhưng
     * ngược thứ tự thì token vừa phát sẽ tự chết.
     *
     * @param reason lưu lại để thiết bị bị đăng xuất nói đúng chuyện đã xảy ra, và
     *               quyết định có gửi push cảnh báo hay không
     */
    public void revokeAllSessions(String userId, SessionRevocationReason reason) {
        userRepository.revokeSessions(userId, reason);
        refreshTokenRepository.deleteByUserId(userId);
        List<String> removedDeviceTokens = deviceTokenService.removeAllDevicesOf(userId);
        alertRemovedDevices(removedDeviceTokens, reason);
        afterCommit(() -> {
            accountStatusCache.invalidate(userId);
            disconnectRealtimeSessions(userId);
        });
    }

    /**
     * Đá riêng các phiên {@code sessionIds} của một người dùng, các phiên khác sống tiếp.
     *
     * <p>Cùng bốn việc như {@link #revokeAllSessions} nhưng thu hẹp theo phiên: đánh dấu
     * phiên bị đá (giữ dòng để máy đó còn biết lý do), gỡ máy nhận push đã đăng ký bằng
     * phiên đó, làm mới cache phiên, ngắt realtime.
     *
     * <p>Centrifugo chỉ ngắt được theo người dùng, nên mọi máy của người đó cùng bị ngắt
     * với mã 3014 và phải xin token kết nối mới: máy bị đá nhận 403 ở bước đó và về màn
     * đăng nhập, các máy còn lại nối lại êm. Đổi lại một nhịp nối lại ở các máy kia — đáng,
     * vì thao tác này chỉ xảy ra lúc có người đăng nhập máy mới.
     */
    public void revokeSessions(String userId, Collection<String> sessionIds, SessionRevocationReason reason) {
        if (sessionIds.isEmpty()) return;
        refreshTokenRepository.markRevoked(sessionIds, reason);
        List<String> removedDeviceTokens = deviceTokenService.removeDevicesOfSessions(sessionIds);
        alertRemovedDevices(removedDeviceTokens, reason);
        log.info("Đá {} phiên của userId={} (lý do {})", sessionIds.size(), userId, reason);
        afterCommit(() -> {
            sessionIds.forEach(loginSessionStatusCache::invalidate);
            disconnectRealtimeSessions(userId);
        });
    }

    private void alertRemovedDevices(List<String> removedDeviceTokens, SessionRevocationReason reason) {
        if (!reason.warrantsOwnerAlert() || removedDeviceTokens.isEmpty()) return;
        // Hàng đợi tác vụ nền tự chờ commit — rollback thì không có lời báo nào.
        backgroundTaskService.enqueue(SessionRevocationAlertRunner.TASK_TYPE,
                new SessionRevocationAlertRunner.Payload(removedDeviceTokens, reason));
    }

    /**
     * Hoãn hai việc "nhìn ra ngoài transaction" tới sau khi DB đã commit.
     *
     * <p>Xoá cache trước commit là tự mở lại khe hở mà cả lớp này sinh ra để bịt:
     * một request song song của cùng người dùng rơi vào giữa hai thời điểm sẽ đọc
     * hàng {@code users} CŨ (chưa có mốc thu hồi) rồi nạp lại vào cache, và câu trả
     * lời sai đó sống tới hết TTL — token đáng lẽ đã chết vẫn gọi API được thêm
     * ngần ấy giây. Ngắt realtime cũng vậy: bắn trước commit thì transaction
     * rollback vẫn đá người dùng khỏi socket vì một thao tác chưa từng xảy ra.
     *
     * <p>Không có transaction nào đang mở (đường khoá tài khoản của admin) thì chạy
     * ngay — lúc đó mỗi lời gọi repository đã tự commit xong.
     */
    private void afterCommit(Runnable action) {
        if (!TransactionSynchronizationManager.isSynchronizationActive()) {
            action.run();
            return;
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() {
                action.run();
            }
        });
    }

    /**
     * Ngắt realtime kiểu "bắn rồi quên": Centrifugo không trả lời cũng không được làm
     * hỏng thao tác gọi nó — mốc thu hồi trong DB mới là nguồn sự thật, và chặn ở tầng
     * HTTP đã đủ để phiên cũ không làm được gì.
     */
    private void disconnectRealtimeSessions(String userId) {
        centrifugoClient.disconnect(userId)
                .subscribe(
                        ignored -> {},
                        error -> log.warn("Không ngắt được kết nối realtime của userId={} sau khi thu hồi phiên: {}",
                                userId, error.getMessage()));
    }
}
