package com.example.chat.chat.mydocuments;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.common.ApiException;
import org.springframework.stereotype.Component;

/**
 * Feature 030 — Cổng quyền cho kho cá nhân.
 *
 * <p>Kho là hội thoại riêng tư tuyệt đối: đúng một người truy cập được (FR-005).
 * Gom kiểm tra vào một chỗ để mọi endpoint của feature dùng chung một luật, thay
 * vì mỗi controller tự so sánh id.
 */
@Component
public class MyDocumentsAccessGuard {

    private final ConversationRepository conversationRepo;

    public MyDocumentsAccessGuard(ConversationRepository conversationRepo) {
        this.conversationRepo = conversationRepo;
    }

    /**
     * Trả kho nếu {@code conversationId} đúng là kho của {@code callerId}.
     *
     * @throws ApiException 404 khi không tìm thấy hoặc không phải kho; 403 khi
     *                      là kho của người khác.
     */
    public ConversationEntity loadOwnedStore(String callerId, String conversationId) {
        var conversation = conversationRepo.findById(conversationId)
                .filter(ConversationEntity::isSelf)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy kho cá nhân"));
        if (!callerId.equals(conversation.getOwnerId())) {
            throw ApiException.forbidden("NOT_STORE_OWNER",
                    "Kho cá nhân chỉ chủ sở hữu truy cập được");
        }
        return conversation;
    }
}
