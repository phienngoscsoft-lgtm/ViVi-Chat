package com.example.chat.search;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.common.ApiException;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserSearchRepository;
import com.example.chat.user.UserSummary;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;

import java.util.List;

/**
 * Orchestration cho global search Zalo-style. Trộn 2 nguồn (users + messages) thành
 * một response duy nhất theo {@link SearchScope}.
 *
 * <p>Mục tiêu thiết kế:
 * <ul>
 *   <li>Một query → một response → tab "Tất cả" không phải gọi 2 API.</li>
 *   <li>Mỗi tab chỉ trả nhóm cần thiết → tab "Liên hệ" không tốn band trả messages.</li>
 *   <li>Escape ký tự LIKE ngay tại boundary để không lộ wildcard vào SQL.</li>
 * </ul>
 */
@Service
public class SearchService {

    static final int MAX_QUERY_LENGTH = 64;

    /** Mỗi nhóm trả tối đa N hit ở tab "Tất cả" (giống cảm giác Zalo: ít, gọn, có nút "Xem tất cả"). */
    static final int PREVIEW_LIMIT = 5;

    /** Tab chuyên biệt ("Liên hệ" / "Tin nhắn") trả tối đa N hit để tránh blast payload. */
    static final int FULL_LIMIT = 50;

    /** Cắt snippet để giảm payload — vẫn đủ dài cho UI highlight 1-2 dòng. */
    static final int SNIPPET_LIMIT = 200;

    private final UserSearchRepository userSearchRepository;
    private final GroupSearchRepository groupSearchRepository;
    private final MessageSearchRepository messageSearchRepository;
    private final AvatarProperties avatarProperties;
    private final com.example.chat.chat.message.MentionUtils mentionUtils;
    private final com.example.chat.user.ViewerFacingNames viewerFacingNames;

    public SearchService(UserSearchRepository userSearchRepository,
                         GroupSearchRepository groupSearchRepository,
                         MessageSearchRepository messageSearchRepository,
                         AvatarProperties avatarProperties,
                         com.example.chat.chat.message.MentionUtils mentionUtils,
                         com.example.chat.user.ViewerFacingNames viewerFacingNames) {
        this.userSearchRepository = userSearchRepository;
        this.groupSearchRepository = groupSearchRepository;
        this.messageSearchRepository = messageSearchRepository;
        this.avatarProperties = avatarProperties;
        this.mentionUtils = mentionUtils;
        this.viewerFacingNames = viewerFacingNames;
    }

