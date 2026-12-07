package com.example.chat.config;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.UlidCreator;
import com.example.chat.user.TaggedTestUsers;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

import java.sql.Timestamp;
import java.time.Instant;

import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * V77 — cột kiểu enum được DB tự chặn giá trị lạ, không chỉ trông vào tầng ứng dụng
 * (rà soát DB 2026-09-26). Ghi thẳng bằng SQL để đi vòng qua mọi bước kiểm của service.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("CHECK cho cột kiểu enum (EnumColumnChecksIT)")
class EnumColumnChecksIT {

    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private MessageRepository messageRepo;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;
    private String aliceId;
    private String dmId;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "eck");
        aliceId = users.create("alice");
        dmId = dmProvisioning.getOrCreate(aliceId, users.create("bob")).getId();
    }

    @AfterEach
    void tearDown() {
        jdbc.update("delete from device_tokens where user_id = ?", aliceId);
        users.deleteAll();
    }

    @Test
    @DisplayName("Vai trò thành viên ngoài admin/member → DB từ chối")
    void memberRole_unknownValue_isRejected() {
        assertThatThrownBy(() -> jdbc.update(
                "update conversation_members set role = 'owner' where conversation_id = ? and user_id = ?",
                dmId, aliceId))
                .isInstanceOf(DataIntegrityViolationException.class)
                .hasMessageContaining("conversation_members_role_check");
    }

    @Test
    @DisplayName("Loại tin nhắn ngoài MessageContentType → DB từ chối")
    void messageContentType_unknownValue_isRejected() {
        var message = new MessageEntity("m_" + UlidCreator.nextUlid(), dmId, aliceId, null,
                MessageContentType.TEXT, "xin chào", Instant.now());
        messageRepo.jdbcSave(message);

        assertThatThrownBy(() -> jdbc.update(
                "update messages set content_type = 'gif' where id = ?", message.getId()))
                .isInstanceOf(DataIntegrityViolationException.class)
                .hasMessageContaining("messages_content_type_check");
    }

    @Test
    @DisplayName("Nền tảng thiết bị ngoài android/ios → DB từ chối")
    void devicePlatform_unknownValue_isRejected() {
        assertThatThrownBy(() -> jdbc.update(
                "insert into device_tokens (token, user_id, platform, last_seen_at) values (?, ?, 'windows', ?)",
                "eck-token", aliceId, Timestamp.from(Instant.now())))
                .isInstanceOf(DataIntegrityViolationException.class)
                .hasMessageContaining("device_tokens_platform_check");
    }
}
