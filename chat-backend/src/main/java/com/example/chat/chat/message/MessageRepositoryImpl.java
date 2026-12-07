package com.example.chat.chat.message;

import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceContext;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.stream.Collectors;

@Repository
public class MessageRepositoryImpl implements MessageRepositoryCustom {

    private static final Logger log = LoggerFactory.getLogger(MessageRepositoryImpl.class);

    /**
     * Độ lệch tối đa giả định giữa thời điểm trong ULID của id và {@code created_at} —
     * đủ hẹp để truy vấn theo id chỉ chạm một phân vùng tháng. Mọi lối tạo tin lấy id
     * và created_at cùng lúc nên thực tế chỉ lệch vài ms; trượt khoảng này thì tra lại
     * trên mọi phân vùng và cảnh báo.
     */
    private static final Duration ULID_CREATED_AT_TOLERANCE = Duration.ofMinutes(30);

    private static final String NO_LOCK = "";

    private final NamedParameterJdbcTemplate jdbc;
    private final ObjectMapper objectMapper;

    @PersistenceContext
    private EntityManager em;

    public MessageRepositoryImpl(NamedParameterJdbcTemplate jdbc, ObjectMapper objectMapper) {
        this.jdbc = jdbc;
        this.objectMapper = objectMapper;
    }

    private final RowMapper<MessageEntity> rowMapper = new RowMapper<>() {
        @Override
        public MessageEntity mapRow(ResultSet rs, int rowNum) throws SQLException {
            String id = rs.getString("id");
            String conversationId = rs.getString("conversation_id");
            String senderId = rs.getString("sender_id");
            String clientMessageId = rs.getString("client_message_id");
            String contentType = rs.getString("content_type");
            String text = rs.getString("text");

            Timestamp createdAtTs = rs.getTimestamp("created_at");
            Instant createdAt = createdAtTs != null ? createdAtTs.toInstant() : null;

            MessageEntity message = new MessageEntity(id, conversationId, senderId, clientMessageId, contentType, text, createdAt);

            Timestamp editedAtTs = rs.getTimestamp("edited_at");
            if (editedAtTs != null) {
                message.setEditedAt(editedAtTs.toInstant());
            }
            Timestamp deletedAtTs = rs.getTimestamp("deleted_at");
            if (deletedAtTs != null) {
                message.setDeletedAt(deletedAtTs.toInstant());
            }
            Timestamp recalledAtTs = rs.getTimestamp("recalled_at");
            if (recalledAtTs != null) {
                message.setRecalledAt(recalledAtTs.toInstant());
            }

            message.setReplyToMessageId(rs.getString("reply_to_message_id"));
            message.setReplyToSnippet(rs.getString("reply_to_snippet"));
            message.setReplyToSenderName(rs.getString("reply_to_sender_name"));
            message.setReplyToSenderId(rs.getString("reply_to_sender_id"));
            message.setReplyToIsRecalled(rs.getBoolean("reply_to_is_recalled"));

            message.setForwardedFromMessageId(rs.getString("forwarded_from_message_id"));
            message.setForwardBatchId(rs.getString("forward_batch_id"));

            message.setHasUrl(rs.getBoolean("has_url"));
            message.setFirstUrl(rs.getString("first_url"));

            String metadataJson = rs.getString("metadata");
            if (metadataJson != null && !metadataJson.isBlank()) {
                try {
                    MessageMetadata metadata = objectMapper.readValue(metadataJson, MessageMetadata.class);
                    message.setMetadata(metadata);
                } catch (Exception e) {
                    // Một dòng hỏng không được làm sập cả trang lịch sử — trả tin không kèm
                    // metadata, nhưng phải để lại dấu vết: im lặng thì tin tệp/ảnh cứ thế
                    // hiện trống mà không ai biết vì sao (rà soát DB 2026-09-26).
                    log.warn("Không đọc được metadata của tin id={}: {}", id, e.getMessage());
                }
            }

            return message;
        }
    };

