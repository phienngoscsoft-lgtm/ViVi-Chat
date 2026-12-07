package com.example.chat.userdata;

import com.example.chat.audit.AuditAction;
import com.example.chat.audit.AuditEntry;
import com.example.chat.audit.AuditRecorder;
import com.example.chat.chat.attachment.StorageClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.ApiException;
import com.example.chat.user.AdminAccessGuard;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.OutputStreamWriter;
import java.io.Writer;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

/**
 * Xuất dữ liệu của một người ra file ZIP (feature 045) — để bàn giao khi nhân viên
 * nghỉ việc, hoặc đáp ứng yêu cầu truy cập dữ liệu cá nhân.
 *
 * <pre>
 * README.txt
 * profile.json
 * conversations/001-Tên hội thoại.txt   lịch sử đọc được, mọi người trong hội thoại
 * files/&lt;mã tin&gt;-&lt;tên tệp&gt;         tệp CHÍNH người này đã gửi
 * </pre>
 *
 * Ghi theo luồng (lịch sử đọc từng lô, tệp chép thẳng từ storage) nên bản xuất vài GB
 * không chiếm RAM.
 */
@Service
public class UserDataExportService {

    private static final Logger log = LoggerFactory.getLogger(UserDataExportService.class);

    private static final int PAGE_SIZE = 500;
    private static final int MAX_NAME_LENGTH = 60;
    private static final Instant CURSOR_START_CREATED_AT = Instant.EPOCH;
    private static final String CURSOR_START_ID = "";
    private static final String RECALLED_MARK = "[tin đã thu hồi]";

    private final AdminAccessGuard adminAccessGuard;
    private final UserRepository users;
    private final ConversationMemberRepository members;
    private final ConversationRepository conversations;
    private final MessageRepository messages;
    private final StorageClient storage;
    private final UserDataExportLinks links;
    private final AuditRecorder auditRecorder;
    private final UserDataProperties props;
    private final ObjectMapper json;

    @SuppressWarnings("java:S107") // dịch vụ tổng hợp nhiều nguồn dữ liệu
    public UserDataExportService(AdminAccessGuard adminAccessGuard,
                                 UserRepository users,
                                 ConversationMemberRepository members,
                                 ConversationRepository conversations,
                                 MessageRepository messages,
                                 StorageClient storage,
                                 UserDataExportLinks links,
                                 AuditRecorder auditRecorder,
                                 UserDataProperties props,
                                 ObjectMapper json) {
        this.adminAccessGuard = adminAccessGuard;
        this.users = users;
        this.members = members;
        this.conversations = conversations;
        this.messages = messages;
        this.storage = storage;
        this.links = links;
        this.auditRecorder = auditRecorder;
        this.props = props;
        this.json = json.copy().enable(SerializationFeature.INDENT_OUTPUT);
    }

    /** Link tải sống ngắn — kiểm quyền và ghi nhật ký ngay lúc admin bấm "Xuất dữ liệu". */
    public record ExportLink(String token, String fileName, long expiresIn) {}

    public ExportLink requestExport(String callerUserId, String targetUserId) {
        adminAccessGuard.requireActiveAdmin(callerUserId);
        User target = users.findById(targetUserId).orElseThrow(() -> ApiException.notFound("User not found"));
        auditRecorder.record(AuditEntry.adminAction(AuditAction.USER_DATA_EXPORTED, callerUserId, target, null));
        String fileName = "vivichat-" + safeName(target.username()) + ".zip";
        return new ExportLink(links.issue(target.id()), fileName, links.ttlSeconds());
    }

    /** @return id người được xuất nếu link còn hạn */
    public Optional<String> targetOfLink(String token) {
        return links.targetUserIdOf(token);
    }

    @Transactional(readOnly = true)
    public void writeExport(String targetUserId, OutputStream out) throws IOException {
        User target = users.findById(targetUserId).orElseThrow(() -> ApiException.notFound("User not found"));
        try (var zip = new ZipOutputStream(out, StandardCharsets.UTF_8)) {
            writeText(zip, "README.txt", readme(target));
            zip.putNextEntry(new ZipEntry("profile.json"));
            zip.write(json.writeValueAsBytes(ProfileExport.of(target)));
            zip.closeEntry();
            int index = 1;
            for (String conversationId : members.findConversationIdsOfUser(targetUserId)) {
                Optional<ConversationEntity> conversation = conversations.findById(conversationId);
                if (conversation.isPresent()) {
                    writeConversation(zip, index++, conversation.get(), target);
                }
            }
        }
    }

