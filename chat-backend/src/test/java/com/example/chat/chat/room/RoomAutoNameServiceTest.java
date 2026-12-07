package com.example.chat.chat.room;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@DisplayName("RoomAutoNameService — tên nhóm ghép từ tên thành viên")
class RoomAutoNameServiceTest {

    private static final Instant BASE_TIME = Instant.parse("2026-08-09T10:00:00Z");

    private ConversationRepository conversationRepo;
    private ConversationMemberRepository memberRepo;
    private UserRepository userRepo;
    private RoomAutoNameService service;

    @BeforeEach
    void setUp() {
        conversationRepo = mock(ConversationRepository.class);
        memberRepo = mock(ConversationMemberRepository.class);
        userRepo = mock(UserRepository.class);
        service = new RoomAutoNameService(conversationRepo, memberRepo, userRepo,
                mock(OutboxService.class));
    }

    private void givenUser(String id, String displayName) {
        when(userRepo.findById(id)).thenReturn(Optional.of(
                new User(id, id, "hash", displayName, BASE_TIME, null, null)));
    }

    /** Thành viên nhóm theo thứ tự vào nhóm — mỗi người cách nhau 1 phút. */
    private void givenMembers(String roomId, String... userIds) {
        var members = new java.util.ArrayList<ConversationMemberEntity>();
        for (int i = 0; i < userIds.length; i++) {
            members.add(new ConversationMemberEntity(
                    roomId, userIds[i], ConversationMemberEntity.ROLE_MEMBER,
                    BASE_TIME.plusSeconds(60L * i)));
        }
        when(memberRepo.findByConversationId(roomId)).thenReturn(members);
    }

    private ConversationEntity room(String currentName, boolean nameIsAuto, String createdBy) {
        var room = new ConversationEntity(
                "r1", ConversationEntity.TYPE_ROOM, null, currentName, createdBy, BASE_TIME);
        room.setNameIsAuto(nameIsAuto);
        return room;
    }

    @Nested
    @DisplayName("Ghép lại tên nhóm")
    class Recompute {

        @Test
        @DisplayName("Nhóm tên tự sinh, một thành viên đổi tên → ghép lại và lưu tên mới")
        void shouldReturnNewName_whenMemberRenamedInAutoNamedRoom() {
            // given — nhóm đang mang tên cũ của An
            givenMembers("r1", "u1", "u2");
            givenUser("u1", "An mới");
            givenUser("u2", "Bình");
            var room = room("An cũ, Bình", true, "u1");

            // when
            String newName = service.recompute(room);

            // then
            assertThat(newName).isEqualTo("An mới, Bình");
            assertThat(room.getName()).isEqualTo("An mới, Bình");
            verify(conversationRepo).save(room);
        }

        @Test
        @DisplayName("Nhóm đã đặt tên tay → không bao giờ bị ghi đè")
        void shouldReturnNull_whenRoomNameIsManual() {
            var room = room("Team Dev", false, "u1");

            String newName = service.recompute(room);

            assertThat(newName).isNull();
            assertThat(room.getName()).isEqualTo("Team Dev");
            verify(conversationRepo, never()).save(any());
        }

        @Test
        @DisplayName("Tên ghép ra trùng tên đang lưu → trả null để khỏi phát sự kiện thừa")
        void shouldReturnNull_whenRecomputedNameUnchanged() {
            givenMembers("r1", "u1", "u2");
            givenUser("u1", "An");
            givenUser("u2", "Bình");
            var room = room("An, Bình", true, "u1");

            assertThat(service.recompute(room)).isNull();
            verify(conversationRepo, never()).save(any());
        }

        @Test
        @DisplayName("Người tạo nhóm luôn đứng đầu, kể cả khi vào nhóm sau người khác")
        void shouldPutCreatorFirst_whenCreatorJoinedLater() {
            // given — u2 có joined_at sớm hơn, nhưng u1 mới là người tạo
            givenMembers("r1", "u2", "u1");
            givenUser("u1", "An");
            givenUser("u2", "Bình");
            var room = room("cũ", true, "u1");

            assertThat(service.recompute(room)).isEqualTo("An, Bình");
        }

        @Test
        @DisplayName("Nhóm trên 3 người → chỉ lấy 3 tên đầu và thêm dấu '…'")
        void shouldTruncateWithEllipsis_whenMoreThanThreeMembers() {
            givenMembers("r1", "u1", "u2", "u3", "u4");
            givenUser("u1", "An");
            givenUser("u2", "Bình");
            givenUser("u3", "Cường");
            givenUser("u4", "Dũng");
            var room = room("cũ", true, "u1");

            assertThat(service.recompute(room)).isEqualTo("An, Bình, Cường…");
        }
    }

    @Nested
    @DisplayName("Tên mặc định lúc tạo nhóm")
    class GenerateForNewRoom {

        @Test
        @DisplayName("Ghép tên người tạo + tối đa 2 thành viên đầu")
        void shouldJoinCreatorAndFirstTwoMembers() {
            givenUser("u1", "An");
            var others = List.of(
                    new User("u2", "u2", "h", "Bình", BASE_TIME, null, null),
                    new User("u3", "u3", "h", "Cường", BASE_TIME, null, null));

            assertThat(service.generateForNewRoom("u1", others)).isEqualTo("An, Bình, Cường");
        }

        @Test
        @DisplayName("Còn thành viên chưa được ghép → thêm dấu '…'")
        void shouldAppendEllipsis_whenMembersRemain() {
            givenUser("u1", "An");
            var others = List.of(
                    new User("u2", "u2", "h", "Bình", BASE_TIME, null, null),
                    new User("u3", "u3", "h", "Cường", BASE_TIME, null, null),
                    new User("u4", "u4", "h", "Dũng", BASE_TIME, null, null));

            assertThat(service.generateForNewRoom("u1", others)).isEqualTo("An, Bình, Cường…");
        }
    }
}
