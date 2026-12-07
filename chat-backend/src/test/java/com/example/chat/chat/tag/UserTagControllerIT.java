package com.example.chat.chat.tag;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 028 — IT cho /api/tags (quản lý thẻ phân loại) và ảnh hưởng của thẻ
 * lên phân loại hội thoại đã gán.
 *
 * Hành vi được verify:
 *  - Seed 6 thẻ mặc định cho user chưa có thẻ nào
 *  - Tạo / sửa / xoá thẻ, chặn trùng tên trong cùng user
 *  - Xoá thẻ thì gỡ phân loại khỏi hội thoại đang mang thẻ
 *  - Sắp lại thứ tự thẻ
 *  - Gán trọn bộ hội thoại cho thẻ (khối "Conversation labels")
 *  - Thẻ là dữ liệu riêng: không đọc/sửa/gán được thẻ của người khác
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class UserTagControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private UserTagRepository tagRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String aliceToken;
    private String bobId;
    private String bobToken;

    @BeforeEach
    void setUp() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        tagRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        aliceId = alice.getId();
        bobId = bob.getId();
        aliceToken = jwt.issue(aliceId, "alice");
        bobToken = jwt.issue(bobId, "bob");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("GET /api/tags")
    class ListTags {

        @Test
        @DisplayName("User chưa có thẻ nào → seed 6 thẻ mặc định theo đúng thứ tự")
        void list_userWithoutTags_seedsSixDefaults() throws Exception {
            mvc.perform(get("/api/tags").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(6))
                    .andExpect(jsonPath("$.items[0].name").value("Khách hàng"))
                    .andExpect(jsonPath("$.items[0].color").value("#FF424E"))
                    .andExpect(jsonPath("$.items[0].orderIndex").value(0))
                    .andExpect(jsonPath("$.items[5].name").value("Đồng nghiệp"));
        }

        @Test
        @DisplayName("Gọi lại lần hai → vẫn 6 thẻ, không seed chồng")
        void list_calledTwice_doesNotDuplicateDefaults() throws Exception {
            listTagIds(aliceToken);

            mvc.perform(get("/api/tags").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(6));
            assertThat(tagRepo.findByUserIdOrderByOrderIndexAsc(aliceId)).hasSize(6);
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void list_withoutToken_returns401() throws Exception {
            mvc.perform(get("/api/tags"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("POST /api/tags")
    class CreateTag {

        @Test
        @DisplayName("Tên + màu hợp lệ → 200, thẻ mới xếp cuối danh sách")
        void create_validInput_appendsAtEnd() throws Exception {
            listTagIds(aliceToken); // seed 6 thẻ mặc định trước

            mvc.perform(post("/api/tags")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("""
                                    { "name": "Đối tác", "color": "#123456" }
                                    """))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.name").value("Đối tác"))
                    .andExpect(jsonPath("$.color").value("#123456"))
                    .andExpect(jsonPath("$.orderIndex").value(6));
        }

        @Test
        @DisplayName("Tên trùng thẻ đã có (không phân biệt hoa thường) → 409 TAG_NAME_EXISTS")
        void create_duplicateNameCaseInsensitive_returns409() throws Exception {
            listTagIds(aliceToken);

            mvc.perform(post("/api/tags")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("""
                                    { "name": "công việc", "color": "#123456" }
                                    """))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("TAG_NAME_EXISTS"));
        }

        @Test
        @DisplayName("Màu không phải hex #RRGGBB → 400 VALIDATION_FAILED")
        void create_invalidColor_returns400() throws Exception {
            mvc.perform(post("/api/tags")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("""
                                    { "name": "Đối tác", "color": "red" }
                                    """))
                    .andExpect(status().isBadRequest());
        }

        @Test
        @DisplayName("Kèm conversationIds → tạo thẻ và gán luôn hội thoại đó")
        void create_withConversationIds_assignsThem() throws Exception {
            var conversationId = saveDmWithBob();

            var body = """
                    { "name": "Đối tác", "color": "#123456", "conversationIds": ["%s"] }
                    """.formatted(conversationId);
            var response = mvc.perform(post("/api/tags")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString();
            var tagId = json.readTree(response).get("id").asText();

            assertThat(assignedTagIdOf(conversationId, aliceId))
                    .as("hội thoại phải mang thẻ vừa tạo")
                    .isEqualTo(tagId);
        }

        @Test
        @DisplayName("Gán hội thoại mình không phải thành viên → 403 FORBIDDEN")
        void create_withForeignConversation_returns403() throws Exception {
            var foreignConversation = saveRoomWithoutAlice();

            mvc.perform(post("/api/tags")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("""
                                    { "name": "Đối tác", "color": "#123456", "conversationIds": ["%s"] }
                                    """.formatted(foreignConversation)))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));
        }
    }

    @Nested
    @DisplayName("PUT /api/tags/{tagId}")
    class UpdateTag {

        @Test
        @DisplayName("Đổi tên + màu → 200, hội thoại đã gán vẫn giữ nguyên thẻ")
        void update_renameAndRecolor_keepsAssignments() throws Exception {
            var conversationId = saveDmWithBob();
            var tagId = listTagIds(aliceToken).get(0);
            assignTag(aliceToken, conversationId, tagId);

            mvc.perform(put("/api/tags/" + tagId)
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("""
                                    { "name": "Khách VIP", "color": "#00FF00" }
                                    """))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.name").value("Khách VIP"))
                    .andExpect(jsonPath("$.color").value("#00FF00"));

            assertThat(assignedTagIdOf(conversationId, aliceId))
                    .as("đổi tên thẻ không được làm mất phân loại đã gán")
                    .isEqualTo(tagId);
        }

        @Test
        @DisplayName("Sửa thẻ của người khác → 404 TAG_NOT_FOUND")
        void update_foreignTag_returns404() throws Exception {
            var bobTagId = listTagIds(bobToken).get(0);

            mvc.perform(put("/api/tags/" + bobTagId)
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("""
                                    { "name": "Chiếm thẻ", "color": "#00FF00" }
                                    """))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("TAG_NOT_FOUND"));
        }
    }

    @Nested
    @DisplayName("DELETE /api/tags/{tagId}")
    class DeleteTag {

        @Test
        @DisplayName("Xoá thẻ đang gán → 200 kèm số hội thoại bị gỡ phân loại")
        void delete_assignedTag_unassignsConversations() throws Exception {
            var conversationId = saveDmWithBob();
            var tagId = listTagIds(aliceToken).get(0);
            assignTag(aliceToken, conversationId, tagId);

            mvc.perform(delete("/api/tags/" + tagId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.unassignedConversations").value(1));

            assertThat(assignedTagIdOf(conversationId, aliceId))
                    .as("hội thoại phải hết phân loại sau khi thẻ bị xoá")
                    .isNull();
            assertThat(listTagIds(aliceToken)).hasSize(5);
        }

        @Test
        @DisplayName("Xoá thẻ của người khác → 404 TAG_NOT_FOUND")
        void delete_foreignTag_returns404() throws Exception {
            var bobTagId = listTagIds(bobToken).get(0);

            mvc.perform(delete("/api/tags/" + bobTagId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
            assertThat(tagRepo.findById(bobTagId)).isPresent();
        }
    }

    @Nested
    @DisplayName("PUT /api/tags/order")
    class ReorderTags {

        @Test
        @DisplayName("Gửi đủ id theo thứ tự mới → danh sách trả về theo đúng thứ tự đó")
        void reorder_completeList_appliesNewOrder() throws Exception {
            var tagIds = listTagIds(aliceToken);
            var reversed = new ArrayList<>(tagIds);
            Collections.reverse(reversed);

            mvc.perform(put("/api/tags/order")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("tagIds", reversed))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].id").value(reversed.get(0)))
                    .andExpect(jsonPath("$.items[5].id").value(reversed.get(5)));
        }

        @Test
        @DisplayName("Gửi thiếu id → 400 INVALID_TAG_ORDER, thứ tự cũ giữ nguyên")
        void reorder_partialList_returns400() throws Exception {
            var tagIds = listTagIds(aliceToken);

            mvc.perform(put("/api/tags/order")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("tagIds", tagIds.subList(0, 3)))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_TAG_ORDER"));

            assertThat(listTagIds(aliceToken)).isEqualTo(tagIds);
        }
    }

    @Nested
    @DisplayName("PUT /api/tags/{tagId}/conversations")
    class SetTagConversations {

        @Test
        @DisplayName("Gửi tập mới → hội thoại ngoài tập bị gỡ thẻ, trong tập được gán")
        void setConversations_replacesPreviousAssignment() throws Exception {
            var keptConversation = saveDmWithBob();
            var droppedConversation = saveRoomWithAlice();
            var tagId = listTagIds(aliceToken).get(0);
            assignTag(aliceToken, droppedConversation, tagId);

            mvc.perform(put("/api/tags/" + tagId + "/conversations")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("conversationIds", List.of(keptConversation)))))
                    .andExpect(status().isOk());

            assertThat(assignedTagIdOf(keptConversation, aliceId)).isEqualTo(tagId);
            assertThat(assignedTagIdOf(droppedConversation, aliceId))
                    .as("hội thoại không còn trong tập phải bị gỡ thẻ")
                    .isNull();
        }

        @Test
        @DisplayName("Gửi danh sách rỗng → gỡ hết hội thoại khỏi thẻ")
        void setConversations_emptyList_clearsAll() throws Exception {
            var conversationId = saveDmWithBob();
            var tagId = listTagIds(aliceToken).get(0);
            assignTag(aliceToken, conversationId, tagId);

            mvc.perform(put("/api/tags/" + tagId + "/conversations")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("conversationIds", List.of()))))
                    .andExpect(status().isOk());

            assertThat(assignedTagIdOf(conversationId, aliceId)).isNull();
        }
    }

    @Nested
    @DisplayName("PUT /api/conversations/{id}/tag")
    class AssignTagToConversation {

        @Test
        @DisplayName("Gán thẻ của mình → 200, summary trả về assignedTagId")
        void assign_ownTag_returnsTagIdInSummary() throws Exception {
            // given — danh sách hội thoại chỉ trả về hội thoại đã có tin nhắn
            var conversationId = saveDmWithBob();
            seedMessage(conversationId);
            var tagId = listTagIds(aliceToken).get(0);

            assignTag(aliceToken, conversationId, tagId);

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].assignedTagId").value(tagId));
        }

        @Test
        @DisplayName("Gán thẻ của người khác → 404 TAG_NOT_FOUND, hội thoại không đổi")
        void assign_foreignTag_returns404() throws Exception {
            var conversationId = saveDmWithBob();
            var bobTagId = listTagIds(bobToken).get(0);

            mvc.perform(put("/api/conversations/" + conversationId + "/tag")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("""
                                    { "tagId": "%s" }
                                    """.formatted(bobTagId)))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("TAG_NOT_FOUND"));

            assertThat(assignedTagIdOf(conversationId, aliceId)).isNull();
        }

        @Test
        @DisplayName("Gán tagId = null → bỏ phân loại")
        void assign_nullTag_clearsAssignment() throws Exception {
            var conversationId = saveDmWithBob();
            var tagId = listTagIds(aliceToken).get(0);
            assignTag(aliceToken, conversationId, tagId);

            assignTag(aliceToken, conversationId, null);

            assertThat(assignedTagIdOf(conversationId, aliceId)).isNull();
        }
    }

    // --- helpers ---

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private String saveDmWithBob() {
        var sorted = aliceId.compareTo(bobId) <= 0 ? aliceId + "_" + bobId : bobId + "_" + aliceId;
        var conv = conversationRepo.save(new ConversationEntity(
                newConversationId(), "dm", sorted, null, aliceId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), bobId, "member", Instant.now()));
        return conv.getId();
    }

    private String saveRoomWithAlice() {
        var conv = conversationRepo.save(new ConversationEntity(
                newConversationId(), "room", null, "Nhóm của Alice", aliceId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "admin", Instant.now()));
        return conv.getId();
    }

    private String saveRoomWithoutAlice() {
        var conv = conversationRepo.save(new ConversationEntity(
                newConversationId(), "room", null, "Nhóm của Bob", bobId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), bobId, "admin", Instant.now()));
        return conv.getId();
    }

    private String newConversationId() {
        return "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16);
    }

    private void seedMessage(String conversationId) {
        messageRepo.save(new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                conversationId, aliceId, null, "text", "xin chào", Instant.now()));
    }

    /** Danh sách id thẻ theo thứ tự hiện hành (gọi lần đầu sẽ seed bộ mặc định). */
    private List<String> listTagIds(String token) throws Exception {
        var response = mvc.perform(get("/api/tags").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        var items = json.readTree(response).get("items");
        return items.findValuesAsText("id");
    }

    private void assignTag(String token, String conversationId, String tagId) throws Exception {
        var body = tagId == null ? "{ \"tagId\": null }" : "{ \"tagId\": \"%s\" }".formatted(tagId);
        mvc.perform(put("/api/conversations/" + conversationId + "/tag")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isOk());
    }

    private String assignedTagIdOf(String conversationId, String userId) {
        return memberRepo.findById(new ConversationMemberEntity.Key(conversationId, userId))
                .orElseThrow()
                .getAssignedTagId();
    }
}
