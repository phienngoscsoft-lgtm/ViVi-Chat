# Data Model — 037 Chế độ phê duyệt thành viên mới

## Migration `V69__room_join_approval.sql`

Số hiệu tiếp theo sau V68. Kiểm lại lúc implement, vì nhánh khác có thể đã chiếm V69.

```sql
-- 1) Cờ thứ 8 của cấu hình nhóm. DEFAULT true tự điền cho mọi hàng cũ (FR-002).
ALTER TABLE room_settings
    ADD COLUMN require_member_approval boolean NOT NULL DEFAULT true;

-- 2) Yêu cầu tham gia đang chờ duyệt. Chỉ chứa yêu cầu CHƯA xử lý: duyệt,
--    từ chối hay huỷ đều xoá hàng (research.md QĐ-1).
CREATE TABLE room_join_requests (
    conversation_id varchar(40) NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    user_id         varchar(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    -- NULL khi tài khoản người đề xuất bị xoá hẳn: yêu cầu vẫn còn giá trị.
    requested_by    varchar(40) REFERENCES users(id) ON DELETE SET NULL,
    requested_at    timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (conversation_id, user_id)
);

-- Danh sách duyệt đọc theo nhóm, cũ nhất trước (FR-010).
CREATE INDEX idx_room_join_requests_room_time
    ON room_join_requests (conversation_id, requested_at);
```

## Entity

### `RoomSettingsEntity` (mở rộng)

| Trường | Cột | Kiểu | Mặc định | Ghi chú |
|---|---|---|---|---|
| `requireMemberApproval` | `require_member_approval` | boolean | `true` | Khớp DEFAULT migration và `RoomSettings.defaults` phía FE |

### `RoomJoinRequestEntity` (mới, `chat/room/joinrequest/`)

| Trường | Cột | Kiểu | Ghi chú |
|---|---|---|---|
| `id.conversationId` | `conversation_id` | varchar(40) | PK phần 1 |
| `id.userId` | `user_id` | varchar(40) | PK phần 2: người được đề xuất |
| `requestedBy` | `requested_by` | varchar(40), nullable | người đề xuất |
| `requestedAt` | `requested_at` | timestamptz | |

Khoá chính `@EmbeddedId` cùng kiểu với `RoomBlockedUserEntity`.

## Vòng đời yêu cầu

```
(không có)
    │ thành viên thường đề xuất, cờ bật
    ▼
ĐANG CHỜ ──duyệt──────────────▶ xoá hàng + thành viên mới (joined_at = lúc duyệt)
    │    ──từ chối────────────▶ xoá hàng
    │    ──chặn khỏi nhóm─────▶ xoá hàng (outcome=cancelled)
    │    ──thêm thẳng bởi QTV─▶ xoá hàng + thành viên mới (outcome=approved)
    │    ──giải tán nhóm──────▶ xoá hàng (RoomDissolveCleanup)
    └────  tài khoản bị xoá ──▶ CASCADE
```

Không có trạng thái trung gian. "Đã xử lý" = không còn hàng.

## Quy tắc kiểm tra

| Quy tắc | Nơi kiểm | FR |
|---|---|---|
| Một người một yêu cầu mỗi nhóm | PK + `ON CONFLICT DO NOTHING` | FR-016 |
| Không đề xuất thành viên hiện tại | service loại trước khi ghi | Edge case |
| Không đề xuất người bị chặn / tài khoản khoá (thành viên thường) | service → `skippedUserIds` | FR-017, FR-020 |
| Không đề xuất khi nhóm đã đầy | service → 400 `MEMBER_LIMIT_EXCEEDED` | FR-019 |
| Duyệt: nhóm chưa đầy, tài khoản còn hoạt động | service, trước DELETE | FR-019, FR-020 |
| Duyệt/từ chối đúng một lần | DELETE đếm hàng → 409 | FR-015 |
| Chỉ QTV duyệt/từ chối | `RoomAccessGuard.verifyAdmin` lúc gọi | FR-022 |

## DTO backend (`record`)

```java
// chat/room/joinrequest/RoomJoinRequestDtos.java
record JoinRequestDto(
    String userId, String username, String displayName, AvatarDto avatar,
    boolean accountActive,
    String requestedById,          // nullable
    String requestedByName,        // nullable
    Instant requestedAt) {}

// chat/room/RoomDtos.java
record AddMembersResultDto(
    List<RoomMemberDto> added,
    List<String> pendingUserIds,
    List<String> skippedUserIds) {}

// chat/room/settings/RoomSettingsDtos.java — thêm trường cuối
Boolean requireMemberApproval      // KHÔNG @NotNull: null = giữ nguyên (QĐ-3)
```

## Model frontend

- `RoomSettings.requireMemberApproval` (bool, mặc định `true`), đủ ở `fromJson`, `toJson`, `copyWith`, `==`, `hashCode`.
- `RoomJoinRequest` (`data/models/room_join_request.dart`): các trường như `JoinRequestDto`.
- `AddMembersResult` (`data/models/add_members_result.dart`): `added: List<RoomMember>`, `pendingUserIds: List<String>`, `skippedUserIds: List<String>`.
