package com.example.chat.userdata;

import com.example.chat.auth.PasswordHasher;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.attachment.StorageClient;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.UlidCreator;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import com.example.chat.user.UserRole;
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
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import reactor.core.publisher.Mono;

import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.zip.ZipInputStream;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;
import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Xuất / xoá dữ liệu người dùng (UserDataIT)")
class UserDataIT {

    private static final String PASSWORD = "matkhau123";
    private static final byte[] FILE_BYTES = "noi dung bao cao".getBytes(StandardCharsets.UTF_8);

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserRepository userRepository;
    @Autowired private PasswordHasher hasher;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private MessageRepository messageRepo;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private StorageClient storage;

    private User admin;
    private User alice;
    private User bob;
    private String dmId;
    private final String tag = "ud" + UlidCreator.nextUlid().substring(20).toLowerCase();

    @BeforeEach
    void setUp() {
        admin = userRepository.updateRole(createUser("admin"), UserRole.ADMIN);
        alice = userRepository.findById(createUser("alice")).orElseThrow();
        bob = userRepository.findById(createUser("bob")).orElseThrow();
        dmId = dmProvisioning.getOrCreate(alice.id(), bob.id()).getId();
        when(storage.open(anyString())).thenAnswer(inv -> new ByteArrayInputStream(FILE_BYTES));
        // Ẩn danh hồ sơ lan tên mới qua realtime — mock phải trả Mono thật.
        when(centrifugoClient.publish(anyString(), any())).thenReturn(Mono.empty());
    }

    @AfterEach
    void tearDown() {
        jdbc.update("DELETE FROM messages WHERE conversation_id = ?", dmId);
        jdbc.update("DELETE FROM conversation_members WHERE conversation_id = ?", dmId);
        jdbc.update("DELETE FROM conversations WHERE id = ?", dmId);
        jdbc.update("DELETE FROM users WHERE id IN (?, ?, ?)", admin.id(), alice.id(), bob.id());
    }

    private String createUser(String role) {
        return userRepository.save(tag + role, hasher.hash(PASSWORD), role.toUpperCase()).id();
    }

