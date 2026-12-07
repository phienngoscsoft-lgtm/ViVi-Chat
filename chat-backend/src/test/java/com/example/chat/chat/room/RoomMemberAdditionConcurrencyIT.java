package com.example.chat.chat.room;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.common.ApiException;
import com.example.chat.common.SimultaneousCalls;
import com.example.chat.common.SimultaneousCalls.Outcome;
import com.example.chat.config.AppProperties;
import com.example.chat.user.TaggedTestUsers;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import reactor.core.publisher.Mono;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

/**
 * Thêm người vào nhóm đồng thời. Rà soát DB 2026-09-26: trần thành viên và kiểm "đã
 * là thành viên" đều là đếm/kiểm-rồi-chèn không khoá, nên hai lượt thêm cùng lúc làm
 * nhóm vượt trần, hoặc lượt sau đụng khoá chính và nhận 500.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Thêm thành viên nhóm đồng thời (RoomMemberAdditionConcurrencyIT)")
class RoomMemberAdditionConcurrencyIT {

    private static final int RACE_ROUNDS = 5;

    @Autowired private RoomService roomService;
    @Autowired private RoomMembershipService membershipService;
    @Autowired private AppProperties props;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;
    private String ownerId;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "rma");
        ownerId = users.create("owner");
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Test
    @DisplayName("Nhóm còn đúng một chỗ, thêm hai người khác nhau cùng lúc → chỉ một người vào, lượt kia nhận MEMBER_LIMIT_EXCEEDED")
    void addMembers_lastSeatConcurrently_neverExceedsLimit() {
        // given — nhóm đã có (trần - 1) thành viên, dùng lại cho mọi vòng
        int maxMembers = props.room().maxMembers();
        List<String> filler = createUsers("filler", maxMembers - 2);

        for (int round = 0; round < RACE_ROUNDS; round++) {
            String roomId = roomOf(filler, "vòng " + round);
            String first = users.create("first" + round);
            String second = users.create("second" + round);

            // when
            var outcomes = SimultaneousCalls.run(
                    () -> membershipService.addMembers(ownerId, roomId, new RoomDtos.AddMembersRequest(List.of(first))),
                    () -> membershipService.addMembers(ownerId, roomId, new RoomDtos.AddMembersRequest(List.of(second))));

            // then
            assertThat(memberCountOf(roomId)).as("vòng %d: nhóm không vượt trần", round).isEqualTo(maxMembers);
            assertThat(outcomes).extracting(RoomMemberAdditionConcurrencyIT::errorCodeOf)
                    .as("vòng %d: lượt thua bị từ chối vì nhóm đầy", round)
                    .containsExactlyInAnyOrder(null, "MEMBER_LIMIT_EXCEEDED");
        }
    }

    @Test
    @DisplayName("Hai lượt thêm CÙNG một người cùng lúc → người đó vào một lần, lượt kia nhận 400 MEMBER_ALREADY_EXISTS thay vì 500")
    void addMembers_samePersonConcurrently_admitsOnceAndRejectsDuplicate() {
        List<String> founders = createUsers("founder", 2);
        for (int round = 0; round < RACE_ROUNDS; round++) {
            // given
            String roomId = roomOf(founders, "vòng " + round);
            String newcomer = users.create("newcomer" + round);
            var request = new RoomDtos.AddMembersRequest(List.of(newcomer));

            // when
            var outcomes = SimultaneousCalls.run(
                    () -> membershipService.addMembers(ownerId, roomId, request),
                    () -> membershipService.addMembers(ownerId, roomId, request));

            // then
            assertThat(outcomes).extracting(RoomMemberAdditionConcurrencyIT::errorCodeOf)
                    .as("vòng %d: lượt sau thấy người đó đã là thành viên", round)
                    .containsExactlyInAnyOrder(null, "MEMBER_ALREADY_EXISTS");
            assertThat(memberCountOf(roomId)).as("vòng %d", round).isEqualTo(founders.size() + 2);
        }
    }

    private List<String> createUsers(String role, int count) {
        var ids = new ArrayList<String>();
        for (int i = 0; i < count; i++) {
            ids.add(users.create(role + i));
        }
        return ids;
    }

    private String roomOf(List<String> memberIds, String name) {
        return roomService.createRoom(ownerId, new RoomDtos.CreateRoomRequest(name, memberIds, null)).id();
    }

    private int memberCountOf(String roomId) {
        return jdbc.queryForObject(
                "select count(*) from conversation_members where conversation_id = ?", Integer.class, roomId);
    }

    private static String errorCodeOf(Outcome<?> outcome) {
        return outcome.error() instanceof ApiException apiError ? apiError.getCode() : null;
    }
}
