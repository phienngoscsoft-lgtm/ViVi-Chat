package com.example.chat.user;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.dm.ChannelNames;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.util.Map;

/**
 * Báo cho những người có hội thoại chung biết một tài khoản vừa bị khoá hoặc vừa
 * được mở khoá, để giao diện của họ đúng ngay thay vì đúng ở lần tải lại sau.
 *
 * <p>Không có lớp này, người khác chỉ phát hiện bằng cách va vào hậu quả: gõ xong
 * một tin nhắn rồi mới nhận {@code 403 PEER_DEACTIVATED}, hoặc thấy một thành viên
 * nhóm trông vẫn bình thường cho tới lần mở lại app kế tiếp.
 *
 * <p><b>Cố ý im lặng</b>: chỉ là tín hiệu để client làm mới dữ liệu — không push,
 * không sinh tin nhắn hệ thống lưu vào lịch sử. Ai bị khoá là chuyện nhân sự; nó
 * chỉ nên lộ ra đúng chỗ người dùng cần biết để khỏi thao tác vô ích (ô soạn tin,
 * danh sách thành viên), chứ không phải thành một dòng thông báo đọng lại trong
 * mọi nhóm.
 *
 * <p>Fan-out theo đúng khuôn {@link DisplayNameChangePropagator}: mỗi người nhận
 * một publish vào kênh cá nhân {@code system:<userId>} của họ.
 */
@Component
public class AccountStatusChangePropagator {

    private static final Logger log = LoggerFactory.getLogger(AccountStatusChangePropagator.class);

    static final String EVENT_TYPE = "user.account_status";

    private final CentrifugoClient centrifugo;
    private final ConversationMemberRepository memberRepo;

    public AccountStatusChangePropagator(CentrifugoClient centrifugo,
                                         ConversationMemberRepository memberRepo) {
        this.centrifugo = centrifugo;
        this.memberRepo = memberRepo;
    }

    /**
     * Gọi sau khi {@code users.deactivated_at} đã đổi thật sự.
     *
     * <p>Người bị khoá KHÔNG nằm trong danh sách nhận: kết nối realtime của họ vừa
     * bị ngắt ở bước trước, và phía họ đã có lớp phủ riêng khi request kế tiếp bị
     * chặn. Người vừa được mở khoá cũng vậy — họ còn chưa đăng nhập lại.
     *
     * @param active {@code true} khi vừa mở khoá, {@code false} khi vừa khoá
     */
    public void propagate(String userId, boolean active) {
        var payload = Map.<String, Object>of(
                "type", EVENT_TYPE,
                "userId", userId,
                "active", active,
                "at", System.currentTimeMillis());

        for (String receiverId : memberRepo.findPeerUserIds(userId)) {
            if (receiverId.equals(userId)) continue;
            publishFireAndForget(ChannelNames.system(receiverId), payload);
        }
    }

    /**
     * Centrifugo hỏng không được làm hỏng thao tác khoá: cờ trong DB mới là nguồn
     * sự thật, và mọi API đã trả trạng thái đúng — client chỉ chậm biết hơn.
     */
    private void publishFireAndForget(String channel, Object payload) {
        centrifugo.publish(channel, payload).subscribe(
                ok -> {},
                err -> log.warn("Publish {} lên kênh {} thất bại: {}",
                        EVENT_TYPE, channel, err.getMessage()));
    }
}