    private String tokenOf(User user) throws Exception {
        var body = mvc.perform(post("/api/auth/login").contentType(APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("username", user.username(), "password", PASSWORD))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return json.readTree(body).get("token").asText();
    }

    private String saveText(User sender, String text, Instant at) {
        var message = new MessageEntity("m_" + UlidCreator.nextUlid(), dmId, sender.id(), null,
                MessageContentType.TEXT, text, at);
        messageRepo.jdbcSave(message);
        return message.getId();
    }

    private String saveFile(User sender, String fileName, Instant at) {
        var message = new MessageEntity("m_" + UlidCreator.nextUlid(), dmId, sender.id(), null,
                MessageContentType.FILE, null, at);
        message.setAttachmentId("att_" + UlidCreator.nextUlid());
        message.setAttachmentObjectKey("file/2026/12/" + fileName);
        message.setAttachmentName(fileName);
        messageRepo.jdbcSave(message);
        return message.getId();
    }

    private void deactivate(User user) {
        userRepository.updateDeactivatedAt(user.id(), Instant.now());
    }

    /** Giải nén ZIP thành map đường dẫn → nội dung. */
    private Map<String, byte[]> unzip(byte[] zipBytes) throws Exception {
        Map<String, byte[]> entries = new HashMap<>();
        try (var zip = new ZipInputStream(new ByteArrayInputStream(zipBytes), StandardCharsets.UTF_8)) {
            for (var entry = zip.getNextEntry(); entry != null; entry = zip.getNextEntry()) {
                entries.put(entry.getName(), zip.readAllBytes());
            }
        }
        return entries;
    }

    @Nested
    @DisplayName("Xuất dữ liệu")
    class Export {

        @Test
        @DisplayName("Admin xin link rồi tải → ZIP có hồ sơ, lịch sử cả hai bên và tệp người đó đã gửi")
        void export_admin_downloadsZipWithHistoryAndOwnFiles() throws Exception {
            // given
            Instant t0 = Instant.now().minus(1, ChronoUnit.HOURS);
            saveText(alice, "Chào Bob", t0);
            saveText(bob, "Chào Alice", t0.plusSeconds(60));
            saveFile(alice, "bao-cao.pdf", t0.plusSeconds(120));
            saveFile(bob, "cua-bob.pdf", t0.plusSeconds(180));

            // when — bước 1: xin link
            var link = json.readTree(mvc.perform(post("/api/users/" + alice.id() + "/data-export")
                            .header("Authorization", "Bearer " + tokenOf(admin)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.downloadPath").isNotEmpty())
                    .andReturn().getResponse().getContentAsString());
            // bước 2: tải KHÔNG kèm token đăng nhập (giống bộ tải tệp của app)
            MvcResult started = mvc.perform(get(link.get("downloadPath").asText()))
                    .andExpect(request().asyncStarted()).andReturn();
            byte[] zipBytes = mvc.perform(asyncDispatch(started))
                    .andExpect(status().isOk()).andReturn().getResponse().getContentAsByteArray();

            // then
            Map<String, byte[]> zip = unzip(zipBytes);
            assertThat(new String(zip.get("profile.json"), StandardCharsets.UTF_8)).contains(alice.username());
            String history = zip.entrySet().stream()
                    .filter(e -> e.getKey().startsWith("conversations/"))
                    .map(e -> new String(e.getValue(), StandardCharsets.UTF_8))
                    .findFirst().orElseThrow();
            assertThat(history).contains("Chào Bob", "Chào Alice", "[Tệp: bao-cao.pdf]", "[Tệp: cua-bob.pdf]");
            List<String> files = zip.keySet().stream().filter(k -> k.startsWith("files/")).toList();
            assertThat(files).as("chỉ tệp CHÍNH người này gửi").singleElement()
                    .satisfies(path -> assertThat(path).endsWith("bao-cao.pdf"));
            assertThat(jdbc.queryForObject(
                    "SELECT count(*) FROM audit_events WHERE action = 'USER_DATA_EXPORTED' AND target_user_id = ?",
                    Long.class, alice.id())).isEqualTo(1);
        }

        @Test
        @DisplayName("Người thường xin xuất dữ liệu người khác → 403")
        void export_nonAdmin_forbidden() throws Exception {
            mvc.perform(post("/api/users/" + alice.id() + "/data-export")
                            .header("Authorization", "Bearer " + tokenOf(bob)))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Link tải giả / hết hạn → 401")
        void download_invalidLink_rejected() throws Exception {
            mvc.perform(get(UserDataController.EXPORT_DOWNLOAD_PREFIX + "khong.hop.le"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("Xoá dữ liệu cá nhân")
    class Erase {

        @Test
        @DisplayName("Tài khoản còn hoạt động → 400 USER_MUST_BE_DEACTIVATED, không đổi gì")
        void erase_activeUser_rejected() throws Exception {
            mvc.perform(post("/api/users/" + alice.id() + "/erase")
                            .header("Authorization", "Bearer " + tokenOf(admin))
                            .contentType(APPLICATION_JSON).content("{\"deleteSentMessages\":false}"))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value(UserDataEraseService.MUST_BE_DEACTIVATED));
            assertThat(userRepository.findById(alice.id()).orElseThrow().displayName()).isEqualTo("ALICE");
        }

        @Test
        @DisplayName("Đã khoá, giữ tin → hồ sơ ẩn danh, tên đăng nhập đổi, tin nhắn còn nguyên")
        void erase_keepMessages_anonymizesProfileOnly() throws Exception {
            String messageId = saveText(alice, "Tin công việc", Instant.now().minus(1, ChronoUnit.HOURS));
            userRepository.updateProfile(alice.id(), "Alice Nguyễn", "Kế toán", "Trưởng phòng", "alice@congty.vn");
            deactivate(alice);

            mvc.perform(post("/api/users/" + alice.id() + "/erase")
                            .header("Authorization", "Bearer " + tokenOf(admin))
                            .contentType(APPLICATION_JSON).content("{\"deleteSentMessages\":false}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.deletedMessages").value(0));

            User erased = userRepository.findById(alice.id()).orElseThrow();
            assertThat(erased.displayName()).isEqualTo(UserDataEraseService.ERASED_DISPLAY_NAME);
            assertThat(erased.username()).startsWith("deleted_").doesNotContain("alice");
            assertThat(erased.department()).isNull();
            assertThat(erased.workEmail()).isNull();
            assertThat(jdbc.queryForObject("SELECT count(*) FROM messages WHERE id = ?", Long.class, messageId))
                    .isEqualTo(1);
        }

        @Test
        @DisplayName("Đã khoá, xoá cả tin → mọi tin người đó gửi bị xoá, tin người khác còn")
        void erase_withMessages_deletesOnlyTheirMessages() throws Exception {
            Instant t0 = Instant.now().minus(1, ChronoUnit.HOURS);
            saveText(alice, "Tin của Alice 1", t0);
            saveFile(alice, "tep-alice.pdf", t0.plusSeconds(1));
            String bobMessage = saveText(bob, "Tin của Bob", t0.plusSeconds(2));
            deactivate(alice);

            mvc.perform(post("/api/users/" + alice.id() + "/erase")
                            .header("Authorization", "Bearer " + tokenOf(admin))
                            .contentType(APPLICATION_JSON).content("{\"deleteSentMessages\":true}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.deletedMessages").value(2));

            assertThat(jdbc.queryForObject("SELECT count(*) FROM messages WHERE sender_id = ?", Long.class, alice.id()))
                    .isZero();
            assertThat(jdbc.queryForObject("SELECT count(*) FROM messages WHERE id = ?", Long.class, bobMessage))
                    .isEqualTo(1);
            assertThat(jdbc.queryForObject(
                    "SELECT detail FROM audit_events WHERE action = 'USER_DATA_ERASED' AND target_user_id = ?",
                    String.class, alice.id())).isEqualTo("Xoá hồ sơ và tin đã gửi");
        }

        @Test
        @DisplayName("Người thường gọi xoá dữ liệu → 403")
        void erase_nonAdmin_forbidden() throws Exception {
            deactivate(alice);
            mvc.perform(post("/api/users/" + alice.id() + "/erase")
                            .header("Authorization", "Bearer " + tokenOf(bob))
                            .contentType(APPLICATION_JSON).content("{\"deleteSentMessages\":true}"))
                    .andExpect(status().isForbidden());
        }
    }
}
