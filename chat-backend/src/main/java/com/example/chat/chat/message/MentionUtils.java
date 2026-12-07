package com.example.chat.chat.message;

import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Component;

import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import java.util.stream.StreamSupport;

@Component
public class MentionUtils {

    private static final Pattern MENTION_PATTERN = Pattern.compile("<@([a-zA-Z0-9_-]+)>");
    private final UserRepository userRepository;

    /**
     * Tham chiếu tới một người trong văn bản tin nhắn — dùng thay cho tên đã ghép
     * sẵn ở tin nhắn hệ thống, để tên luôn được dịch lại theo hồ sơ hiện tại.
     */
    public static String reference(String userId) {
        return "<@" + userId + ">";
    }

    public MentionUtils(UserRepository userRepository) {
        this.userRepository = userRepository;
    }

    /**
     * Dịch các chuỗi <@user_id> thành @Tên trong văn bản.
     */
    public String resolveMentions(String text) {
        return resolve(text, "@", Map.of());
    }

    /**
     * Như {@link #resolveMentions(String)} nhưng ưu tiên tên gợi nhớ mà NGƯỜI XEM
     * tự đặt. Chỉ dùng được ở đường đọc riêng cho từng người (danh sách hội thoại,
     * lịch sử) — payload realtime phát chung một bản cho cả kênh nên không cá
     * nhân hoá được.
     *
     * @param preferredNames userId → tên người xem muốn thấy; thiếu ai thì người
     *                       đó lấy tên hiển thị toàn cục
     */
    public String resolveMentions(String text, Map<String, String> preferredNames) {
        return resolve(text, "@", preferredNames);
    }

    /**
     * Như {@link #resolveMentions(String)} nhưng KHÔNG kèm dấu {@code @} — dùng
     * cho tin nhắn hệ thống, nơi tham chiếu là cách gọi tên người trong câu
     * ("Alice đã thêm Dave") chứ không phải một lượt nhắc.
     */
    public String resolveReferences(String text) {
        return resolve(text, "", Map.of());
    }

    /** Id những người được nhắc ({@code <@userId>}) trong văn bản; rỗng nếu không có ai. */
    public Set<String> mentionedUserIds(String text) {
        if (text == null || !text.contains("<@")) {
            return Set.of();
        }
        Matcher matcher = MENTION_PATTERN.matcher(text);
        Set<String> ids = new HashSet<>();
        while (matcher.find()) {
            ids.add(matcher.group(1));
        }
        return ids;
    }

    private String resolve(String text, String prefix, Map<String, String> preferredNames) {
        if (text == null || text.isBlank()) {
            return text;
        }

        Set<String> ids = mentionedUserIds(text);
        if (ids.isEmpty()) {
            return text;
        }

        Iterable<User> users = userRepository.findAllById(ids);
        Map<String, String> idToName = StreamSupport.stream(users.spliterator(), false)
                .collect(Collectors.toMap(User::id, User::displayName));

        return MENTION_PATTERN.matcher(text).replaceAll(mr -> {
            String id = mr.group(1);
            String name = preferredNames.getOrDefault(
                    id, idToName.getOrDefault(id, "Người dùng"));
            // Matcher.replaceAll yêu cầu escape ký tự $ và \ nếu có trong replacement string
            return Matcher.quoteReplacement(prefix + name);
        });
    }
}
