package com.example.chat.chat.dm;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;

/**
 * Unit test {@link DmConversationCreator}: bước INSERT một DM phải giữ bất biến
 * BE-04 — đúng 2 member, cả hai vai trò "member", cùng conversationId.
 */
class DmConversationCreatorTest {

    private static final String USER_A = "u_alice";
    private static final String USER_B = "u_bob";

    private final ConversationRepository conversationRepo = mock(ConversationRepository.class);
    private final ConversationMemberRepository memberRepo = mock(ConversationMemberRepository.class);
    private final DmConversationCreator creator = new DmConversationCreator(conversationRepo, memberRepo);

    @Test
    @DisplayName("Tạo DM → conversation type=dm + đúng 2 member vai trò member, flush ngay để va chạm dm_key lộ tại chỗ")
    void create_newDm_insertsConversationAndTwoMembers() {
        // given
        String dmKey = ChannelNames.dmKey(USER_A, USER_B);

        // when
        var result = creator.create(dmKey, USER_A, USER_B);

        // then — conversation mới là DM, flush ngay (không dồn tới commit)
        assertThat(result.getType()).isEqualTo(ConversationEntity.TYPE_DM);
        assertThat(result.getDmKey()).isEqualTo(dmKey);
        verify(conversationRepo).saveAndFlush(result);

        // then — đúng 2 member, cả hai vai trò "member", cùng conversationId
        var memberCaptor = ArgumentCaptor.forClass(ConversationMemberEntity.class);
        verify(memberRepo, times(2)).save(memberCaptor.capture());
        var members = memberCaptor.getAllValues();
        assertThat(members)
                .allSatisfy(m -> {
                    assertThat(m.getConversationId()).isEqualTo(result.getId());
                    assertThat(m.getRole()).isEqualTo(ConversationMemberEntity.ROLE_MEMBER);
                });
        assertThat(members).extracting(ConversationMemberEntity::getUserId)
                .containsExactlyInAnyOrder(USER_A, USER_B);
    }
}