    private void flushJpaState() {
        if (em != null && TransactionSynchronizationManager.isActualTransactionActive()) {
            em.flush();
        }
    }

    @Override
    public MessageEntity jdbcSave(MessageEntity message) {
        flushJpaState();

        if (message.getCreatedAt() == null) {
            message.setCreatedAt(Instant.now());
        }

        String metadataJson = null;
        if (message.getMetadata() != null) {
            try {
                metadataJson = objectMapper.writeValueAsString(message.getMetadata());
            } catch (Exception e) {
                // Không lưu tin thiếu metadata: mất attachment_id là tin tệp trỏ vào hư
                // không và job dọn tệp không còn biết object nào thuộc tin này.
                throw new IllegalStateException("Không serialize được metadata cho tin " + message.getId(), e);
            }
        }

        String sql = """
            INSERT INTO messages (
                id, conversation_id, sender_id, client_message_id, content_type, text,
                created_at, edited_at, deleted_at, recalled_at, reply_to_message_id,
                reply_to_snippet, reply_to_sender_name, reply_to_sender_id, reply_to_is_recalled,
                forwarded_from_message_id, forward_batch_id, has_url, first_url, metadata
            ) VALUES (
                :id, :conversationId, :senderId, :clientMessageId, :contentType, :text,
                :createdAt, :editedAt, :deletedAt, :recalledAt, :replyToMessageId,
                :replyToSnippet, :replyToSenderName, :replyToSenderId, :replyToIsRecalled,
                :forwardedFromMessageId, :forwardBatchId, :hasUrl, :firstUrl, :metadata::jsonb
            )
            ON CONFLICT (id, created_at) DO UPDATE SET
                edited_at = EXCLUDED.edited_at,
                deleted_at = EXCLUDED.deleted_at,
                recalled_at = EXCLUDED.recalled_at,
                text = EXCLUDED.text,
                reply_to_message_id = EXCLUDED.reply_to_message_id,
                reply_to_snippet = EXCLUDED.reply_to_snippet,
                reply_to_sender_name = EXCLUDED.reply_to_sender_name,
                reply_to_sender_id = EXCLUDED.reply_to_sender_id,
                reply_to_is_recalled = EXCLUDED.reply_to_is_recalled,
                has_url = EXCLUDED.has_url,
                first_url = EXCLUDED.first_url,
                metadata = EXCLUDED.metadata
            """;

        MapSqlParameterSource params = new MapSqlParameterSource()
            .addValue("id", message.getId())
            .addValue("conversationId", message.getConversationId())
            .addValue("senderId", message.getSenderId())
            .addValue("clientMessageId", message.getClientMessageId())
            .addValue("contentType", message.getContentType())
            .addValue("text", message.getText())
            .addValue("createdAt", Timestamp.from(message.getCreatedAt()))
            .addValue("editedAt", message.getEditedAt() != null ? Timestamp.from(message.getEditedAt()) : null)
            .addValue("deletedAt", message.getDeletedAt() != null ? Timestamp.from(message.getDeletedAt()) : null)
            .addValue("recalledAt", message.getRecalledAt() != null ? Timestamp.from(message.getRecalledAt()) : null)
            .addValue("replyToMessageId", message.getReplyToMessageId())
            .addValue("replyToSnippet", message.getReplyToSnippet())
            .addValue("replyToSenderName", message.getReplyToSenderName())
            .addValue("replyToSenderId", message.getReplyToSenderId())
            .addValue("replyToIsRecalled", message.isReplyToIsRecalled())
            .addValue("forwardedFromMessageId", message.getForwardedFromMessageId())
            .addValue("forwardBatchId", message.getForwardBatchId())
            .addValue("hasUrl", message.isHasUrl())
            .addValue("firstUrl", message.getFirstUrl())
            .addValue("metadata", metadataJson);

        jdbc.update(sql, params);
        return message;
    }

