package com.example.chat.user;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.common.ApiException;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;

import java.util.List;

@Service
public class UserSearchService {

    /** Giới hạn độ dài query, theo FR-005. */
    static final int MAX_QUERY_LENGTH = 64;

    /** Giới hạn kết quả mỗi lần, theo FR-004. */
    static final int RESULT_LIMIT = 20;

    private final UserSearchRepository repo;
    private final AvatarProperties avatarProperties;
    private final ViewerFacingNames viewerFacingNames;

    public UserSearchService(UserSearchRepository repo,
                             AvatarProperties avatarProperties,
                             ViewerFacingNames viewerFacingNames) {
        this.repo = repo;
        this.avatarProperties = avatarProperties;
        this.viewerFacingNames = viewerFacingNames;
    }

    public UserSearchResponse search(String rawQuery, String viewerId) {
        String trimmed = rawQuery == null ? "" : rawQuery.trim();
        if (trimmed.isEmpty() || trimmed.length() > MAX_QUERY_LENGTH) {
            throw ApiException.badRequest(
                    "VALIDATION_FAILED",
                    "Tham số 'q' phải có 1-" + MAX_QUERY_LENGTH + " ký tự sau khi loại bỏ khoảng trắng.");
        }

        // Không hạ chữ thường / bỏ dấu ở đây: repository cho pattern đi qua cùng
        // hàm `search_normalize()` với cột, nên chuẩn hoá trước ở Java vừa thừa
        // vừa rủi ro (Locale của toLowerCase, và Java bỏ dấu khác Postgres).
        String escaped = escapeLikePattern(trimmed);
        String usernamePattern = escaped + "%";
        String displayPattern = "%" + escaped + "%";

        List<UserEntity> entities = repo.search(
                viewerId, usernamePattern, displayPattern,
                PageRequest.of(0, RESULT_LIMIT));

        var nicknames = viewerFacingNames.forTargets(
                viewerId, entities.stream().map(UserEntity::getId).toList());

        List<UserSummary> items = entities.stream()
                .map(u -> new UserSummary(
                        u.getId(),
                        u.getUsername(),
                        viewerFacingNames.of(nicknames, u),
                        AvatarDto.ofNullable("user", u.getAvatarBaseKey(), u.getAvatarMime(), avatarProperties.publicBaseUrl())
                ))
                .toList();

        return new UserSearchResponse(trimmed, items);
    }

    /**
     * Escape các ký tự đặc biệt của SQL LIKE để chúng được khớp literal thay vì
     * bị diễn giải như wildcard ({@code %}, {@code _}). Dùng {@code !} làm escape
     * character (thay vì {@code \\}) để tránh ambiguity giữa JPQL escape, Java
     * string escape và Postgres standard_conforming_strings. Repository khớp pattern
     * với cùng {@code escape '!'}. Phải escape {@code !} TRƯỚC để không phá hỏng
     * escape sequence của 2 ký tự còn lại.
     */
    static String escapeLikePattern(String q) {
        return q
                .replace("!", "!!")
                .replace("%", "!%")
                .replace("_", "!_");
    }
}
