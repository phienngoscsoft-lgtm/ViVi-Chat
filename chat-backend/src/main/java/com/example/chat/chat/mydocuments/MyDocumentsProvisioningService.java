package com.example.chat.chat.mydocuments;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;

/**
 * Feature 030 — Nguồn DUY NHẤT tạo (find-or-create) kho cá nhân "My Documents".
 *
 * <p>Kho KHÔNG đi qua {@code DmService}: đường đó chặn tường minh "Cannot DM
 * yourself", và nới lỏng nó sẽ khiến mọi luồng DM hiện có có thể vô tình đẻ ra
 * hội thoại self.
 */
@Service
public class MyDocumentsProvisioningService {

    private final ConversationRepository conversationRepo;
    private final MyDocumentsStoreCreator storeCreator;

    public MyDocumentsProvisioningService(ConversationRepository conversationRepo,
                                          MyDocumentsStoreCreator storeCreator) {
        this.conversationRepo = conversationRepo;
        this.storeCreator = storeCreator;
    }

    /**
     * Trả kho cá nhân của {@code userId}; tạo mới ở lần cần đến đầu tiên (FR-002).
     *
     * <p>Idempotent theo {@code dm_key = "self:<userId>"} — cột này đã có ràng
     * buộc UNIQUE nên bất biến "mỗi người đúng một kho" (FR-001) do DB giữ, không
     * phụ thuộc tầng ứng dụng. Hai thiết bị gọi cùng lúc thì một bên thắng, bên
     * thua đọc lại kho vừa được tạo (SC-006).
     */
    public ConversationEntity getOrCreate(String userId) {
        String dmKey = ChannelNames.selfDmKey(userId);
        return conversationRepo.findByDmKey(dmKey)
                .orElseGet(() -> createOrLoseRace(userId, dmKey));
    }

    private ConversationEntity createOrLoseRace(String userId, String dmKey) {
        try {
            return storeCreator.create(userId, dmKey);
        } catch (DataIntegrityViolationException raceLost) {
            return conversationRepo.findByDmKey(dmKey).orElseThrow(() -> raceLost);
        }
    }
}
