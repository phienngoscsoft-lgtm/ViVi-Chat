package com.example.chat.chat.room;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.dm.ChannelNames;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.util.List;

/**
 * Cắt một người khỏi các kênh realtime của nhóm ngay khi họ mất tư cách thành viên
 * (bị đá, bị chặn, tự rời).
 *
 * <p>Vì sao cần: token kênh Centrifugo còn hạn thì Centrifugo không tự cắt. App chính
 * chủ tự huỷ khi nhận {@code room.kicked}, nhưng client đã sửa đổi thì vẫn nghe toàn
 * bộ tin của nhóm tới khi token hết hạn (SEC-10). Sau khi bị cắt, muốn nghe lại phải
 * xin token kênh mới — và backend từ chối vì không còn là thành viên.
 */
@Component
public class RoomChannelEviction {

    private static final Logger log = LoggerFactory.getLogger(RoomChannelEviction.class);

    private final CentrifugoClient centrifugo;

    public RoomChannelEviction(CentrifugoClient centrifugo) {
        this.centrifugo = centrifugo;
    }

    /**
     * Chạy SAU commit: transaction rollback thì người đó vẫn là thành viên, cắt trước
     * là cắt nhầm. Lỗi Centrifugo chỉ ghi log — tư cách thành viên trong DB mới là
     * nguồn sự thật, và token hết hạn ngắn là lớp chặn thứ hai.
     */
    public void evictAfterCommit(String roomId, String userId) {
        afterCommit(() -> {
            for (String channel : List.of(ChannelNames.room(roomId), ChannelNames.typingRoom(roomId))) {
                // Lỗi ném ra trong afterCommit lan ngược lên request đã commit xong, biến
                // một lượt kick thành công thành lỗi 500 — nên chặn mọi lỗi ở đây.
                try {
                    centrifugo.unsubscribe(userId, channel).subscribe(
                            ignored -> { },
                            error -> warnNotEvicted(userId, channel, error));
                } catch (RuntimeException e) {
                    warnNotEvicted(userId, channel, e);
                }
            }
        });
    }

    private static void warnNotEvicted(String userId, String channel, Throwable error) {
        log.warn("Không cắt được userId={} khỏi kênh {}: {}", userId, channel, error.getMessage());
    }

    private static void afterCommit(Runnable action) {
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
}
