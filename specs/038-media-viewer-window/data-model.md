# Data Model: Trình xem ảnh/video trong cửa sổ riêng

Không có thay đổi DB/backend. Mọi thực thể dưới đây là model Dart phía client, sống trong bộ nhớ và đi qua IPC dưới dạng JSON (`Map<String, Object?>` chỉ gồm kiểu chuẩn của `StandardMessageCodec`).

## MediaGalleryItem *(đã có — thêm codec)*

| Trường | Kiểu | Ghi chú |
|---|---|---|
| messageId | String | Khoá duy nhất trong phiên. Chế độ single dùng URL làm id |
| senderId | String | Rỗng = ảnh tổng hợp chế độ single (không footer) |
| senderName | String | |
| senderAvatar | Avatar? | codec qua `Avatar.toJson/fromJsonOrNull` |
| attachment | Attachment | codec qua `Attachment.toJson/fromJson` |
| ts | DateTime | IPC: `tsMillis` (int, UTC epoch ms) |

Codec đặt trong `media_window/media_window_codec.dart` (không nhét `toJson` vào widget file).

## MediaViewerCapabilities *(mới)*

Tập hành động được phép cho một phiên — suy ra ở nơi mở, giữ nguyên quy tắc hiện có.

| Trường | Kiểu | Quy tắc (giống hiện tại) |
|---|---|---|
| canReact | bool | Có `MediaViewerReactions` (mở từ khung chat, có myUserId) |
| canDelete | bool | = canReact (menu "Xoá ở phía tôi" hiện khi có reactions) |
| canRecall | bool | canReact **và** ảnh của mình **và** < 24 giờ — tính theo từng item ở viewer, như cũ |
| canViewOriginalMessage | bool | Mở từ khung chat (có peerId) và item có senderId |
| canLoadMore | bool | Có loader trang kho |
| myUserId | String? | |

## MediaViewerSession *(mới — "phiên xem ảnh")*

| Trường | Kiểu | Ghi chú |
|---|---|---|
| sessionId | String | Sinh mới mỗi lần mở (đếm tăng trong host). Cửa sổ phụ bỏ qua sự kiện của phiên cũ |
| items | List<MediaGalleryItem> | mới → cũ |
| initialIndex | int | clamp vào `[0, items.length-1]` |
| headerTitle | String? | tiêu đề cửa sổ + header |
| peerId | String? | hội thoại gốc — cho "Xem tin nhắn gốc" |
| capabilities | MediaViewerCapabilities | |
| messageReactions | Map<String, Map<String,String>> | ảnh chụp lúc mở; sau đó cập nhật bằng `reactionsChanged` |

**Validation**: `items` không rỗng; `initialIndex` hợp lệ; nếu `capabilities.canReact` thì `myUserId != null`.

## MediaViewerOrigin *(chỉ ở host, KHÔNG đi qua IPC)*

Bộ callback sống ở cửa sổ chính cho phiên hiện hành: `InAppMediaViewerActions` (đã bọc `MediaViewerReactions`, loader trang kho, ProviderContainer, router). Bị thay khi có phiên mới, bị bỏ khi cửa sổ phụ ẩn/huỷ.

## Trạng thái cửa sổ phụ (host)

```text
none ──open()──▶ creating ──ready──▶ visible ◀──open()── hidden
                    │                  │  ▲                ▲
                    │                  │  └──── open() ────┘
                    │                  └──X / Esc / hết ảnh──▶ hidden
                    └──lỗi tạo──▶ none (+ fallback lớp phủ)
any ──đổi tài khoản / onWindowsChanged mất cửa sổ──▶ none
```

- `creating`: mọi `open()` chỉ ghi đè `pendingSession`; khi `ready` gửi đúng phiên cuối.
- `visible`/`hidden`: `open()` gửi `show(session)` rồi `WindowController.show()` + cửa sổ phụ tự `focus`.
- Cửa sổ chính bấm X (ẩn xuống khay) → host ẩn luôn cửa sổ phụ (`hide`).
