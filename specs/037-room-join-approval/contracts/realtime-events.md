# Realtime events — 037

Mọi sự kiện đi trên kênh `chat:room:{roomId}`, tức chỉ thành viên nhận được. Người đang chờ duyệt không nhận gì (FR-011).

## `room.join_request.created`

Phát khi một yêu cầu **mới** được tạo. Đề xuất lại người đã chờ thì không phát.

```json
{ "type": "room.join_request.created", "roomId": "c_…", "userId": "u_…",
  "requestedBy": "u_…", "at": 1760000000000 }
```

## `room.join_request.resolved`

Phát khi một yêu cầu rời hàng chờ.

```json
{ "type": "room.join_request.resolved", "roomId": "c_…", "userId": "u_…",
  "outcome": "approved", "at": 1760000000000 }
```

`outcome`:
- `approved`: được duyệt, hoặc được quản trị viên thêm thẳng trong lúc đang chờ
- `rejected`: bị từ chối
- `cancelled`: người đó bị chặn khỏi nhóm

Giải tán nhóm không phát sự kiện này, `room.deleted` đã đủ.

## Sự kiện có sẵn phát kèm khi duyệt

Qua `RoomMemberAdmission`, y hệt khi thêm thẳng:
- tin hệ thống trên `chat:room:{roomId}`
- `room.member_added` trên `chat:room:{roomId}`
- `room.joined` trên `system:{userId}` (kéo theo push "bạn được thêm vào nhóm")

## `room.settings.updated` (029, mở rộng)

`settings` có thêm khoá `requireMemberApproval`. Bản app cũ bỏ qua khoá lạ (`RoomSettings.fromJson` đọc theo tên).

## Xử lý phía FE

`CentrifugoService` parse hai type mới thành `RoomManagementEvent` (getter `isJoinRequestChange`). `global_chat_listener` gặp loại này thì chỉ invalidate `roomJoinRequestsProvider(roomId)` rồi dừng. `chat_screen` bỏ qua.
