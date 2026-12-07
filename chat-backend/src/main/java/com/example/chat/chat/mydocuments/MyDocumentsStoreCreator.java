package com.example.chat.chat.mydocuments;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.common.UlidCreator;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;

/**
 * Feature 030 — Bước INSERT kho cá nhân, tách riêng để chạy trong transaction
 * của chính nó.
 *
 * <p>Đây không phải chia nhỏ cho vui: khi hai thiết bị cùng tạo kho, bên thua
 * đụng ràng buộc UNIQUE và Postgres huỷ nguyên transaction đang mở ("current
 * transaction is aborted"). Nếu insert nằm chung transaction với người gọi thì
 * câu đọc-lại ngay sau đó cũng chết theo, và bên thua không lấy được kho vừa
 * được bên thắng tạo. {@code REQUIRES_NEW} khoanh thiệt hại lại trong transaction
 * con, để người gọi vẫn đọc được bình thường.
 *
 * <p>Phải là bean riêng vì Spring bỏ qua {@code @Transactional} khi một bean tự
 * gọi method của chính nó.
 */
@Component
class MyDocumentsStoreCreator {

    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;

    MyDocumentsStoreCreator(ConversationRepository conversationRepo,
                            ConversationMemberRepository memberRepo) {
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    ConversationEntity create(String userId, String dmKey) {
        var conversation = new ConversationEntity(
                "c_" + UlidCreator.nextUlid(),
                ConversationEntity.TYPE_SELF, dmKey, null, userId, Instant.now());
        conversationRepo.saveAndFlush(conversation);
        memberRepo.save(new ConversationMemberEntity(
                conversation.getId(), userId,
                ConversationMemberEntity.ROLE_MEMBER, Instant.now()));
        return conversation;
    }
}
