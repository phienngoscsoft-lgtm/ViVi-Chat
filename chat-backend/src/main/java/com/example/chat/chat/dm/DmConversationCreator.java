package com.example.chat.chat.dm;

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
 * Bước INSERT một DM mới (conversation + đúng 2 member), tách riêng để chạy trong
 * transaction của chính nó — cùng lý do với {@code MyDocumentsStoreCreator}.
 *
 * <p>Khi hai người cùng tạo DM, bên thua đụng {@code UNIQUE(dm_key)} và Postgres huỷ
 * nguyên transaction đang mở. Nếu insert nằm chung transaction với request (gửi tin,
 * chuyển tiếp…) thì câu đọc-lại ngay sau đó cũng chết theo. {@code REQUIRES_NEW}
 * khoanh thiệt hại lại trong transaction con.
 *
 * <p>Hệ quả chấp nhận được: request gọi tới đây mà sau đó thất bại vẫn để lại một
 * DM rỗng — vô hại vì DM chỉ hiện trong danh sách khi đã có tin.
 *
 * <p>Phải là bean riêng vì Spring bỏ qua {@code @Transactional} khi một bean tự gọi
 * method của chính nó.
 */
@Component
class DmConversationCreator {

    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;

    DmConversationCreator(ConversationRepository conversationRepo,
                          ConversationMemberRepository memberRepo) {
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    ConversationEntity create(String dmKey, String userA, String userB) {
        var conversation = new ConversationEntity(
                "c_" + UlidCreator.nextUlid(),
                ConversationEntity.TYPE_DM, dmKey, null, userA, Instant.now());
        // saveAndFlush để va chạm dm_key nổ NGAY tại đây, không để dồn tới lúc commit.
        conversationRepo.saveAndFlush(conversation);
        memberRepo.save(new ConversationMemberEntity(
                conversation.getId(), userA, ConversationMemberEntity.ROLE_MEMBER, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(
                conversation.getId(), userB, ConversationMemberEntity.ROLE_MEMBER, Instant.now()));
        return conversation;
    }
}