    @Override
    public boolean jdbcMergeMetadataIfLive(String id, Instant createdAt, MessageMetadata patch) {
        flushJpaState();

        String patchJson;
        try {
            patchJson = objectMapper.writeValueAsString(patch);
        } catch (Exception e) {
            // Khác jdbcSave: ở đây nuốt lỗi nghĩa là âm thầm bỏ mất bản vá.
            throw new IllegalStateException("Không serialize được metadata patch cho tin " + id, e);
        }

        // Điều kiện "còn sống" nằm TRONG câu UPDATE chứ không ở bước đọc trước đó —
        // một lần kiểm tra ở tầng ứng dụng luôn có thể đã cũ lúc ghi.
        String sql = """
            UPDATE messages
            SET metadata = coalesce(metadata, '{}'::jsonb) || cast(:patch as jsonb)
            WHERE id = :id AND created_at = :createdAt
              AND recalled_at IS NULL AND deleted_at IS NULL
            """;
        MapSqlParameterSource params = new MapSqlParameterSource()
            .addValue("id", id)
            .addValue("createdAt", Timestamp.from(createdAt))
            .addValue("patch", patchJson);
        return jdbc.update(sql, params) == 1;
    }

    @Override
    public boolean jdbcMarkRecalled(String id, Instant createdAt, Instant recalledAt, MessageMetadata keptMetadata) {
        flushJpaState();

        String metadataJson = null;
        if (keptMetadata != null) {
            try {
                metadataJson = objectMapper.writeValueAsString(keptMetadata);
            } catch (Exception e) {
                // Mất tham chiếu object thì job dọn không còn xoá được tệp của tin này.
                throw new IllegalStateException("Không serialize được metadata giữ lại cho tin " + id, e);
            }
        }

        String sql = """
            UPDATE messages
            SET recalled_at = :recalledAt,
                text = NULL,
                metadata = cast(:metadata as jsonb),
                has_url = false,
                first_url = NULL
            WHERE id = :id AND created_at = :createdAt
              AND recalled_at IS NULL
            """;
        MapSqlParameterSource params = new MapSqlParameterSource()
            .addValue("id", id)
            .addValue("createdAt", Timestamp.from(createdAt))
            .addValue("recalledAt", Timestamp.from(recalledAt))
            .addValue("metadata", metadataJson);
        return jdbc.update(sql, params) == 1;
    }

    @Override
    public List<MessageEntity> jdbcFindHistoryHead(String conversationId, String viewerId, Instant visibleFrom, int limit) {
        flushJpaState();

        String sql = """
            SELECT m.* FROM messages m
            WHERE m.conversation_id = :conversationId
              AND m.deleted_at IS NULL
              AND m.created_at > GREATEST(
                  COALESCE(
                      (SELECT cm.history_cleared_at FROM conversation_members cm
                       WHERE cm.conversation_id = :conversationId AND cm.user_id = :viewerId),
                      '1970-01-01 00:00:00+00'::timestamptz),
                  COALESCE(cast(:visibleFrom as timestamptz), '1970-01-01 00:00:00+00'::timestamptz))
              AND NOT EXISTS (
                  SELECT 1 FROM user_message_hidden h
                  WHERE h.user_id = :viewerId AND h.message_id = m.id
              )
            ORDER BY m.created_at DESC, m.id DESC
            LIMIT :limit
            """;

        MapSqlParameterSource params = new MapSqlParameterSource()
            .addValue("conversationId", conversationId)
            .addValue("viewerId", viewerId)
            .addValue("visibleFrom", visibleFrom == null ? null : java.sql.Timestamp.from(visibleFrom))
            .addValue("limit", limit);

        return jdbc.query(sql, params, rowMapper);
    }

