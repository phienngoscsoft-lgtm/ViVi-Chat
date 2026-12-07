package com.example.chat.work;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.user.TaggedTestUsers;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.util.Map;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** IT cho POST /api/tasks — tạo nhiệm vụ. */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class TaskControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private AppJwtService jwt;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;
    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;
    private String creatorToken;
    private String assigneeId;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "task");
        String creatorId = users.create("creator");
        assigneeId = users.create("assignee");
        creatorToken = jwt.issue(creatorId, users.username("creator"));
    }

    @AfterEach
    void tearDown() {
        // tasks.creator_id / assignee_id tham chiếu users: dọn nhiệm vụ trước khi xoá user.
        jdbc.update("delete from tasks where title like 'IT-task%'");
        users.deleteAll();
    }

    @Nested
    @DisplayName("POST /api/tasks — Tạo nhiệm vụ")
    class CreateTask {

        @Test
        @DisplayName("Giao cho người có thật, không gắn hội thoại → 200")
        void create_valid_returns200() throws Exception {
            mvc.perform(post("/api/tasks")
                            .header("Authorization", "Bearer " + creatorToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "title", "IT-task hợp lệ",
                                    "assigneeId", assigneeId))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.assigneeId").value(assigneeId));
        }

        @Test
        @DisplayName("SEC-25: Giao cho người không tồn tại → 400 INVALID_ASSIGNEE (trước đây 500 vì vỡ khoá ngoại)")
        void create_unknownAssignee_returns400() throws Exception {
            mvc.perform(post("/api/tasks")
                            .header("Authorization", "Bearer " + creatorToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "title", "IT-task người lạ",
                                    "assigneeId", "u_khong_ton_tai"))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_ASSIGNEE"));
        }

        @Test
        @DisplayName("SEC-25: Gắn vào hội thoại mình không phải thành viên → 403 NOT_A_MEMBER")
        void create_inConversationNotMember_returns403() throws Exception {
            mvc.perform(post("/api/tasks")
                            .header("Authorization", "Bearer " + creatorToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "title", "IT-task hội thoại lạ",
                                    "assigneeId", assigneeId,
                                    "conversationId", "c_khong_phai_cua_toi"))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));
        }
    }
}
