package com.example.chat.chat.dm;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.dao.DataIntegrityViolationException;

import java.time.Instant;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * BE-04 — Unit test {@link DmProvisioningService}: nguồn duy nhất find-or-create
 * DM. Mock repository + bước tạo (boundary với DB), verify: dm_key ổn định,
 * idempotent (đã có → không tạo lại), và bên thua cuộc đua tạo đọc lại DM của bên
 * thắng thay vì báo lỗi (P4). Bất biến "đúng 2 member" nằm ở
 * {@link DmConversationCreatorTest}.
 */
class DmProvisioningServiceTest {

    private ConversationRepository conversationRepo;
    private DmConversationCreator dmCreator;
    private DmProvisioningService service;

    private static final String USER_A = "u_alice";
    private static final String USER_B = "u_bob";
    private static final String DM_KEY = ChannelNames.dmKey(USER_A, USER_B);

    @BeforeEach
    void setUp() {
        conversationRepo = mock(ConversationRepository.class);
        dmCreator = mock(DmConversationCreator.class);
        service = new DmProvisioningService(conversationRepo, dmCreator);
    }

    @Nested
    @DisplayName("getOrCreate")
    class GetOrCreate {

        @Test
        @DisplayName("DM đã tồn tại → trả lại conversation cũ, KHÔNG tạo mới")
        void getOrCreate_existingDm_returnsExistingWithoutCreating() {
            // given — đã có conversation cho cặp (alice, bob)
            var existing = dmConversation("c_existing");
            when(conversationRepo.findByDmKey(DM_KEY)).thenReturn(Optional.of(existing));

            // when
            var result = service.getOrCreate(USER_A, USER_B);

            // then — trả đúng conversation cũ, không tạo gì thêm
            assertThat(result).isSameAs(existing);
            verify(dmCreator, never()).create(anyString(), anyString(), anyString());
        }

        @Test
        @DisplayName("DM chưa tồn tại → giao cho bước tạo với dm_key chuẩn hoá, trả conversation vừa tạo")
        void getOrCreate_missingDm_delegatesCreation() {
            // given
            var created = dmConversation("c_new");
            when(conversationRepo.findByDmKey(any())).thenReturn(Optional.empty());
            when(dmCreator.create(DM_KEY, USER_A, USER_B)).thenReturn(created);

            // when
            var result = service.getOrCreate(USER_A, USER_B);

            // then
            assertThat(result).isSameAs(created);
        }

        @Test
        @DisplayName("dm_key độc lập thứ tự tham số → (a,b) và (b,a) cùng một khóa")
        void getOrCreate_argOrderIndependent_sameDmKeyLookup() {
            // given
            when(conversationRepo.findByDmKey(any())).thenReturn(Optional.empty());

            // when — gọi với thứ tự đảo ngược
            service.getOrCreate(USER_B, USER_A);

            // then — vẫn tra cùng dm_key chuẩn hóa
            var keyCaptor = ArgumentCaptor.forClass(String.class);
            verify(conversationRepo).findByDmKey(keyCaptor.capture());
            assertThat(keyCaptor.getValue()).isEqualTo(DM_KEY);
        }
    }

    @Nested
    @DisplayName("Đua tạo DM (P4)")
    class CreationRace {

        @Test
        @DisplayName("Thua cuộc đua (UNIQUE dm_key) → đọc lại và trả DM bên kia vừa tạo, không ném lỗi")
        void getOrCreate_raceLost_returnsWinnersConversation() {
            // given — lần tra đầu chưa thấy; bước tạo đụng UNIQUE; lần tra lại thấy DM của bên thắng
            var winners = dmConversation("c_winner");
            when(conversationRepo.findByDmKey(DM_KEY))
                    .thenReturn(Optional.empty())
                    .thenReturn(Optional.of(winners));
            when(dmCreator.create(DM_KEY, USER_A, USER_B))
                    .thenThrow(new DataIntegrityViolationException("duplicate dm_key"));

            // when
            var result = service.getOrCreate(USER_A, USER_B);

            // then
            assertThat(result).isSameAs(winners);
        }

        @Test
        @DisplayName("Vi phạm ràng buộc nhưng đọc lại vẫn không thấy DM → ném lại lỗi gốc, không che lỗi thật")
        void getOrCreate_integrityViolationWithoutWinner_rethrows() {
            // given
            var violation = new DataIntegrityViolationException("lỗi ràng buộc khác");
            when(conversationRepo.findByDmKey(DM_KEY)).thenReturn(Optional.empty());
            when(dmCreator.create(DM_KEY, USER_A, USER_B)).thenThrow(violation);

            // when / then
            assertThatThrownBy(() -> service.getOrCreate(USER_A, USER_B)).isSameAs(violation);
        }
    }

    private static ConversationEntity dmConversation(String id) {
        return new ConversationEntity(id, ConversationEntity.TYPE_DM, DM_KEY, null, USER_A, Instant.now());
    }
}