    @Override
    public List<MessageEntity> jdbcFindHistoryBefore(String conversationId, String viewerId, Instant before, String beforeId, Instant visibleFrom, int limit) {
        flushJpaState();

        String sql = """
            SELECT m.* FROM messages m
            WHERE m.conversation_id = :conversationId
              AND m.deleted_at IS NULL
              AND (m.created_at < :before OR (m.created_at = :before AND (cast(:beforeId as varchar) IS NULL OR m.id < :beforeId)))
              AND m.created_at > GREATEST(
                  COALESCE(
                      (SELECT cm.history_cleared_at FROM conversation_members cm
                       WHERE cm.conversation_id = :conversationId AND cm.user_id = :viewerId),
                      '1970-01-01 00:00:00+00'::timestamptz),
                  COALESCE(cast(:visibleFrom as timestamptz), '1970-01-01 00:00:00+00'::timestamptz))
              AND NOT EXISTS (
                  SELECT 1 FROM user_message_hidden h
                  WHERE h.user_id = :viewerId AND h.message_id = m.id
              )
            ORDER BY m.created_at DESC, m.id DESC
            LIMIT :limit
            """;

        MapSqlParameterSource params = new MapSqlParameterSource()
            .addValue("conversationId", conversationId)
            .addValue("viewerId", viewerId)
            .addValue("visibleFrom", visibleFrom == null ? null : java.sql.Timestamp.from(visibleFrom))
            .addValue("before", Timestamp.from(before))
            .addValue("beforeId", beforeId, java.sql.Types.VARCHAR)
            .addValue("limit", limit);

        return jdbc.query(sql, params, rowMapper);
    }

    /**
     * Lấy các tin từ mốc (from, fromId) trở về hiện tại — dùng cho "nhảy tới tin"
     * (bookmark / kết quả tìm kiếm): một truy vấn thay cho hàng chục lượt phân
     * trang lùi. Vẫn trả thứ tự mới → cũ như hai query kia để caller dùng chung
     * logic dựng trang; nếu số tin vượt {@code limit} thì phần bị cắt là phần CŨ
     * nhất, tức tin mốc có thể không nằm trong kết quả.
     */
    @Override
    public List<MessageEntity> jdbcFindHistoryFrom(String conversationId, String viewerId, Instant from, String fromId, Instant visibleFrom, int limit) {
        flushJpaState();

        String sql = """
            SELECT m.* FROM messages m
            WHERE m.conversation_id = :conversationId
              AND m.deleted_at IS NULL
              AND (m.created_at > :from OR (m.created_at = :from AND (cast(:fromId as varchar) IS NULL OR m.id >= :fromId)))
              AND m.created_at > GREATEST(
                  COALESCE(
                      (SELECT cm.history_cleared_at FROM conversation_members cm
                       WHERE cm.conversation_id = :conversationId AND cm.user_id = :viewerId),
                      '1970-01-01 00:00:00+00'::timestamptz),
                  COALESCE(cast(:visibleFrom as timestamptz), '1970-01-01 00:00:00+00'::timestamptz))
              AND NOT EXISTS (
                  SELECT 1 FROM user_message_hidden h
                  WHERE h.user_id = :viewerId AND h.message_id = m.id
              )
            ORDER BY m.created_at DESC, m.id DESC
            LIMIT :limit
            """;

        MapSqlParameterSource params = new MapSqlParameterSource()
            .addValue("conversationId", conversationId)
            .addValue("viewerId", viewerId)
            .addValue("visibleFrom", visibleFrom == null ? null : java.sql.Timestamp.from(visibleFrom))
            .addValue("from", Timestamp.from(from))
            .addValue("fromId", fromId, java.sql.Types.VARCHAR)
            .addValue("limit", limit);

        return jdbc.query(sql, params, rowMapper);
    }