    private void writeConversation(ZipOutputStream zip, int index, ConversationEntity conversation, User target)
            throws IOException {
        String title = conversationTitle(conversation, target.id());
        zip.putNextEntry(new ZipEntry("conversations/%03d-%s.txt".formatted(index, safeName(title))));
        Writer writer = new OutputStreamWriter(zip, StandardCharsets.UTF_8);
        writer.write("Hội thoại: " + title + "\n\n");
        List<SentFile> sentFiles = new ArrayList<>();
        Map<String, String> senderNames = new HashMap<>();
        var formatter = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm").withZone(props.timeZone());

        Instant afterCreatedAt = CURSOR_START_CREATED_AT;
        String afterId = CURSOR_START_ID;
        List<MessageEntity> page;
        do {
            page = messages.findConversationPageAfter(conversation.getId(), afterCreatedAt, afterId, Limit.of(PAGE_SIZE));
            resolveSenderNames(page, senderNames);
            for (MessageEntity message : page) {
                writer.write(formatLine(message, senderNames, formatter));
                if (message.getAttachmentObjectKey() != null && target.id().equals(message.getSenderId())
                        && !message.isRecalled()) {
                    sentFiles.add(new SentFile(message.getId(), message.getAttachmentName(),
                            message.getAttachmentObjectKey()));
                }
            }
            if (!page.isEmpty()) {
                afterCreatedAt = page.get(page.size() - 1).getCreatedAt();
                afterId = page.get(page.size() - 1).getId();
            }
        } while (page.size() == PAGE_SIZE);
        writer.flush();
        zip.closeEntry();
        for (SentFile file : sentFiles) {
            copyFile(zip, file);
        }
    }

    private static String formatLine(MessageEntity message, Map<String, String> senderNames,
                                     DateTimeFormatter formatter) {
        String sender = senderNames.getOrDefault(message.getSenderId(), message.getSenderId());
        String body;
        if (message.isRecalled()) {
            body = RECALLED_MARK;
        } else if (message.getAttachmentName() != null) {
            body = "[Tệp: " + message.getAttachmentName() + "]"
                    + (message.getText() == null || message.getText().isBlank() ? "" : " " + message.getText());
        } else {
            body = message.getText() == null ? "" : message.getText();
        }
        return "[" + formatter.format(message.getCreatedAt()) + "] " + sender + ": " + body + "\n";
    }

    private void resolveSenderNames(List<MessageEntity> page, Map<String, String> senderNames) {
        var unknown = page.stream().map(MessageEntity::getSenderId)
                .filter(id -> id != null && !senderNames.containsKey(id)).distinct().toList();
        if (!unknown.isEmpty()) {
            users.findAllById(unknown).forEach(u -> senderNames.put(u.id(), u.displayName()));
        }
    }

    /** Tệp hỏng/mất trên storage không được làm hỏng cả bản xuất — ghi chú lại thay vì ném lỗi. */
    private void copyFile(ZipOutputStream zip, SentFile file) throws IOException {
        String name = file.name() == null ? "tep" : file.name();
        try (InputStream content = storage.open(file.objectKey())) {
            zip.putNextEntry(new ZipEntry("files/" + file.messageId() + "-" + safeName(name)));
            content.transferTo(zip);
            zip.closeEntry();
        } catch (RuntimeException e) {
            log.warn("Bỏ qua tệp không đọc được khi xuất dữ liệu messageId={}: {}", file.messageId(), e.getMessage());
            writeText(zip, "files/" + file.messageId() + "-KHONG-DOC-DUOC.txt",
                    "Không đọc được tệp \"" + name + "\" từ kho lưu trữ khi xuất.\n");
        }
    }

    private String conversationTitle(ConversationEntity conversation, String targetUserId) {
        if (conversation.getName() != null && !conversation.getName().isBlank()) {
            return conversation.getName();
        }
        if (ConversationEntity.TYPE_DM.equals(conversation.getType())) {
            List<String> others = members.findByConversationId(conversation.getId()).stream()
                    .map(m -> m.getId().getUserId())
                    .filter(id -> !id.equals(targetUserId))
                    .toList();
            return users.findAllById(others).stream().map(User::displayName).findFirst()
                    .map(name -> "Trò chuyện với " + name)
                    .orElse("Trò chuyện riêng");
        }
        return conversation.getId();
    }

    private static String readme(User target) {
        return """
                Bản xuất dữ liệu ViVi Chat của tài khoản: %s (%s)

                - profile.json: thông tin hồ sơ.
                - conversations/: lịch sử từng hội thoại người này tham gia (tin của mọi thành viên),
                  không gồm tin đã xoá; tin đã thu hồi ghi là %s.
                - files/: các tệp chính người này đã gửi.
                """.formatted(target.displayName(), target.username(), RECALLED_MARK);
    }

    private static void writeText(ZipOutputStream zip, String path, String content) throws IOException {
        zip.putNextEntry(new ZipEntry(path));
        zip.write(content.getBytes(StandardCharsets.UTF_8));
        zip.closeEntry();
    }

    /** Tên an toàn cho đường dẫn trong ZIP: bỏ ký tự đường dẫn/điều khiển, giữ chữ có dấu. */
    static String safeName(String raw) {
        String cleaned = raw == null ? "" : raw.replaceAll("[\\\\/:*?\"<>|\\p{Cntrl}]", "_").strip();
        if (cleaned.isEmpty()) {
            cleaned = "khong-ten";
        }
        return cleaned.length() > MAX_NAME_LENGTH ? cleaned.substring(0, MAX_NAME_LENGTH) : cleaned;
    }

    private record SentFile(String messageId, String name, String objectKey) {}

    /** Hồ sơ trong bản xuất — tách khỏi UserDto để không lộ thứ client không cần. */
    record ProfileExport(String id, String username, String displayName, String department,
                         String jobTitle, String workEmail, String role, boolean active,
                         String authSource, Instant createdAt) {
        static ProfileExport of(User u) {
            return new ProfileExport(u.id(), u.username(), u.displayName(), u.department(), u.jobTitle(),
                    u.workEmail(), u.role().name(), u.isActive(), u.authSource().name(), u.createdAt());
        }
    }
}
