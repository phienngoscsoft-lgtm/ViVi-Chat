package com.example.chat.chat.dm;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationRepository;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;

/**
 * Nguồn DUY NHẤT tạo (find-or-create) conversation DM cho một cặp user.
 *
 * <p>Trước đây logic này bị nhân bản ở {@code DmService}, {@code ForwardService},
 * {@code AppointmentService} với constructor member lệch tham số — dễ trôi hành vi
 * (BE-04). Gom về đây để mọi đường tạo DM cùng giữ một invariant: {@code dm_key}
 * ổn định (xem {@link ChannelNames#dmKey}) + đúng 2 member vai trò "member".
 */
@Service
public class DmProvisioningService {

    private final ConversationRepository conversationRepo;
    private final DmConversationCreator dmCreator;

    public DmProvisioningService(ConversationRepository conversationRepo,
                                 DmConversationCreator dmCreator) {
        this.conversationRepo = conversationRepo;
        this.dmCreator = dmCreator;
    }

    /**
     * Trả conversation DM của cặp {@code (userA, userB)}; tạo mới nếu chưa có.
     * Idempotent theo {@code dm_key} — gọi lại luôn trả cùng conversation.
     *
     * <p>Hai người nhắn nhau lần đầu cùng lúc thì cả hai cùng không thấy DM và cùng
     * tạo; {@code UNIQUE(dm_key)} để một bên thắng, bên thua đọc lại DM vừa được
     * tạo thay vì báo lỗi (rà soát DB 2026-09-26, P4).
     */
    public ConversationEntity getOrCreate(String userA, String userB) {
        String dmKey = ChannelNames.dmKey(userA, userB);
        return conversationRepo.findByDmKey(dmKey)
                .orElseGet(() -> createOrLoseRace(dmKey, userA, userB));
    }

    private ConversationEntity createOrLoseRace(String dmKey, String userA, String userB) {
        try {
            return dmCreator.create(dmKey, userA, userB);
        } catch (DataIntegrityViolationException raceLost) {
            return conversationRepo.findByDmKey(dmKey).orElseThrow(() -> raceLost);
        }
    }
}