    @Override
    public Optional<MessageEntity> jdbcFindBySenderIdAndClientMessageId(String senderId, String clientMessageId) {
        flushJpaState();

        String sql = """
            SELECT m.* FROM messages m
            WHERE m.sender_id = :senderId
              AND m.client_message_id = :clientMessageId
              AND m.created_at >= :recentLimit
            LIMIT 1
            """;

        MapSqlParameterSource params = new MapSqlParameterSource()
            .addValue("senderId", senderId)
            .addValue("clientMessageId", clientMessageId)
            .addValue("recentLimit", Timestamp.from(Instant.now().minus(java.time.Duration.ofDays(7))));

        List<MessageEntity> results = jdbc.query(sql, params, rowMapper);
        return results.isEmpty() ? Optional.empty() : Optional.of(results.get(0));
    }

    @Override
    public void lockClientMessageId(String senderId, String clientMessageId) {
        flushJpaState();
        // Va chạm hash chỉ khiến hai tin khác nhau chờ nhau một nhịp, không làm sai
        // kết quả — bước tìm tin cũ phía sau vẫn so đúng cả hai cột.
        String sql = "SELECT pg_advisory_xact_lock(hashtextextended(:lockKey, 0))";
        MapSqlParameterSource params = new MapSqlParameterSource()
            .addValue("lockKey", senderId + ":" + clientMessageId);
        jdbc.query(sql, params, resultSet -> null);
    }

    private static Instant getInstantFromMessageId(String id) {
        if (id == null || id.length() < 10) {
            return null;
        }
        String ulid = id;
        if (id.startsWith("m_")) {
            ulid = id.substring(2);
        }
        if (ulid.length() < 10) {
            return null;
        }
        String timePart = ulid.substring(0, 10);
        long timestamp = 0;
        String alphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
        for (int i = 0; i < 10; i++) {
            char c = Character.toUpperCase(timePart.charAt(i));
            int val = alphabet.indexOf(c);
            if (val < 0) {
                return null;
            }
            timestamp = (timestamp << 5) | val;
        }
        
        // Validate if timestamp is reasonable (e.g. starting from year 2020 and not too far in the future)
        // 2020-01-01: 1577836800000 ms
        long maxFutureTimestamp = Instant.now().plus(java.time.Duration.ofDays(365)).toEpochMilli();
        if (timestamp < 1577836800000L || timestamp > maxFutureTimestamp) {
            return null;
        }
        
        return Instant.ofEpochMilli(timestamp);
    }

    @Override
    public Optional<MessageEntity> jdbcFindById(String id) {
        return findOne(id, NO_LOCK);
    }

    @Override
    public Optional<MessageEntity> jdbcFindByIdForShare(String id) {
        return findOne(id, "FOR SHARE");
    }

    /**
     * Tra theo khoảng {@code created_at} suy từ ULID trước (chỉ chạm một phân vùng),
     * trượt thì tra lại trên mọi phân vùng. Lần tra lại chỉ tốn khi không thấy tin, và
     * giữ cho lối đọc không trả "không tìm thấy" sai khi bất biến id ≈ created_at bị phá.
     */
    private Optional<MessageEntity> findOne(String id, String lockClause) {
        flushJpaState();

        MapSqlParameterSource params = new MapSqlParameterSource().addValue("id", id);
        Instant idTime = getInstantFromMessageId(id);
        if (idTime != null) {
            params.addValue("createdAtStart", Timestamp.from(idTime.minus(ULID_CREATED_AT_TOLERANCE)))
                  .addValue("createdAtEnd", Timestamp.from(idTime.plus(ULID_CREATED_AT_TOLERANCE)));
            var inRange = queryFirst("""
                SELECT m.* FROM messages m
                WHERE m.id = :id
                  AND m.created_at >= :createdAtStart
                  AND m.created_at <= :createdAtEnd
                LIMIT 1
                """ + lockClause, params);
            if (inRange.isPresent()) {
                return inRange;
            }
        }

        var anywhere = queryFirst("SELECT m.* FROM messages m WHERE m.id = :id LIMIT 1 " + lockClause, params);
        if (idTime != null) {
            anywhere.ifPresent(MessageRepositoryImpl::warnCreatedAtDriftsFromUlid);
        }
        return anywhere;
    }