    public SearchDtos.SearchResponse search(
            String rawQuery,
            SearchScope scope,
            String senderId,
            Long fromMs,
            Long toMs,
            String viewerId) {
        String trimmed = rawQuery == null ? "" : rawQuery.trim();
        if (trimmed.isEmpty() || trimmed.length() > MAX_QUERY_LENGTH) {
            throw ApiException.badRequest(
                    "VALIDATION_FAILED",
                    "Tham số 'q' phải có 1-" + MAX_QUERY_LENGTH + " ký tự sau khi loại bỏ khoảng trắng.");
        }

        String safeSender = senderId == null ? "" : senderId.trim();
        long safeFrom = fromMs == null || fromMs < 0 ? 0L : fromMs;
        long safeTo = toMs == null || toMs < 0 ? 0L : toMs;
        if (safeFrom > 0 && safeTo > 0 && safeFrom >= safeTo) {
            throw ApiException.badRequest(
                    "VALIDATION_FAILED",
                    "Khoảng thời gian không hợp lệ: 'from' phải nhỏ hơn 'to'.");
        }

        // Không hạ chữ thường / bỏ dấu ở đây: các repository cho từ khoá đi qua
        // cùng hàm `search_normalize()` với cột được so khớp. Mẫu LIKE (đã escape)
        // chỉ dành cho liên hệ/nhóm; tin nhắn và tệp khớp chuỗi con nguyên văn
        // (strpos — xem MessageSearchRepository vì sao không dùng LIKE ở đó).
        String escaped = escapeLikePattern(trimmed);
        boolean wantContacts = scope == SearchScope.ALL || scope == SearchScope.CONTACTS;
        boolean wantMessages = scope == SearchScope.ALL || scope == SearchScope.MESSAGES;
        boolean wantFiles = scope == SearchScope.FILES;
        int limit = scope == SearchScope.ALL ? PREVIEW_LIMIT : FULL_LIMIT;

        List<UserSummary> contacts = List.of();
        if (wantContacts) {
            var matched = userSearchRepository.search(
                    viewerId, escaped + "%", "%" + escaped + "%",
                    PageRequest.of(0, limit));
            // Mục "Liên hệ" phải gọi người ta bằng đúng cái tên người tìm tự đặt,
            // giống danh sách hội thoại ngay bên cạnh.
            var nicknames = viewerFacingNames.forTargets(
                    viewerId,
                    matched.stream().map(com.example.chat.user.UserEntity::getId).toList());
            contacts = matched.stream()
                    .map(u -> new UserSummary(
                            u.getId(),
                            u.getUsername(),
                            viewerFacingNames.of(nicknames, u),
                            AvatarDto.ofNullable("user", u.getAvatarBaseKey(), u.getAvatarMime(), avatarProperties.publicBaseUrl())
                    ))
                    .toList();
        }

        List<SearchDtos.GroupHit> groups = wantContacts
                ? groupSearchRepository.search(
                        viewerId,
                        "%" + escaped + "%",
                        PageRequest.of(0, limit))
                        .stream()
                        .map(g -> new SearchDtos.GroupHit(
                                g.getId(),
                                g.getName() == null ? "" : g.getName(),
                                AvatarDto.ofNullable("room", g.getAvatarBaseKey(), g.getAvatarMime(), avatarProperties.publicBaseUrl()),
                                g.getMemberCount() == null ? 0 : g.getMemberCount()
                        ))
                        .toList()
                : List.of();

        List<SearchDtos.MessageHit> messages = List.of();
        if (wantMessages) {
            messages = messageSearchRepository
                    .search(
                            viewerId,
                            trimmed,
                            safeSender,
                            safeFrom,
                            safeTo,
                            SNIPPET_LIMIT,
                            limit)
                    .stream()
                    .map(row -> toHit(row, viewerId))
                    .toList();
        } else if (wantFiles) {
            messages = messageSearchRepository
                    .searchFiles(
                            viewerId,
                            trimmed,
                            safeSender,
                            safeFrom,
                            safeTo,
                            limit)
                    .stream()
                    .map(row -> toHit(row, viewerId))
                    .toList();
        }

        return new SearchDtos.SearchResponse(trimmed, contacts, groups, messages);
    }

    private SearchDtos.MessageHit toHit(MessageHitRow row, String viewerId) {
        var peer = new UserSummary(
                row.getPeerId() == null ? "" : row.getPeerId(),
                row.getPeerUsername() == null ? "" : row.getPeerUsername(),
                row.getPeerDisplayName() == null ? "" : row.getPeerDisplayName(),
                AvatarDto.ofNullable(
                        "user",
                        row.getPeerAvatarBaseKey(),
                        row.getPeerAvatarMime(),
                        avatarProperties.publicBaseUrl()));
        boolean senderIsMe = viewerId.equals(row.getSenderId());
        return new SearchDtos.MessageHit(
                row.getMessageId(),
                row.getConversationId(),
                peer,
                row.getSenderId(),
                row.getSenderDisplayName(),
                senderIsMe,
                row.getSnippet() == null ? "" : mentionUtils.resolveMentions(row.getSnippet()),
                row.getTs());
    }

    /**
     * Escape ký tự đặc biệt của SQL LIKE để chúng được khớp literal. Cùng pattern
     * như {@code UserSearchService.escapeLikePattern} — dùng {@code !} làm escape
     * char, escape {@code !} TRƯỚC để không phá hỏng sequence của 2 ký tự còn lại.
     */
    static String escapeLikePattern(String q) {
        return q
                .replace("!", "!!")
                .replace("%", "!%")
                .replace("_", "!_");
    }
}
