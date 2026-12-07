# Contract: IPC giữa cửa sổ chính và cửa sổ xem ảnh

Kênh: `WindowMethodChannel('app.novachat/media_viewer_window', mode: ChannelMode.bidirectional)`. Hai engine (chính + phụ) cùng đăng ký handler. Tên phương thức và khoá tham số là hằng trong `media_window/media_window_protocol.dart` — không có chuỗi rời rạc ở nơi gọi.

Tham số cửa sổ lúc tạo (`WindowConfiguration.arguments`): `{"kind":"media_viewer"}` (JSON). `hiddenAtLaunch: true` — cửa sổ phụ tự đặt kích thước/vị trí/tiêu đề rồi mới hiện.

## Chính → Phụ

| Method | Args | Kết quả | Ý nghĩa |
|---|---|---|---|
| `show` | **một trong hai**: `session` (MediaViewerSession JSON, gồm ảnh chụp cảm xúc + người thả) **hoặc** `document` (`{sessionId, attachment}` — tài liệu PDF/văn bản/Office, `attachment.url` là link tươi lúc mở); kèm `locale`, `anchorBounds?` (chỉ lần đầu) | null | Thay toàn bộ nội dung, khôi phục nếu thu nhỏ, hiện + focus |
| `reactionsChanged` | `sessionId`, `messageReactions` (`{messageReactions, usersByMessage}`) | null | Cập nhật cảm xúc kèm danh sách người thả (tên thành viên chỉ có ở cửa sổ chính) |
| `itemsRemoved` | `sessionId`, `messageIds: List<String>` | null | Gỡ ảnh (xoá ở phía tôi / thu hồi). Hết ảnh → tự ẩn |
| `hide` | — | null | Ẩn (cửa sổ chính xuống khay) |
| `dispose` | — | null | Tắt preventClose rồi `close()` — huỷ thật (đổi tài khoản) |

## Phụ → Chính

| Method | Args | Kết quả | Ý nghĩa |
|---|---|---|---|
| `ready` | — | null | Engine phụ đã sẵn handler; host gửi `pendingSession` |
| `closedByUser` | `sessionId` | null | Người dùng đóng (X/Esc) hoặc hết ảnh. Gửi và **đợi** TRƯỚC khi ẩn: host bỏ phiên và trả focus về cửa sổ chính (nếu đang hiện) — không thì macOS/Windows đưa app khác lên |
| `loadPage` | `sessionId`, `beforeMillis: int?` | `{items: [...], nextBeforeMillis: int?}` | Trang kho cũ hơn |
| `toggleReaction` | `sessionId`, `messageId`, `emoji` | null | |
| `deleteForMe` | `sessionId`, `messageId` | null | |
| `recall` | `sessionId`, `messageId` | null | Xác nhận đã hỏi ở cửa sổ phụ |
| `freshUrl` | `sessionId`, `messageId` (bỏ trống với phiên tài liệu) | `String` | Link presigned mới — copy ảnh; phiên tài liệu: link của tài liệu đang xem |
| `share` | `sessionId`, `messageId` | null | Hiện cửa sổ chính + mở `/forward` |
| `viewOriginalMessage` | `sessionId`, `messageId` | null | Hiện cửa sổ chính + nhảy tới tin. Cửa sổ phụ tự ẩn trước khi gọi |

## Lỗi

- `sessionId` không khớp phiên hiện hành của host → `PlatformException(code: 'STALE_VIEWER_SESSION')`. Cửa sổ phụ bỏ qua, không toast.
- Hành động hỏng → `PlatformException(code: 'ACTION_FAILED', message: <câu thân thiện từ friendlyErrorMessage>)`. Cửa sổ phụ toast `"<hành động> lỗi: <message>"`.
- Phiên tài khoản đã đổi (`StaleSessionException`) → `code: 'STALE_ACCOUNT'`, không toast.
- `freshUrl` của phiên tài liệu khi người xem đã mất quyền (refresh 403) → `code: 'ACCESS_DENIED'`. Trình xem tài liệu hiện màn "không có quyền". Lỗi khác → trình xem dùng lại link lúc mở.
- Phiên tài liệu xin hành động chỉ ảnh mới có (cảm xúc, xoá, thu hồi, nạp trang…) → `ACTION_FAILED`.
- Cửa sổ bên kia chưa đăng ký handler / đã chết → `WindowChannelException` từ plugin. Host coi như cửa sổ phụ đã mất → trạng thái `none`, lần mở kế tạo lại. Cửa sổ phụ coi như cửa sổ chính đang bận → toast lỗi chung.

## Bất biến

- Không có token, cookie, refresh token nào nằm trong bất kỳ payload nào (FR-010). URL ảnh là presigned ngắn hạn — đã có sẵn trong tin nhắn.
- Mọi payload chỉ dùng kiểu của `StandardMessageCodec` (null, bool, int, double, String, List, Map).