    private Optional<MessageEntity> queryFirst(String sql, MapSqlParameterSource params) {
        List<MessageEntity> results = jdbc.query(sql, params, rowMapper);
        return results.isEmpty() ? Optional.empty() : Optional.of(results.get(0));
    }

    private static void warnCreatedAtDriftsFromUlid(MessageEntity message) {
        log.warn("Tin id={} có created_at={} lệch quá {} so với thời điểm trong ULID: có lối tạo tin không lấy "
                        + "id và created_at cùng lúc. Vẫn đọc được nhưng phải quét mọi phân vùng — sửa lối tạo tin đó.",
                message.getId(), message.getCreatedAt(), ULID_CREATED_AT_TOLERANCE);
    }

    @Override
    public List<MessageEntity> jdbcFindAllById(List<String> ids) {
        flushJpaState();

        if (ids == null || ids.isEmpty()) {
            return Collections.emptyList();
        }

        StringBuilder sql = new StringBuilder("SELECT m.* FROM messages m WHERE ");
        MapSqlParameterSource params = new MapSqlParameterSource();
        for (int i = 0; i < ids.size(); i++) {
            if (i > 0) {
                sql.append(" OR ");
            }
            String id = ids.get(i);
            Instant idTime = getInstantFromMessageId(id);
            sql.append("(m.id = :id").append(i);
            params.addValue("id" + i, id);
            if (idTime != null) {
                sql.append(" AND m.created_at >= :createdAtStart").append(i)
                   .append(" AND m.created_at <= :createdAtEnd").append(i);
                params.addValue("createdAtStart" + i, Timestamp.from(idTime.minus(ULID_CREATED_AT_TOLERANCE)));
                params.addValue("createdAtEnd" + i, Timestamp.from(idTime.plus(ULID_CREATED_AT_TOLERANCE)));
            }
            sql.append(")");
        }

        List<MessageEntity> found = jdbc.query(sql.toString(), params, rowMapper);
        return withMessagesMissedByUlidRange(ids, found);
    }

    /** Cùng lý do với {@link #findOne}: id trượt khoảng suy từ ULID được tra lại trên mọi phân vùng. */
    private List<MessageEntity> withMessagesMissedByUlidRange(List<String> ids, List<MessageEntity> found) {
        Set<String> foundIds = found.stream().map(MessageEntity::getId).collect(Collectors.toSet());
        List<String> missedInRange = ids.stream()
                .distinct()
                .filter(id -> !foundIds.contains(id) && getInstantFromMessageId(id) != null)
                .toList();
        if (missedInRange.isEmpty()) {
            return found;
        }

        List<MessageEntity> recovered = jdbc.query("SELECT m.* FROM messages m WHERE m.id IN (:ids)",
                new MapSqlParameterSource("ids", missedInRange), rowMapper);
        recovered.forEach(MessageRepositoryImpl::warnCreatedAtDriftsFromUlid);
        List<MessageEntity> all = new ArrayList<>(found);
        all.addAll(recovered);
        return all;
    }

    @Override
    public void jdbcDelete(String id, Instant createdAt) {
        flushJpaState();
        String sql;
        MapSqlParameterSource params = new MapSqlParameterSource().addValue("id", id);
        if (createdAt != null) {
            sql = "DELETE FROM messages WHERE id = :id AND created_at = :createdAt";
            params.addValue("createdAt", Timestamp.from(createdAt));
        } else {
            sql = "DELETE FROM messages WHERE id = :id";
        }
        jdbc.update(sql, params);
    }

    @Override
    public Optional<MessageEntity> findById(String id) {
        return jdbcFindById(id);
    }

    @Override
    public List<MessageEntity> findAllById(Iterable<String> ids) {
        if (ids == null) {
            return Collections.emptyList();
        }
        List<String> list = new java.util.ArrayList<>();
        ids.forEach(list::add);
        return jdbcFindAllById(list);
    }
}
