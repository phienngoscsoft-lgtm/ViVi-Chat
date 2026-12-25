# API — chat-backend

> Base URL local: `http://localhost:8080`
> Mọi response trả `application/json`. Mọi endpoint không phải `/api/auth/**` hoặc `/api/health` đều cần header `Authorization: Bearer <JWT_APP>`.

---

## Test / Health (đã có)

### GET `/api/health` — chẩn đoán kết nối
**Không cần đăng nhập, không bị filter bản quyền chặn.** Ứng dụng khách gọi để phân biệt "máy chủ chết" với "mạng của máy tôi hỏng": chỉ cần *nhận được* phản hồi này là đủ kết luận đường mạng thông và máy chủ còn sống.

```json
{
  "status": "UP",
  "service": "chat-backend",
  "serverTime": 1754380800000,
  "components": { "database": "UP", "realtime": "UP" }
}
```

- `status`: `UP` khi mọi thành phần tốt, `DEGRADED` khi có thành phần `DOWN`.
- `components.database`: kết quả `SELECT 1`.
- `components.realtime`: Centrifugo có trả lời `POST /api/info` không (một lần thử, không qua retry/circuit breaker).

Kết quả được giữ tạm 3 giây (`ServerHealthService.CACHE_TTL`) nên nhiều máy khách cùng hỏi không dội tải vào DB và Centrifugo. **Bộ nhớ tạm này cũng là căn cứ để ứng dụng nhận ra mạng yếu**: endpoint gần như không tốn công tính toán, nên nó trả lời chậm nghĩa là phần chậm nằm ở đường truyền.

Phía ứng dụng: `services/connection_monitor.dart` quy lỗi về các kết luận —
`deviceOffline` / `networkPathBroken` (lỗi phía người dùng), `serverUnavailable` / `serverDegraded` (lỗi phía máy chủ), `slowLink` (đường truyền chậm ≥ 2s hoặc chập chờn), `realtimeUnavailable`, `undetermined`.
Một kết luận mới phải lặp lại ở lần kiểm kế tiếp mới được hiển thị (chống nhấp nháy), trừ khi người dùng tự bấm "Kiểm tra lại" hoặc hệ điều hành báo mất hẳn mạng.

> Các endpoint thử nghiệm `/api/test/{ping,token,publish}` đã bị **gỡ** (2026-09-27, SEC-07):
> `token` cấp token Centrifugo cho `userId` bất kỳ, `publish` phát vào mọi kênh bằng API key
> server. Kiểm tra sống/chết dùng `/api/health`; thử pipeline realtime thì gọi thẳng Server
> API của Centrifugo bằng API key (xem [setup.md](setup.md)).

---

## Auth (giai đoạn 1)

Contract chi tiết: [`specs/001-user-auth/contracts/auth-api.yaml`](../specs/001-user-auth/contracts/auth-api.yaml).

### POST `/api/auth/register`

**Không cần token.**

Body:
```json
{ "username": "alice", "password": "secret123", "displayName": "Alice" }
```

| Field | Rule |
|-------|------|
| `username` | bắt buộc, 3-32 ký tự, regex `^[a-zA-Z0-9_]+$` |
| `password` | bắt buộc, tối thiểu 8 ký tự, tối đa 128 |
| `displayName` | optional, ≤128; rỗng → dùng `username` |

Response 200:
```json
{
  "token": "eyJhbGciOi...",
  "expiresIn": 604800,
  "user": {
    "id": "u_3f9a8b2c1d0e",
    "username": "alice",
    "displayName": "Alice",
    "createdAt": "2026-05-14T07:30:00Z"
  }
}
```

Lỗi: `400 VALIDATION_FAILED`, `409 CONFLICT` (username đã tồn tại, so sánh không phân biệt hoa thường),
`403 LICENSE_USER_LIMIT_REACHED` (bản on-premise đã dùng hết hạn mức người dùng của license —
xem [on-premise-license.md](on-premise-license.md)).

### POST `/api/auth/login`

**Không cần token.**

Body:
```json
{ "username": "alice", "password": "secret123" }
```

Response 200: cùng shape như `/register`.

Lỗi:
- `401 UNAUTHENTICATED` với CÙNG message `"Invalid credentials"` cho cả 2 trường hợp "user không tồn tại" và "password sai" (chống user enumeration).
- `403 ACCOUNT_DEACTIVATED` khi mật khẩu ĐÚNG nhưng tài khoản đã bị admin khoá. Chỉ kiểm tra sau khi xác thực mật khẩu nên không lộ trạng thái tài khoản cho người dò. `POST /api/auth/refresh` trả cùng mã lỗi này.
- `403 LDAP_ACCESS_DENIED` (feature 041) — đúng mật khẩu domain nhưng không thuộc `app.auth.ldap.allowed-group-dn`.
- `503 LDAP_UNAVAILABLE` (feature 041) — không liên lạc được máy chủ danh bạ, hết thời gian chờ, hoặc tài khoản dịch vụ bị từ chối.

#### Đăng nhập bằng LDAP / Active Directory (feature 041)

Khi `app.auth.ldap.enabled=true`, tên chưa có tài khoản hoặc tài khoản nguồn `LDAP` được xác thực bằng danh bạ công ty (tìm bằng tài khoản dịch vụ → bind bằng DN người dùng). Lần đầu thành công tự tạo tài khoản `authSource: "LDAP"` với tên hiển thị / email / phòng ban / chức danh từ danh bạ; các lần sau không ghi đè hồ sơ. Tài khoản `LOCAL` (vd admin) **luôn** dùng mật khẩu nội bộ, kể cả khi danh bạ hỏng hoặc có người trùng tên trong danh bạ. Sai mật khẩu, tên không tồn tại, mật khẩu rỗng, tên khớp nhiều người đều trả cùng `401 "Invalid credentials"`. Cấu hình: [ldap-login.md](ldap-login.md).

#### Giới hạn số thiết bị đăng nhập cùng lúc

Mỗi lần đăng nhập (hoặc đăng ký, đổi mật khẩu) mở một **phiên** mới: một dòng `refresh_tokens` có `session_id` riêng, và access token mang mã đó trong claim `sid` (V79). Tối đa `APP_JWT_MAX_DEVICES` phiên sống cùng lúc (mặc định 5). Phiên thứ `N+1` đẩy phiên **lâu không dùng nhất** ra (gia hạn lâu nhất — `expires_at` nhỏ nhất, vì nó được đặt lại mỗi lượt refresh) qua `SessionRevoker.revokeSessions`. Trước 12/2026 là phiên *đăng nhập sớm nhất*: trên prod, một iPhone mất phiên rồi đăng nhập lại đã đá mất máy tính của chính người đó (đăng nhập lâu nhất nhưng vẫn dùng hằng ngày), trong khi các phiên mồ côi của điện thoại vẫn giữ suất.

1. đánh dấu `refresh_tokens.revoked_at` + `revoked_reason = DEVICE_LIMIT_REACHED` (giữ dòng để máy kia biết lý do; GC dọn khi `expires_at` trôi qua);
2. gỡ dòng `device_tokens` đăng ký bằng phiên đó, gửi push `security_alert` (reason `DEVICE_LIMIT_REACHED`) tới máy đó;
3. làm mới `LoginSessionStatusCache`;
4. ngắt realtime của người dùng bằng mã 3014: mọi máy của họ xin lại token kết nối, máy bị đẩy nhận 403 và về màn đăng nhập, các máy khác nối lại êm.

`AccountStatusEnforcementFilter` tra `sid` của access token ở mỗi request (cache cùng TTL với `AccountStatusCache`) nên máy bị đẩy nhận `403 SESSION_REVOKED` **ngay**, không đợi access token hết hạn. Phiên không còn dòng nào (đã tự đăng xuất) cũng nhận `403 SESSION_REVOKED` với `revocationReason: null`. Access token phát trước V79 không có `sid` nên không bị kiểm — tự hết hạn theo TTL.

`POST /api/auth/refresh` xoay vòng token **trong cùng phiên** (một câu `UPDATE` đổi `token_hash`, giữ `session_id` và `created_at`) nên không chiếm thêm suất. Hai lượt refresh song song bằng cùng token: chỉ một lượt thắng, lượt kia `401`. Hai lượt đăng nhập song song của cùng người được xếp hàng bằng `pg_advisory_xact_lock` nên không lọt lên `N+1` phiên.

**Máy mất phản hồi refresh (V86).** Lượt xoay vòng lùi token cũ xuống `previous_token_hash` (bản băm SHA-256, như `token_hash`). Máy gửi lên token liền trước nghĩa là phản hồi của lượt xoay vòng gần nhất chưa về tới máy (mạng chập chờn, iOS treo app, app bị tắt trước khi lưu) → server cấp lại cặp token mới cho **chính phiên đó** thay vì `401`, giữ nguyên `previous_token_hash` để lần này mất phản hồi nữa vẫn thử lại được. Không giới hạn thời gian: máy thường chỉ phát hiện vào lần mở app sau, có khi qua đêm. Token cũ hơn token liền trước (máy đã dùng token mới rồi) vẫn `401`; phiên đã bị đá hoặc hết hạn thì token liền trước cũng `401`. `POST /api/auth/logout` bằng token liền trước cũng đóng đúng phiên đó.

Log để chẩn đoán (dòng access log của `/api/auth/refresh` không có `user`): `WARN Refresh bằng token liền trước … user=… session=…` mỗi lần cứu được một phiên; `INFO Refresh bị từ chối: …` kèm lý do (token lạ, phiên hết hạn, phiên bị đá + `revoked_reason`).

### GET `/api/me`

**Cần header `Authorization: Bearer <token>`**.

Response 200:
```json
{
  "id": "u_3f9a8b2c1d0e",
  "username": "alice",
  "displayName": "Alice",
  "createdAt": "2026-05-14T07:30:00Z",
  "role": "USER",
  "active": true,
  "mustChangePassword": false
}
```

`role` (`USER` | `ADMIN`), `active`, `mustChangePassword` và `authSource` (`LOCAL` | `LDAP`, feature 041) có mặt ở mọi response mang shape `UserDto`. Client ẩn mọi thao tác đổi/đặt lại mật khẩu khi `authSource = LDAP`. Client dùng `role` để quyết định có hiện màn quản trị hay không — nhưng đó chỉ là lớp hiển thị, backend vẫn kiểm tra quyền trên từng request.

Lỗi: `401 UNAUTHENTICATED` (thiếu/sai/hết hạn token).

Khi người dùng đã đặt ảnh (feature 015 / V82), `UserDto` có thêm `avatar` (4 cỡ vuông) và `cover` (ảnh bìa hồ sơ, 2 cỡ 3:1); chưa đặt thì trường đó không có trong JSON:
```json
"cover": {
  "regularUrl": "https://…/avatars/cover/<baseKey>/720.jpg",
  "largeUrl":   "https://…/avatars/cover/<baseKey>/1500.jpg"
}
```
`GET /api/users/{userId}` (popup hồ sơ người khác) trả cùng shape.

### POST `/api/me/cover` — đặt ảnh bìa hồ sơ

`multipart/form-data`, field `file`: ảnh JPG/PNG/WebP ≤ 5 MB (chung luật với avatar: MIME đọc từ magic bytes, chặn ảnh > 100MP). Server cắt giữa về **3:1**, xuất **JPEG** 2 cỡ 720×240 và 1500×500 (client tự cắt gửi PNG 1500×500 cũng được lưu thành JPEG). Chỉ chủ tài khoản đổi được ảnh bìa của mình. Rate limit 10 lần/phút/người.

Response 200: `{ "regularUrl": "…/720.jpg", "largeUrl": "…/1500.jpg" }`. Ảnh cũ vào `avatar_trash` (scope `cover`), `AvatarGcJob` xoá sau `app.avatar.gc.grace-period`.

Lỗi: `400 UNSUPPORTED_MEDIA_TYPE` (không phải JPG/PNG/WebP), `400 INVALID_IMAGE` (khai báo sai định dạng / không giải mã được), `400 FILE_TOO_LARGE`, `401`.

Không phát realtime: popup hồ sơ tải lại `GET /api/users/{userId}` mỗi lần mở.

### DELETE `/api/me/cover` — gỡ ảnh bìa

`204 No Content`, idempotent (chưa có ảnh bìa vẫn 204).

### Lớp bảo vệ chung

Filter `AuthEnforcementFilter` (Order 20) chặn mọi request `/api/**` thiếu/sai token, trừ:
- `/api/auth/**` — luôn pass-through.
- `/actuator/**` và mọi path không bắt đầu bằng `/api/` — pass-through.

Token được parse bởi `AuthFilter` (Order 10): nếu hợp lệ → set request attribute `userId` và `username`; nếu sai/thiếu → không set → `AuthEnforcementFilter` trả 401.

Hai filter này KHÔNG tra DB nên không biết tài khoản có bị khoá hay không: access token đã phát vẫn dùng được tới hết TTL (15 phút). Thao tác khoá đã xoá sạch refresh token nên phiên không kéo dài quá mức đó. Riêng các endpoint quản trị tự kiểm tra lại quyền + trạng thái trong DB nên mất hiệu lực ngay lập tức.

---

## Xác thực 2 lớp (feature 043)

Mã TOTP (RFC 6238: SHA1, 6 số, 30 giây, lệch ±30 giây) từ Google/Microsoft Authenticator, kèm 10 mã dự phòng dùng một lần.

### Đăng nhập 2 bước

`POST /api/auth/login` với tài khoản đã bật 2FA trả **200**:
```json
{ "twoFactorRequired": true, "challengeToken": "eyJ...", "expiresIn": 300 }
```
Không có access token. Gửi tiếp `POST /api/auth/login/two-factor` `{ "challengeToken": "...", "code": "123456" }`
(`code` là mã 6 số hoặc một mã dự phòng dạng `ABCDE-FGHJK`) → `AuthResponse` như đăng nhập thường.
Lỗi: `401 INVALID_TWO_FACTOR_CODE` (sai / đã dùng), `401 TWO_FACTOR_CHALLENGE_EXPIRED` (quá 5 phút), `403 ACCOUNT_DEACTIVATED`.
Giới hạn 5 lần/phút/IP. `challengeToken` ký bằng khoá khác access token nên không dùng được làm `Authorization`.

### Tự quản lý — `/api/me/two-factor`

| Method | Path | Body | Kết quả |
|---|---|---|---|
| GET | `/api/me/two-factor` | | `{ enabled, recoveryCodesRemaining, setupRequired }` |
| POST | `/api/me/two-factor/setup` | | `{ secret, otpauthUri }` — gọi lại thì thay secret chờ |
| POST | `/api/me/two-factor/enable` | `{ code }` | `{ recoveryCodes: [10 mã] }` — chỉ trả một lần; sau đó nên `POST /api/auth/refresh` |
| POST | `/api/me/two-factor/disable` | `{ code }` | 204 |

Lỗi: `400 INVALID_TWO_FACTOR_CODE`, `400 TWO_FACTOR_SETUP_NOT_STARTED`, `400 TWO_FACTOR_NOT_ENABLED`.

### Admin — `DELETE /api/users/{userId}/two-factor`

Gỡ 2FA cho người mất điện thoại (204). Chỉ admin đang hoạt động; ghi nhật ký `TWO_FACTOR_RESET`.

### Chính sách bắt buộc

`APP_TWO_FACTOR_ENFORCEMENT=NONE|ADMINS|ALL`. Người thuộc diện mà chưa bật nhận token mang claim `tfs`; mọi `/api/**` trả
`403 TWO_FACTOR_SETUP_REQUIRED` trừ `/api/auth/**`, `/api/me`, `/api/me/two-factor/**` và kiểm tra phiên bản app.
Bật xong gọi `/api/auth/refresh` để có token không còn cờ.

Secret lưu mã hoá AES-256-GCM bằng `APP_TWO_FACTOR_ENCRYPTION_KEY` (Base64 32 byte; trống = suy từ `APP_JWT_SECRET`).
Đổi khoá → mọi người phải thiết lập lại.

## Chính sách lưu giữ tin nhắn (feature 044)

### GET `/api/retention-policy`

Cần token. Trả `{ "messageRetentionDays": 365 }`; `0` = giữ vĩnh viễn. App hiện thông báo trong Cài đặt → Chung khi > 0.

Cấu hình máy chủ: `APP_MESSAGE_RETENTION_DAYS` (mặc định 0, sàn 30), `APP_MESSAGE_RETENTION_CRON` (2:15 hằng đêm),
`APP_MESSAGE_RETENTION_MAX_PER_RUN` (50.000). Mỗi đêm xoá vĩnh viễn mọi tin cũ hơn hạn (còn sống, đã xoá, đã thu hồi)
cùng dữ liệu con và tệp không còn tin nào dùng; ghi nhật ký `MESSAGES_EXPIRED`.

## Xuất / xoá dữ liệu người dùng (feature 045, chỉ ADMIN)

### POST `/api/users/{userId}/data-export`
Trả `{ "downloadPath": "/api/data-exports/eyJ...", "fileName": "vivichat-alice.zip", "expiresIn": 300 }` và ghi
`USER_DATA_EXPORTED`. `GET {downloadPath}` **không cần token** (chữ ký nằm trong đường dẫn, sống `APP_USER_DATA_EXPORT_LINK_TTL`)
→ `application/zip`: `README.txt`, `profile.json`, `conversations/NNN-<tên>.txt` (mọi hội thoại người đó tham gia, giờ
`APP_USER_DATA_TIME_ZONE`), `files/<mã tin>-<tên tệp>` (tệp chính người đó gửi). Link sai/hết hạn → 401.

### POST `/api/users/{userId}/erase` `{ "deleteSentMessages": false }`
Chỉ tài khoản đã khoá (`400 USER_MUST_BE_DEACTIVATED`). Ẩn danh hồ sơ ("Người dùng đã xoá", xoá phòng ban/chức danh/email/
ảnh, tên đăng nhập → `deleted_…`), xoá 2FA và máy nhận thông báo; `deleteSentMessages: true` xoá vĩnh viễn mọi tin + tệp
người đó gửi. Trả `{ "deletedMessages": N }`, ghi `USER_DATA_ERASED`. Không hoàn tác được.

## Nhật ký kiểm toán (feature 042, chỉ ADMIN)

### GET `/api/audit-events?action=&actorUserId=&targetUserId=&from=&to=&limit=50&offset=0`

Mới nhất trước. `limit` 1–200 (mặc định 50); `from`/`to` là ISO-8601 (`to` loại trừ).

```json
{ "items": [ { "id": 12, "occurredAt": "2026-12-07T03:00:00Z", "action": "LOGIN_FAILED", "outcome": "FAILURE",
  "actorUserId": null, "actorUsername": "alice", "targetUserId": null, "targetLabel": null,
  "detail": "UNAUTHENTICATED", "ipAddress": "10.0.0.5", "userAgent": "Mozilla/5.0 ..." } ], "total": 1 }
```

`action`: `LOGIN_SUCCEEDED`, `LOGIN_FAILED`, `PASSWORD_CHANGED`, `USER_CREATED`, `USER_UPDATED`, `USER_PASSWORD_RESET`,
`USER_ROLE_CHANGED`, `USER_DEACTIVATED`, `USER_REACTIVATED` (các feature sau có thể thêm loại mới — client phải chịu được mã lạ).

Feature 048 thêm ba loại để thao tác quản trị luôn để lại dấu vết:

| `action` | Khi nào | `detail` |
|---|---|---|
| `AUDIT_LOG_VIEWED` | Mỗi lần gọi endpoint này (kể cả trang sau) — xem nhật ký cũng là một thao tác được ghi | Tóm tắt bộ lọc: `action=…; actor=…; target=…; from=…; to=…; offset=N; limit=N` (chỉ trường có giá trị) |
| `APP_RELEASE_PUBLISHED` | Admin công bố bản cập nhật app thành công (`POST /api/app/releases`) | `platform=…; version=<tên> (<mã>); minSupported=…; url=<đường tải>` |
| `ADMIN_ACCESS_DENIED` (`FAILURE`) | Người đã đăng nhập nhưng không phải admin đang hoạt động gọi API quản trị → `403`. Thiếu token (`401`) không ghi | `METHOD /đường-dẫn` (không có query string) |

Lỗi: `401` thiếu token, `403` không phải admin đang hoạt động, `400 VALIDATION_FAILED` khi `action` không tồn tại.

- Ghi trong giao dịch riêng: đăng nhập thất bại vẫn có dòng nhật ký; ghi nhật ký lỗi không làm hỏng thao tác chính.
- Không bao giờ chứa mật khẩu, token hay mật khẩu tạm. Không có API sửa/xoá dòng nhật ký.
- Giữ `APP_AUDIT_RETENTION_DAYS` ngày (mặc định 400, sàn 365), dọn hằng ngày lúc `APP_AUDIT_CLEANUP_CRON`.

## Centrifugo token

### GET `/api/centrifugo/token`
Header `Authorization: Bearer <JWT_APP>`. Trả:
```json
{ "token": "eyJ...", "expiresIn": 86400, "wsUrl": "ws://localhost:8000/connection/websocket" }
```

---

## Direct Message

### POST `/api/chat/dm/{peerId}/messages`
Body:
```json
{ "text": "hi", "clientMessageId": "uuid-from-client" }
```
Server:
1. Tạo `messageId`, `serverTs`.
2. (Giai đoạn 2) lưu DB.
3. Publish vào kênh `chat:dm:{minId}_{maxId}` payload:
   ```json
   {
     "type": "message",
     "id": "m_abc",
     "from": "u_001",
     "to": "u_002",
     "text": "hi",
     "ts": 1715600000000,
     "clientMessageId": "uuid-from-client",
     "reactions": []
   }
   ```
Trả message vừa publish. Field `type` giúp client phân biệt với event reaction trên cùng kênh.

**Chống trùng theo `clientMessageId`** (feature 033 — áp dụng cả `POST /api/rooms/{roomId}/messages` và `POST /api/me/documents/messages`):
- `clientMessageId` tuỳ chọn, **tối đa 64 ký tự** (vượt → `400 VALIDATION_FAILED`).
- Cùng người gửi + cùng `clientMessageId` trong **7 ngày** → server chỉ lưu **một** tin, kể cả khi nhiều request tới đồng thời (khoá advisory theo giao dịch, vì unique index của bảng `messages` phân vùng buộc phải chứa `created_at`).
- Request trùng trả `200` với đúng tin đã lưu và **không** phát lại side-effect: không publish kênh chat, không `message.notify` / `conversation.joined`, không push, không link preview, không ghi lại mục dung lượng My Documents.
- Kiểm tra quyền vẫn chạy trước: người gửi đã mất quyền thì request trùng nhận `403`.
- Client dùng cơ chế này để tự gửi lại an toàn từ hàng đợi gửi ([specs/033-reliable-message-outbox](../specs/033-reliable-message-outbox/contracts/send-message-idempotency.md)).

**Giới hạn `text`: tối đa 4000 ký tự** (đếm theo UTF-16 code unit, đúng đơn vị `String.length` của Java). Vượt → `400 VALIDATION_FAILED` với message `"text: Tin nhắn tối đa 4000 ký tự"`. Tin nhóm (`POST /api/rooms/{roomId}/messages`) dùng chung DTO nên cùng giới hạn. Composer Flutter chặn sẵn tại chỗ theo hằng `kMessageTextMaxLength` ([message_limits.dart](../chat_frontend/lib/core/chat/message_limits.dart)) — đổi giới hạn phải sửa cả hai nơi.

**Định dạng văn bản — trường `format`** (feature 040, áp dụng cả `POST /api/rooms/{roomId}/messages` và `POST /api/me/documents/messages`; contract đầy đủ: [specs/040-rich-text-formatting/contracts/message-format-api.yaml](../specs/040-rich-text-formatting/contracts/message-format-api.yaml)):

```json
{
  "text": "Họp gấp\n• Báo cáo",
  "format": {
    "v": 1,
    "spans": [ { "s": 0, "e": 7, "b": true, "color": "red", "size": "lg" } ],
    "lists": [ { "line": 1, "type": "bullet", "level": 1 } ]
  }
}
```

- `text` vẫn là chữ thuần — ký hiệu đầu dòng danh sách (`• `, `1. `, thụt 4 dấu cách mỗi cấp) là chữ thật trong `text`. Tìm kiếm, xem trước, thông báo và app bản cũ đọc thẳng `text`.
- `spans`: đoạn kiểu chữ theo vị trí UTF-16 trên `text` đã lưu (mention dạng `<@userId>`), không chồng nhau. Cờ `b`/`i`/`u`/`st`/`code`; `size` ∈ `sm|lg|xl`; `color` ∈ `red|orange|yellow|green|blue|purple` (màu theo tên, client tự quy ra màu thật).
- `lists`: dòng nào (tách theo `\n`) là mục danh sách, `type` ∈ `bullet|ordered`, `level` 1..3.
- Đoạn/dòng sai (vị trí ngoài chuỗi, enum lạ, chồng nhau) bị **bỏ âm thầm**, chữ vẫn lưu. Vượt trần `app.message-format.max-spans` / `max-list-lines` (mặc định 500) → `400 FORMAT_TOO_LARGE`.
- `{"v":1}` rỗng có nghĩa: tin có dấu `*…*` người gửi cố ý giữ — client KHÔNG áp luật cặp dấu cũ. Tin không có `format` vẽ như trước (luật cặp dấu feature 006).
- Payload tin nhắn (history, realtime, chuyển tiếp) trả lại `format`; `null`/vắng khi tin không định dạng hoặc đã thu hồi. Chuyển tiếp copy nguyên `format` của tin gốc.

### GET `/api/chat/dm/{peerId}/messages?limit=50&before={ts}`
Phân trang lịch sử. Lấy từ Postgres (giai đoạn 2 đã hoàn tất phần persist). `limit` mặc định 50, tối đa 100. `before` là epoch ms; tin có `createdAt < before` được trả về, sắp xếp mới nhất trước. Mỗi `item` đính kèm `reactions` hiện tại (mảng `{userId, emoji, ts}`).

Response còn kèm `pinEvents` — log lịch sử ghim/bỏ ghim nằm trong cùng cửa sổ thời gian của trang (từ `oldest_message_ts` đến `before` exclusive). FE merge `pinEvents` vào timeline để render thành "system message" (chip ở giữa khung chat). Shape:
```json
{
  "items": [
    {
      "type": "message",
      "id": "m_xxx",
      "from": "...",
      "to": "...",
      "text": "...",
      "ts": 1715600000000,
      "clientMessageId": null,
      "reactions": [ { "userId": "u_001", "emoji": "❤️", "ts": 1715600100000 } ]
    }
  ],
  "pinEvents": [
    {
      "id": "pe_xxx",
      "action": "pin",
      "actorId": "u_001",
      "messageId": "m_xxx",
      "messagePreview": "xuống e bảo cái này",
      "ts": 1715600100000
    },
    {
      "id": "pe_yyy",
      "action": "unpin",
      "actorId": "u_001",
      "messageId": "m_xxx",
      "messagePreview": "xuống e bảo cái này",
      "ts": 1715600200000
    }
  ],
  "nextBefore": 1715599000000,
  "hasMore": true
}
```

`messagePreview` là snapshot tại thời điểm log → vẫn đọc được kể cả khi tin gốc bị xoá hoặc edit sau đó.

**Nhảy tới một tin — `?until={messageId}`** (loại trừ với `before`): trả liền một mạch từ tin mốc tới tin mới nhất trong MỘT request, để client mở tin đã đánh dấu / kết quả tìm kiếm mà không phải lặp phân trang lùi hàng chục lượt. Trần **500 tin**/lượt; nếu tin mốc nằm ngoài trần thì nó không có trong `items` và client tự lùi tiếp bằng `before`. `hasMore` cho biết còn tin cũ hơn tin cuối trang, `nextBefore` là cursor lùi tiếp.

- `404` — `until` trỏ tin không tồn tại hoặc không thuộc hội thoại này (client phân biệt "tin đã bị xoá" với "tin quá cũ" nhờ mã này).

Idempotency: gửi lại POST với cùng `(senderId, clientMessageId)` trả về cùng `id` (không tạo trùng).

### PUT `/api/chat/messages/{messageId}/reactions/me`

Đặt / đổi / bỏ reaction của user hiện tại trên một message DM (mô hình 1 user / 1 reaction / 1 message theo style Zalo).

Body:
```json
{ "emoji": "❤️" }
```
- `emoji = null` hoặc chuỗi rỗng → bỏ reaction của user trên message.
- Caller phải là member của conversation chứa message (kiểm tra qua `conversation_members`). Không phải member → `404 NOT_FOUND` (không lộ message tồn tại).
- Tin đã thu hồi: đặt reaction → `409 MESSAGE_RECALLED`; bỏ reaction vẫn `200` (thu hồi đã tự xoá hết reaction).

Server publish lên kênh `chat:dm:{minId}_{maxId}` payload event reaction:
```json
{
  "type": "reaction",
  "messageId": "m_abc",
  "userId": "u_001",
  "emoji": "❤️",
  "ts": 1715600100000
}
```
`emoji = null` trong event nghĩa là user đó vừa bỏ reaction.

Response 200 — snapshot reactions hiện tại của message:
```json
{
  "messageId": "m_abc",
  "reactions": [
    { "userId": "u_001", "emoji": "❤️", "ts": 1715600100000 },
    { "userId": "u_002", "emoji": "👍", "ts": 1715600200000 }
  ]
}
```

Lỗi: `401 UNAUTHENTICATED`, `404 NOT_FOUND` (message không tồn tại hoặc caller không phải member), `409 MESSAGE_RECALLED` (đặt reaction lên tin đã thu hồi).

### PUT `/api/chat/messages/{messageId}/pin`

Ghim / bỏ ghim một message, dùng chung cho **cả DM lẫn nhóm** (feature 025). Pin là **shared cho cả conversation** (Zalo-style): bất kỳ member nào ghim thì mọi thành viên đều thấy banner; bất kỳ member nào cũng có thể bỏ ghim, không phân biệt vai trò (owner/admin/member).

Body:
```json
{ "pinned": true }
```
- `pinned = true` → ghim (idempotent: ghim lại tin đã ghim không tạo row mới, không publish event mới).
- `pinned = false` → bỏ ghim. Bỏ ghim tin chưa được ghim = no-op.
- `pinned = true` với tin đã thu hồi → `409 MESSAGE_RECALLED`.
- Caller phải là member của conversation; non-member → `404 NOT_FOUND` (không lộ message tồn tại).
- **Rate limit 30 thao tác / phút / user** (feature 025). Áp cho cả DM lẫn nhóm: trong nhóm mỗi lần ghim đều phát realtime tới toàn bộ thành viên và chèn một dấu vết vĩnh viễn vào lịch sử chung. Vượt ngưỡng → `429 TOO_MANY_REQUESTS`.

Khi state thật sự đổi, server publish payload dưới đây lên kênh của conversation — `chat:dm:{minId}_{maxId}` với DM, `chat:room:{conversationId}` với nhóm:
```json
{
  "type": "pin",
  "messageId": "m_abc",
  "pinned": true,
  "pinnedBy": "u_001",
  "pinnedAt": 1715600100000,
  "eventId": "pe_xxx",
  "action": "pin",
  "actorId": "u_001",
  "messagePreview": "xuống e bảo cái này",
  "ts": 1715600100000
}
```
Với `pinned = false`: `pinnedAt = null`, `action = "unpin"`, `pinnedBy`/`actorId` = user vừa bỏ ghim.

FE dùng cùng event cho 2 mục đích:
- cập nhật state banner pin (`pinned`/`pinnedBy`/`pinnedAt`),
- chèn 1 dòng system message vào timeline (`eventId`/`action`/`actorId`/`messagePreview`/`ts`) — tương đương 1 entry trong `pinEvents` của history.

Response 200 — trạng thái pin hiện tại của message:
```json
{
  "messageId": "m_abc",
  "pinned": true,
  "pinnedBy": "u_001",
  "pinnedAt": 1715600100000
}
```

Lỗi: `400 VALIDATION_FAILED` (thiếu `pinned`), `401 UNAUTHENTICATED`, `404 NOT_FOUND`, `429 TOO_MANY_REQUESTS`.

### GET `/api/chat/dm/{peerId}/pins`

Danh sách tin ghim của một DM, sort theo `pinnedAt` giảm dần (mới ghim trước). Mỗi entry trả về kèm **full message data** (gồm reactions) để FE dùng trực tiếp cho banner và scroll-to-message — không cần chéo gọi history.

Response 200:
```json
{
  "items": [
    {
      "pinnedBy": "u_002",
      "pinnedAt": 1715600200000,
      "message": {
        "type": "message",
        "id": "m_xyz",
        "from": "u_002",
        "to": "u_001",
        "text": "Mai 9h họp nhé",
        "ts": 1715500000000,
        "clientMessageId": null,
        "reactions": []
      }
    }
  ]
}
```

DM chưa có hội thoại → `items: []` (không 404).

Lỗi: `400 INVALID_PEER` (`peerId == self`), `401 UNAUTHENTICATED`, `404 NOT_FOUND` (peer không tồn tại).

### GET `/api/rooms/{roomId}/pins` (feature 025)

Danh sách tin ghim **của một nhóm**, kèm dấu vết ghim/bỏ ghim theo cửa sổ thời gian.

Vì sao tách riêng thay vì trả kèm history như DM: `GET /api/rooms/{roomId}/messages` trả **mảng thuần** (không bọc object như `HistoryResponse` của DM), đổi kiểu phản hồi sẽ phá vỡ các bản app đã cài. FE gọi endpoint này song song với history — đúng bằng số round-trip DM đang dùng.

| Query param | Bắt buộc | Ý nghĩa |
|---|---|---|
| `from` | không | Epoch millis. Chỉ lấy dấu vết từ mốc này trở đi (inclusive). Thường là `ts` của tin cũ nhất trong trang lịch sử vừa tải. Bỏ trống ⇒ không giới hạn phía cũ. |
| `before` | không | Epoch millis. Chỉ lấy dấu vết trước mốc này (exclusive). Bỏ trống ⇒ không giới hạn phía mới (dùng cho trang đầu). |

Response 200:
```json
{
  "items": [
    {
      "pinnedBy": "u_002",
      "pinnedAt": 1715600200000,
      "message": {
        "type": "message",
        "id": "m_xyz",
        "from": "u_002",
        "to": "c_room123",
        "senderName": "Bob",
        "text": "Địa điểm họp: tầng 3",
        "ts": 1715500000000,
        "reactions": []
      }
    }
  ],
  "events": [
    { "id": "pe_1", "action": "pin", "actorId": "u_002", "messageId": "m_xyz", "messagePreview": "Địa điểm họp: tầng 3", "ts": 1715600200000 }
  ]
}
```

Quy tắc:
- `items` sort theo `pinnedAt` giảm dần, **tối đa 50 mục** (tin ghim mới nhất). Số tin *được* ghim không giới hạn — tin ghim vượt trần vẫn nằm trong DB và quay lại danh sách khi các ghim mới hơn bị gỡ.
- Mỗi `message` có `senderName` — nhóm nhiều người gửi nên client không suy ra được từ id hội thoại như ở DM.
- **Danh sách giống nhau với mọi thành viên**: KHÔNG lọc theo `history_cleared_at` hay trạng thái ẩn riêng của người gọi. Ghim là trạng thái chung của nhóm; người đã ẩn tin phía mình vẫn thấy mục ghim, chỉ là không nhảy tới được (client hiện thông báo nhẹ).
- Mục ghim trỏ tới tin không còn tồn tại bị loại khỏi `items` thay vì gây lỗi.

Lỗi: `401 UNAUTHENTICATED`, `403 NOT_A_MEMBER` (không phải thành viên nhóm), `404 NOT_FOUND` (nhóm không tồn tại hoặc đã xoá).

---

## User Discovery & Conversations (feature 002)

Contract chi tiết: [`specs/002-dm-conversations-ux/contracts/dm-discovery-api.yaml`](../specs/002-dm-conversations-ux/contracts/dm-discovery-api.yaml).

### GET `/api/users/search?q={query}`

**Cần header `Authorization`.** Tìm user theo username/displayName.

| Field | Rule |
|-------|------|
| `q` | bắt buộc, 1–64 ký tự (sau trim), không-empty |

Khớp:
- **Prefix** trên `username` (case-insensitive).
- **Substring** trên `displayName` và trên tên gợi nhớ do chính người gọi đặt (case-insensitive).
- **Bỏ dấu (accent-insensitive), hai chiều**: gõ `duc` ra `Đức`, gõ `Đức` ra `duc`. Cột và từ khoá cùng đi qua hàm SQL `search_normalize()` (`lower(unaccent(...))`, migration V61). Hệ quả cần biết: gõ `d` sẽ gợi ý cả tên bắt đầu bằng `D` lẫn `Đ` — đúng như thiết kế.
- User được trả về nếu khớp ít nhất một trong hai. Loại trừ chính người gọi.
- Ký tự đặc biệt LIKE (`%`, `_`, `!`) được server escape literal — không bypass filter.
- **Không xếp hạng theo độ khớp**: kết quả luôn sắp theo `username` tăng dần rồi mới cắt 20. Khớp nguyên dấu KHÔNG được ưu tiên hơn khớp bỏ dấu.

Response 200:
```json
{
  "query": "an",
  "items": [
    { "id": "u_abc", "username": "an_nguyen", "displayName": "An Nguyễn" },
    { "id": "u_def", "username": "anna", "displayName": "Anna Smith" }
  ]
}
```

Sắp xếp `username ASC`, tối đa 20 item.

Lỗi: `400 VALIDATION_FAILED` (q thiếu / rỗng sau trim / > 64 ký tự), `401 UNAUTHENTICATED`.

---

## Quản trị nhân sự (chỉ ADMIN)

Mọi endpoint dưới đây yêu cầu người gọi có `users.role = ADMIN` **và** đang hoạt động. Quyền đọc từ DB theo từng request (không nhét vào JWT) nên thu quyền có hiệu lực ngay, không phải đợi access token 15 phút hết hạn.

Lỗi chung: `401 UNAUTHENTICATED` (thiếu token), `403 FORBIDDEN` (không phải admin, hoặc admin đã bị khoá).

### GET `/api/users?query={q}&status={ACTIVE|DEACTIVATED|ALL}&limit={n}&offset={n}`

Danh sách nhân sự, **phân trang ở server**.

| Tham số | Mặc định | Ghi chú |
|---------|----------|---------|
| `query` | rỗng | Khớp `username`, `displayName`, `department`, `jobTitle`, `workEmail`. Bỏ dấu hai chiều qua `search_normalize()` (V61); ký tự LIKE (`%`, `_`, `!`) được escape literal. |
| `status` | `ACTIVE` | Lọc theo trạng thái khoá. |
| `limit` | 30 | Kẹp về tối đa **100**. |
| `offset` | 0 | |

Response 200:
```json
{
  "items": [ { "id": "u_abc", "username": "alice", "displayName": "Alice", "role": "USER", "active": true } ],
  "total": 137,
  "offset": 0,
  "limit": 30,
  "hasMore": true
}
```

`total` là tổng số bản ghi khớp bộ lọc, không phải số item trong trang.

### POST `/api/users`

Tạo tài khoản. Body giống `/api/auth/register`. Tài khoản mới luôn có `role = USER` và đang hoạt động.

Lỗi: `409 CONFLICT` (username đã tồn tại), `403 LICENSE_USER_LIMIT_REACHED` (hết hạn mức license).

### PUT `/api/users/{userId}`

Cập nhật hồ sơ (`displayName`, `department`, `jobTitle`, `workEmail`) và tuỳ chọn `password`. `password` bỏ trống = giữ nguyên; nếu có thì phải ≥ 8 ký tự và mọi refresh token của người đó bị xoá.

### PUT `/api/users/{userId}/role`

Cấp hoặc thu quyền quản trị.

```json
{ "role": "ADMIN" }
```

Lỗi:
- `400 FORBIDDEN_SELF_ACTION` — admin tự thu quyền của chính mình. Chốt chặn này cũng chính là thứ bảo đảm hệ thống không bao giờ hết admin: người gọi luôn là admin đang hoạt động, và họ không được nhắm vào bản thân.
- `400 USER_DEACTIVATED` — cấp quyền cho tài khoản đang bị khoá; phải mở khoá trước.

### POST `/api/users/{userId}/reset-password` — đặt lại mật khẩu hộ

Dành cho nhân viên quên mật khẩu. Server sinh mật khẩu tạm (12 ký tự, bảng ký tự bỏ `0/O/1/l/I` cho dễ đọc qua điện thoại), lưu hash, xoá toàn bộ refresh token của người đó và bật cờ `must_change_password`.

Response 200:
```json
{ "userId": "u_abc", "username": "alice", "temporaryPassword": "Kt7m-2xQp-9RdW" }
```

`temporaryPassword` là lần **duy nhất** chuỗi này xuất hiện — server chỉ giữ hash. Gọi lại sẽ sinh mật khẩu khác.

Admin cũng có thể tự gõ mật khẩu qua `PUT /api/users/{userId}`; đường nào cũng bật cờ buộc đổi, vì mật khẩu admin biết thì không được phép sống lâu.

**Tài khoản LDAP (feature 041):** mọi đường đặt mật khẩu — `reset-password`, `PUT /api/users/{id}` có `password`, `reactivate` có `password`, và `PUT /api/auth/change-password` của chính chủ — trả `400 PASSWORD_MANAGED_BY_LDAP` và không ghi gì. Mở khoá không kèm mật khẩu vẫn được.

### Buộc đổi mật khẩu ở lần đăng nhập kế tiếp

Khi `users.must_change_password = true`:
- Access token phát ra mang claim `mcp: true`; `UserDto.mustChangePassword` cũng là `true` để client biết mà hiện màn đổi mật khẩu.
- `PasswordChangeEnforcementFilter` (Order 25) trả `403 PASSWORD_CHANGE_REQUIRED` cho **mọi** `/api/**`, chỉ chừa `/api/auth/**` và `/api/me` — vừa đủ để người dùng đổi mật khẩu, làm mới token hoặc đăng xuất.
- `PUT /api/auth/change-password` thành công sẽ tắt cờ và phát token mới không còn claim `mcp`.

Cờ đi theo token thay vì tra DB mỗi request; token sống tối đa 15 phút và mọi đường đổi mật khẩu đều phát lại token nên không có độ trễ đồng bộ.

#### Đặt lại mật khẩu thu hồi mọi phiên đang mở

Mọi đường đặt mật khẩu — admin đặt hộ (`POST /api/users/{id}/reset-password`, `PUT /api/users/{id}` có `password`, `POST /api/users/{id}/reactivate` có `password`) lẫn chính chủ đổi (`PUT /api/auth/change-password`) — đều gọi `SessionRevoker`:

1. đẩy mốc `users.sessions_valid_from` và ghi lý do vào `users.sessions_revoked_reason` (V68);
2. xoá refresh token;
3. gỡ mọi dòng `device_tokens` của người đó — máy đã bị đăng xuất không còn nhận push (nội dung tin nhắn trên màn khoá);
4. làm mới `AccountStatusCache`;
5. ngắt kết nối realtime (xem [centrifugo-integration.md](centrifugo-integration.md), mã 3014).

Máy vừa tự đổi mật khẩu nhận phiên mới trong phản hồi và tự đăng ký lại token push.

`AccountStatusEnforcementFilter` (Order 22) so `iat` của token với mốc đó và trả `403 SESSION_REVOKED` cho token phát trước mốc. Không có mốc này, "mọi thiết bị bị đăng xuất" là lời hứa suông: xoá refresh token không giết được access token đã phát, mà access token sống tới `APP_JWT_TTL_MINUTES` (cấu hình thật: 7 ngày).

Thân lỗi có thêm hai trường so với envelope chuẩn:

```json
{
  "error": "SESSION_REVOKED",
  "message": "Mật khẩu tài khoản vừa được đổi nên thiết bị này đã bị đăng xuất. Nếu không phải bạn đổi, hãy báo quản trị viên ngay.",
  "timestamp": "2026-09-24T07:32:05.120Z",
  "traceId": "…",
  "revocationReason": "PASSWORD_CHANGED",
  "revokedAt": "2026-09-24T07:32:00Z"
}
```

| `revocationReason` | Khi nào |
|---|---|
| `PASSWORD_CHANGED` | Chính chủ đổi mật khẩu (kể cả lần đổi bắt buộc sau khi admin đặt lại) |
| `PASSWORD_RESET` | Admin đặt lại / gõ mật khẩu mới khi sửa hoặc mở khoá tài khoản |
| `ACCOUNT_DEACTIVATED` | Token cũ còn sót sau khi tài khoản bị khoá rồi được mở lại |
| `DEVICE_LIMIT_REACHED` | Riêng phiên này bị đẩy ra vì tài khoản đăng nhập máy mới vượt `APP_JWT_MAX_DEVICES` (xem "Giới hạn số thiết bị đăng nhập cùng lúc") |
| `null` | Thu hồi trước V68 — chưa lưu lý do; hoặc phiên đã tự đăng xuất |

`revokedAt` là mốc giờ UTC, client tự đổi sang giờ máy — máy chủ không biết múi giờ người dùng nên không ghép giờ vào `message`.

`iat` của JWT chỉ có độ phân giải giây nên mốc được cắt xuống giây và so sánh là "trước hẳn" — nhờ vậy token phát lại ngay sau khi chính chủ đổi mật khẩu vẫn sống. Cái giá là khe hở đúng bằng phần lẻ của giây đó.

Client bắt `SESSION_REVOKED` ở `api_client.dart` → `SessionEndedGate` dọn phiên (gồm cả thông báo đang hiện trên máy), hiện tiêu đề theo `revocationReason` kèm giờ, và mời đăng nhập lại. Riêng máy **đang** đổi mật khẩu: request mang token cũ bị 403 trong lúc đổi sẽ chờ phiên mới về rồi gửi lại (`ApiClient.rotateCredentials`), không tự đăng xuất.

**Push cảnh báo bảo mật.** Với `PASSWORD_CHANGED` và `PASSWORD_RESET`, `SessionRevoker` xếp hàng tác vụ nền `SESSION_REVOCATION_ALERT` gửi push `type=security_alert` (data: `reason`) tới đúng các máy vừa bị gỡ — danh sách token được chụp lại **trước** khi xoá. Tác vụ chỉ chạy sau khi thao tác commit. Khoá tài khoản không gửi (cố ý im lặng). Chỉ Android/iOS nhận được; desktop/web biết qua màn "phiên đã kết thúc".

### GET `/api/users/{userId}/owned-rooms` — nhóm sẽ phải đổi trưởng (chỉ ADMIN)

Màn quản trị gọi **trước** khi mở hộp thoại khoá. Trả về mỗi nhóm người đó đang làm trưởng, kèm `candidates` (ứng viên nhận quyền, phó nhóm xếp trước) và `defaultSuccessorId` (gợi ý điền sẵn cho hộp thoại). `candidates` rỗng = nhóm chỉ còn mình họ, giữ nguyên trưởng nhóm.

`defaultSuccessorId` chỉ trỏ vào tài khoản **đang hoạt động**, và là `null` khi mọi ứng viên đều đã bị khoá. Lý do: hộp thoại gửi thẳng gợi ý này lên như một chỉ định tường minh, mà chỉ định vào tài khoản bị khoá thì bị từ chối — gợi ý một người như thế là đẩy admin vào lỗi 400 họ không gây ra. Nhóm không có gợi ý thì rơi về luật tự động, và luật ấy **vẫn** nhận người bị khoá: đó là lựa chọn tốt nhất còn lại của một nhóm không còn ai hoạt động.

Đây là **ngoại lệ có chủ đích** của luật "chỉ thành viên mới đọc được danh sách thành viên nhóm": không có nó thì admin phải chọn người kế nhiệm mà không nhìn thấy ai trong nhóm. Phạm vi cố ý hẹp — chỉ nhóm của đúng người sắp bị khoá, và chỉ tên + vai trò + trạng thái tài khoản.

### DELETE `/api/users/{userId}` — khoá tài khoản

Đặt `deactivated_at` rồi thu hồi mọi phiên qua `SessionRevoker` (mốc `sessions_valid_from`, xoá refresh token, gỡ máy nhận push, ngắt realtime bằng Centrifugo Server API `disconnect` mã 3014). **Không** xoá cứng (giữ toàn vẹn lịch sử tin nhắn — FK `messages.sender_id` là NO ACTION), **không** đụng tới mật khẩu hay tên hiển thị, nên thao tác đảo ngược được hoàn toàn. Idempotent.

Body **tuỳ chọn** để admin chỉ định người nhận quyền trưởng nhóm cho từng nhóm:
```json
{ "successorByRoomId": { "c_room1": "u_binh", "c_room2": "u_chi" } }
```
Nhóm vắng mặt trong map (hoặc không có body) thì hệ thống tự chọn theo luật mặc định, nên client cũ không truyền gì vẫn chạy như trước.

Chỉ định được kiểm **trước** khi đụng vào dữ liệu: sai một chỗ là cả thao tác dừng, không để lại tài khoản đã khoá với các nhóm chuyển quyền dở dang.

Lỗi: `400 FORBIDDEN_SELF_ACTION` (tự khoá chính mình), `400 INVALID_SUCCESSOR` (người được chọn không thuộc nhóm đó, **hoặc đang bị khoá tài khoản**), `400 INVALID_SUCCESSOR_ROOM` (nhóm đó người này không làm trưởng).

#### Tài khoản bị khoá bị chặn ở mọi endpoint

`AccountStatusEnforcementFilter` (Order 22) trả `403 ACCOUNT_DEACTIVATED` cho **mọi** `/api/**`, chỉ chừa `/api/auth/**` (để client đăng xuất sạch và để `/api/auth/refresh` trả mã lỗi của riêng nó).

Lớp này tồn tại vì access token là JWT tự chứng thực: nếu chỉ xoá refresh token thì thiết bị đang mở app vẫn gọi API bình thường tới hết `APP_JWT_TTL_MINUTES` (cấu hình thật là 7 ngày). Trạng thái đọc qua `AccountStatusCache` — cache `APP_ACCOUNT_STATUS_CACHE_TTL_SECONDS` giây (mặc định 30) để không thành một truy vấn DB mỗi request; instance thực hiện thao tác khoá tự xoá cache nên có hiệu lực ngay, TTL chỉ là độ trễ tối đa cho các instance khác.

Client bắt mã này ở `api_client.dart` → `SessionEndedGate` dọn phiên và đưa về màn đăng nhập.

#### Tài khoản bị khoá ảnh hưởng gì tới người khác

Khoá không đụng vào dữ liệu của ai: hội thoại cũ, tin nhắn, thành viên nhóm giữ nguyên. Năm thay đổi có thể quan sát được từ phía người khác:

| Mặt | Khi bị khoá | Khi mở khoá |
|-----|-------------|-------------|
| Thông báo đẩy | `PushNotificationService` bỏ mọi push tới họ (kể cả push cuộc gọi) | Chạy lại ngay, không cần đăng ký token mới |
| Tìm kiếm người dùng | `GET /api/users/search` và danh sách gợi ý bỏ qua họ | Hiện lại ngay |
| Nhắn tin cho họ | `POST /api/chat/dm/{peerId}/messages` → `403 PEER_DEACTIVATED`; `peer.active = false` trong `/info` để client khoá ô soạn | Gửi lại được ngay |
| Trưởng nhóm | Quyền chuyển cho **người admin chỉ định**; không chỉ định thì phó nhóm vào sớm nhất (không có thì thành viên vào sớm nhất). Người bị khoá **mất sạch quyền quản trị**, ở lại nhóm như thành viên thường | **Không** lấy lại quyền trưởng nhóm, và cũng **không** lấy lại quyền phó nhóm — phải được trưởng nhóm mới trao |
| Danh sách thành viên nhóm | `GET /api/rooms/{id}/members` và `topMembers` trong `/info` trả `active = false`; client hiện nhãn "Đã khoá" thay cho chức danh | Nhãn biến mất ngay |

##### Báo cho người liên quan — im lặng, chỉ để giao diện đúng

`AccountStatusChangePropagator` publish `user.account_status` (`{userId, active, at}`) lên kênh cá nhân `system:<receiverId>` của **mọi người có hội thoại chung**, khi khoá lẫn khi mở khoá. Chính người bị khoá không nhận: kết nối realtime của họ vừa bị ngắt ở bước trước.

Cố ý **không** push và **không** sinh tin nhắn hệ thống: ai bị khoá là chuyện nhân sự, chỉ nên lộ ra đúng chỗ người dùng cần biết để khỏi thao tác vô ích, chứ không đọng lại thành một dòng thông báo trong lịch sử mọi nhóm.

Client (`global_chat_listener`) nạp lại `conversationInfoProvider` + `roomMembersProvider`; màn chat đang mở khoá ô soạn tin ngay tại chỗ thay vì đợi người dùng bấm gửi rồi mới báo `403 PEER_DEACTIVATED`.

Bốn mặt *Thông báo đẩy*, *Tìm kiếm người dùng*, *Nhắn tin cho họ* và *Danh sách thành viên nhóm* đọc thẳng cột `deactivated_at` nên tự đảo ngược khi mở khoá. **Trưởng nhóm** là mặt DUY NHẤT không đảo ngược (xem `RoomOwnershipReassigner`); hộp thoại xác nhận trong màn quản trị nói rõ trước khi admin bấm.

### POST `/api/users/{userId}/reactivate` — mở khoá tài khoản

Body tuỳ chọn:
```json
{ "password": "matkhaumoi123" }
```

Xoá `deactivated_at`; người dùng đăng nhập lại được bằng **mật khẩu cũ**. Chỉ cần đặt lại mật khẩu với những tài khoản bị khoá theo cơ chế cũ (trước V62), khi đó mật khẩu đã bị ghi đè bằng chuỗi ngẫu nhiên. Idempotent.

Lỗi: `400 VALIDATION_FAILED` (mật khẩu mới < 8 ký tự).

---

### GET `/api/conversations`

**Cần header `Authorization`.** Danh sách DM gần đây của user hiện tại.

Response 200:
```json
{
  "items": [
    {
      "conversationId": "c_001",
      "peer": {
        "id": "u_bob", "username": "bob", "displayName": "Bob Trần",
        "avatar": { "smallUrl": "…/64.jpg", "mediumUrl": "…/128.jpg", "largeUrl": "…/256.jpg", "xlargeUrl": "…/512.jpg" }
      },
      "avatar": { "smallUrl": "…/64.jpg", "mediumUrl": "…/128.jpg", "largeUrl": "…/256.jpg", "xlargeUrl": "…/512.jpg" },
      "lastMessage": {
        "id": "m_999",
        "text": "okie nhé",
        "contentType": "text",
        "ts": 1747400000000,
        "senderIsMe": true,
        "recalled": false
      }
    }
  ]
}
```

- Sắp xếp theo `lastMessage.ts` giảm dần.
- Với DM, ảnh đại diện của đối phương xuất hiện ở **cả hai** chỗ: `avatar` cấp hội thoại (dùng cho danh sách chat) và `peer.avatar` (dùng cho các màn chỉ cầm peer: thêm thành viên vào nhóm, tạo nhóm, chuyển tiếp, lọc người gửi). `null` khi người đó chưa đặt ảnh. Với ROOM, `peer` là `null` còn `avatar` là ảnh nhóm.
- Hội thoại chưa có tin nhắn (hoặc tất cả tin đã bị soft-delete) **không xuất hiện**.
- `lastMessage.text` cắt tối đa 200 ký tự ở phía server.
- `lastMessage.contentType` là loại tin cuối (`text` | `image` | `video` | `file` | `audio` | `sticker` | `contact` | `location` | `poll` | `appointment`). Với tin không có phần text (sticker, danh thiếp, bình chọn…) server trả `text` rỗng và client dựng nhãn preview (vd `[Sticker]`) từ `contentType`.
- `senderIsMe = true` khi tin nhắn cuối do chính người gọi gửi (UI hiển thị tiền tố "Bạn: ").
- `lastMessage.recalled = true` khi tin cuối đã bị thu hồi. Client PHẢI ưu tiên cờ này trước `contentType`: tin thu hồi bị wipe `text` nhưng vẫn giữ loại gốc, nhìn mỗi `contentType` sẽ dựng nhãn `[Hình ảnh]` cho một tin không còn nội dung.
- Tin đã thu hồi và tin caller đã "xoá ở phía tôi" **không** tính vào `unreadCount`.
- Không có pagination ở scope này (giả định < 50 cuộc DM/user); hard cap 200 phía server để phòng trường hợp vượt giả định.

Lỗi: `401 UNAUTHENTICATED`.

### GET `/api/search?q={query}&scope={all|contacts|messages}&senderId={id}&from={ms}&to={ms}`

**Cần header `Authorization`.** Global search Zalo-style: trộn liên hệ + tin nhắn trong 1 response.

| Field | Rule |
|-------|------|
| `q` | bắt buộc, 1–64 ký tự (sau trim) |
| `scope` | optional, default `all`. Giá trị: `all` / `contacts` / `messages`. Giá trị không hợp lệ fallback `all`. |
| `senderId` | optional, chỉ áp dụng cho `scope=messages`. Lọc tin do `userId` này gửi. |
| `from` | optional, epoch milliseconds. Lọc tin có `created_at >= from`. Nếu < 0 hoặc 0 → bỏ qua. |
| `to` | optional, epoch milliseconds. Lọc tin có `created_at < to`. Nếu cả `from` và `to` set thì phải `from < to`. |

Cơ chế khớp:
- **Contacts** dùng cùng quy ước với `/api/users/search` (prefix username + substring displayName).
- **Messages** dùng substring trên `messages.text`. Chỉ duyệt DM và nhóm mà người gọi là thành viên. Bỏ qua tin đã soft-delete (`deleted_at`), tin đã recall (`recalled_at`), tin đã ẩn-với-tôi (`user_message_hidden`), và mọi tin nằm ngoài phần lịch sử người gọi còn được thấy: tin trước mốc "xoá lịch sử phía tôi" (`history_cleared_at`), và — ở nhóm tắt cờ cho thành viên mới đọc lịch sử cũ (029) — tin trước lúc người gọi vào nhóm. Tab Tệp (`scope=files`) theo cùng luật.
- **Groups** dùng substring trên tên nhóm.
- Cả ba nhóm đều **bỏ qua hoa/thường và bỏ qua dấu** (V61) — cùng cơ chế với `/api/users/search`. Tìm tin nhắn trong một hội thoại (`/api/chat/dm/{peerId}/search`) cũng vậy.
- Ký tự `%`, `_`, `!` trong `q` luôn được hiểu theo nghĩa đen (không phải ký tự đại diện).
- Tin nhắn/tệp được tìm bằng cách duyệt từng hội thoại của người gọi từ tin mới nhất lùi về và dừng khi đủ số kết quả, nên chi phí phụ thuộc dữ liệu của chính người gọi chứ không phải cả hệ thống; từ khoá 1–2 ký tự dùng được như từ khoá dài.

Giới hạn theo scope:
- `scope=all`: tối đa **5** contact + **5** tin nhắn (preview cho tab "Tất cả").
- `scope=contacts` / `scope=messages`: tối đa **50** kết quả ở nhóm tương ứng; nhóm còn lại trả mảng rỗng.

Response 200 (ví dụ scope=all):
```json
{
  "query": "dân",
  "contacts": [
    {
      "id": "u_khang", "username": "khangdan", "displayName": "Khang Dân",
      "avatar": { "smallUrl": "…/64.jpg", "mediumUrl": "…/128.jpg", "largeUrl": "…/256.jpg", "xlargeUrl": "…/512.jpg" }
    }
  ],
  "messages": [
    {
      "messageId": "m_42",
      "conversationId": "c_001",
      "peer": {
        "id": "u_khang", "username": "khangdan", "displayName": "Khang Dân",
        "avatar": { "smallUrl": "…/64.jpg", "mediumUrl": "…/128.jpg", "largeUrl": "…/256.jpg", "xlargeUrl": "…/512.jpg" }
      },
      "senderId": "u_me",
      "senderDisplayName": "Phiên",
      "senderIsMe": true,
      "snippet": "Nãy xem rồi mà quên ko nhắn lại",
      "ts": 1747400000000
    }
  ]
}
```

- `snippet` cắt tối đa 200 ký tự ở server.
- `avatar` (cả ở `contacts[]` và `messages[].peer`) là `null` khi người đó chưa đặt ảnh đại diện — client tự render chữ cái đầu.
- `senderIsMe = true` khi tin do người gọi gửi (UI hiển thị tiền tố "Bạn: ").
- Tin nhắn order theo `created_at` giảm dần.

Lỗi: `400 VALIDATION_FAILED` (q thiếu / rỗng sau trim / > 64 ký tự), `401 UNAUTHENTICATED`.

---

## Message Actions (feature 003)

Mở rộng UX hành động trên từng tin nhắn DM theo style Zalo: Reply có quote, Recall không giới hạn thời gian, Forward multi-recipient, Bookmark cá nhân, Delete-for-me persist. Mọi endpoint dưới đây yêu cầu `Authorization: Bearer <JWT>`.

OpenAPI đầy đủ: [`specs/003-message-actions/contracts/message-actions-api.yaml`](../specs/003-message-actions/contracts/message-actions-api.yaml).

### POST `/api/chat/dm/{peerId}/messages` (mở rộng — Reply)

Endpoint send hiện hữu nhận thêm field optional `replyToMessageId`:

```json
{ "text": "đồng ý", "clientMessageId": "c_3", "replyToMessageId": "m_42" }
```

Response `MessagePayload` bổ sung 4 field: `isRecalled`, `isForwarded`, `isBookmarked`, `replyTo` (snapshot tin gốc — `null` khi không reply).

**Lỗi**:
- `409 REPLY_TO_RECALLED` — tin gốc đã bị thu hồi.
- `404 NOT_FOUND` — tin gốc không thuộc DM giữa caller và peer.

### POST `/api/chat/messages/{messageId}/recall`

Thu hồi tin của chính mình, trong **DM lẫn nhóm**. **Không có body**. Chỉ trong vòng 24 giờ kể từ lúc gửi (`app.message-actions.recall.recall-window-hours`). Idempotent, kể cả hai lượt thu hồi cùng lúc: chỉ một lượt phát sự kiện.

Response:
```json
{ "messageId": "m_42", "recalledAt": 1779006217698 }
```

Side-effect server-side: cascade xoá reactions, auto-unpin nếu đang ghim + log pin event, publish `message.recalled` qua Centrifugo trên kênh của hội thoại — `chat:dm:<dmKey>` với DM, `chat:room:<roomId>` với nhóm. Bookmark giữ nguyên.

Nội dung bị xoá khỏi DB chứ không chỉ bị giấu ở API: `text`, link, metadata (chỉ giữ tham chiếu tệp để job dọn), trích đoạn trong các tin trả lời (`replyTo.snippet` = null, `replyTo.isRecalled` = true) và trích đoạn trong lịch sử ghim (`messagePreview` = "" — client hiện nhãn dự phòng). Dòng "Tin nhắn đã được thu hồi" ở lại lịch sử vĩnh viễn; tệp đính kèm bị xoá khỏi storage sau 30 ngày.

Không thu hồi được: `content_type` ∈ {`system`, `call`, `poll`, `appointment`} — tin hệ thống và lịch sử cuộc gọi do server sinh, bình chọn và nhắc hẹn còn dữ liệu con của người khác (phiếu bầu, lời nhắc).

**Lỗi**:
- `403 RECALL_FORBIDDEN` — caller không phải sender.
- `403 NOT_A_MEMBER` — tin thuộc nhóm mà caller đã rời.
- `404 NOT_FOUND` — tin không tồn tại, không thuộc hội thoại của caller, hoặc nhóm đã giải tán.
- `409 RECALL_NOT_ALLOWED` — loại tin không cho thu hồi (xem trên).
- `409 RECALL_WINDOW_EXPIRED` — tin gửi quá 24 giờ.

### POST `/api/chat/messages/recall/batch`

Thu hồi nhiều tin cùng lúc (multi-select). Body:
```json
{ "messageIds": ["m_42", "m_43", "m_44"] }
```

Response — trả về từng tin đã thu hồi (giữ thứ tự input):
```json
{ "recalled": [ { "messageId": "m_42", "recalledAt": 1779006217698 }, ... ] }
```

Atomic + idempotent: validate TRƯỚC khi ghi — nếu bất kỳ tin nào không phải của caller (`403 RECALL_FORBIDDEN`), không tồn tại (`404 NOT_FOUND`) hoặc thuộc loại không thu hồi được (`409 RECALL_NOT_ALLOWED`) thì **cả batch fail, không tin nào bị thu hồi**. Tin đã recall trước đó giữ nguyên `recalledAt`, không publish lại. Mỗi tin mới thu hồi có cùng side-effect như recall đơn (cascade reactions, auto-unpin, publish `message.recalled`). Batch được phép trộn tin DM và tin nhóm — mỗi tin publish lên đúng kênh hội thoại của nó.

**Lỗi**:
- `400 VALIDATION_FAILED` — `messageIds` rỗng.
- `400 BATCH_TOO_LARGE` — vượt `app.message-actions.recall.max-per-batch` (mặc định 50).
- `403 RECALL_FORBIDDEN` — có tin không phải của caller.
- `403 NOT_A_MEMBER` — có tin thuộc nhóm caller đã rời.
- `404 NOT_FOUND` — có tin không tồn tại (hoặc nhóm đã giải tán).
- `409 RECALL_NOT_ALLOWED` — có tin thuộc loại không cho thu hồi.

### POST `/api/chat/messages/forward`

Chuyển tiếp N tin tới M người nhận trong 1 batch atomic, idempotent theo `clientBatchId`.

```json
{
  "messageIds": ["m_42", "m_43"],
  "recipientUserIds": ["u_carol", "u_dave"],
  "recipientRoomIds": ["c_room_1"],
  "clientBatchId": "fwd-2026-05-17-001",
  "includeCaption": true
}
```

Người nhận là DM (`recipientUserIds`) và/hoặc nhóm (`recipientRoomIds`) — cần ít nhất một, caller phải là thành viên của mọi nhóm đích. Limit: `messageIds` ≤ 20, tổng người nhận ≤ 10. Tin mới có flag `isForwarded=true` → UI render nhãn "Đã chuyển tiếp".

`includeCaption` (tuỳ chọn, mặc định `true`) — công tắc "Đính kèm mô tả": `false` thì tin có tệp đính kèm (ảnh/video/tệp) chỉ gửi tệp, bỏ chữ đi kèm cùng định dạng và thẻ link của chữ đó. Tin chỉ có chữ không bị ảnh hưởng. App bản cũ không gửi field này nên vẫn chuyển tiếp kèm chữ như trước.

**Theo loại nội dung**:
- **Nhắc hẹn (`appointment`) không chuyển tiếp được** → `400 FORWARD_NOT_SUPPORTED`; nhắc hẹn gắn với hội thoại tạo ra nó (người được giao, lịch nhắc, quyền sửa/huỷ).
- **Bình chọn (`poll`)**: tin mới giữ nguyên `pollId` của bản gốc — chia sẻ là **tham chiếu**, không nhân bản bình chọn. Bỏ phiếu / đóng vẫn xét theo hội thoại gốc (`PollService` kiểm membership) nên người ngoài chỉ xem được, và bình chọn không xuất hiện trong tab "Bình chọn" của hội thoại đích. Trên tin đã chuyển tiếp, `poll.options[].voterIds` trả về **rỗng** (giữ `voteCount` và `totalVoters`) để không lộ thành viên hội thoại gốc.
- Ảnh/file, sticker, danh thiếp, link preview: copy đủ field như trước.

Response:
```json
{
  "batchId": "fb_xxx",
  "created": [
    { "messageId": "m_new_1", "recipientUserId": "u_carol", "conversationId": "c_x", "forwardedFromMessageId": "m_42" }
  ]
}
```

**Lỗi**:
- `400 BATCH_TOO_LARGE` — vượt giới hạn.
- `400 SELF_FORWARD_NOT_ALLOWED` — recipient trùng caller.
- `400 RECIPIENT_NOT_FOUND` — ≥ 1 recipient không tồn tại; atomic → 0 tin được tạo.
- `400 RECIPIENT_ROOM_NOT_FOUND` — ≥ 1 nhóm đích không tồn tại / đã giải tán.
- `400 NO_RECIPIENTS` — không chọn người nhận nào.
- `400 FORWARD_NOT_SUPPORTED` — ≥ 1 tin nguồn thuộc loại không chuyển tiếp được (nhắc hẹn); atomic → 0 tin được tạo.
- `403 NOT_A_MEMBER` — caller không thuộc nhóm đích.
- `403 PERMISSION_DENIED` — ≥ 1 nhóm đích đang khoá gửi tin và caller không phải quản trị viên (Feature 029 FR-013 — cùng cổng với gửi tin thường); atomic → 0 tin được tạo.
- `409 MESSAGE_RECALLED` — ≥ 1 tin nguồn đã bị thu hồi.
- `404 NOT_FOUND` — ≥ 1 tin nguồn không thuộc hội thoại caller đang là thành viên, **hoặc** nằm ngoài phần lịch sử caller được xem: trước `history_cleared_at` của chính caller, hay trước mốc tham gia khi nhóm tắt "cho thành viên mới đọc tin cũ" (Feature 029 FR-018). Các trường hợp cố ý trả cùng lỗi để id đoán mò không xác nhận được gì.

### PUT `/api/chat/messages/{messageId}/bookmark`

Đánh dấu / bỏ đánh dấu tin cá nhân ("Tin nhắn quan trọng"). Idempotent.

```json
{ "bookmarked": true }
```

Response: `{ "messageId": "m_42", "bookmarked": true, "bookmarkedAt": 1779006217698 }`. Khi `bookmarked=false`, `bookmarkedAt` là `null`.

**Lỗi**:
- `409 BOOKMARK_LIMIT_REACHED` — caller đã có ≥ 1000 bookmark.
- `404 NOT_FOUND` — tin ngoài hội thoại của caller, **hoặc** tin gửi trước lúc caller vào nhóm
  khi nhóm tắt "cho thành viên mới xem lịch sử" (SEC-21). Bỏ bookmark thì luôn làm được.

### GET `/api/me/bookmarks?limit=30&before={ts}`

Liệt kê bookmark cá nhân, sort `bookmarkedAt` desc, cursor pagination (`before` = bookmarkedAt ms, exclusive).

Response:
```json
{
  "items": [
    {
      "message": { "id": "m_42", "from": "u_bob", "text": "địa chỉ shop X", "ts": 1779000000000, "isBookmarked": true, "isRecalled": false, "...": "..." },
      "originDm": {
        "conversationId": "c_alice_bob",
        "peer": { "id": "u_bob", "username": "bob", "displayName": "Bob Nguyễn" }
      },
      "bookmarkedAt": 1779006217698
    }
  ],
  "nextBefore": 1778999000000,
  "hasMore": false
}
```

Bookmark tin đã recall → entry vẫn trả về với `message.text=null` + `isRecalled=true` để FE hiển thị placeholder.

Bookmark của tin caller đã "xoá ở phía tôi" **không** xuất hiện trong danh sách và **không** tính vào hạn mức 1000 — nhưng row vẫn được giữ, nên hoàn tác xoá sẽ trả lại đúng dấu đánh dấu cũ.

Tương tự, bookmark của tin có `created_at <= history_cleared_at` của **chính caller** trong hội thoại đó (đã "Xoá lịch sử trò chuyện" hoặc "Xoá hội thoại") cũng không xuất hiện và không tính hạn mức: lịch sử đã ẩn tin nên mở ra sẽ không tìm thấy. Mốc là của riêng từng người — đối phương xoá lịch sử không ảnh hưởng danh sách của caller. Row vẫn được giữ.

Bookmark trỏ tin **không còn tồn tại** (đã purge / rơi khỏi partition cũ) bị **xoá luôn** ngay tại lượt list này: V27 đã bỏ FK `message_bookmarks → messages` nên không còn `ON DELETE CASCADE` dọn hộ, để lại thì entry vừa không mở được vừa ăn hạn mức 1000. Vì vậy một trang có thể trả ít hơn `limit` phần tử.

### POST `/api/chat/messages/{messageId}/hide-for-me`

Ẩn 1 tin ở phía caller (delete-for-me persist), dùng được ở cả DM và nhóm. Idempotent.

Người khác trong hội thoại **không** nhận được gì. Riêng các thiết bị khác của chính caller nhận `message.hidden` qua kênh cá nhân `system:<callerId>` để ẩn theo ngay.

Bookmark của tin đó thôi hiện trong danh sách nhưng **không bị xoá** — xem endpoint hoàn tác bên dưới.

Response: `204 No Content`.

**Lỗi**: `404 NOT_FOUND` (tin ngoài hội thoại của caller).

### POST `/api/chat/messages/hide-for-me/batch`

Ẩn ≤ 50 tin atomic.

```json
{ "messageIds": ["m_1", "m_2", "m_3"] }
```

Response: `{ "hiddenCount": 3 }` (chỉ đếm row mới insert; idempotent với tin đã hide trước đó).

**Lỗi**:
- `400 BATCH_TOO_LARGE` — > 50 tin.
- `404 NOT_FOUND` — ≥ 1 tin ngoài hội thoại caller; atomic → 0 row được insert.

### DELETE `/api/chat/messages/{messageId}/hide-for-me`

Hoàn tác "xoá ở phía tôi" cho 1 tin (nút **Hoàn tác** trên toast). Tin quay lại lịch sử của caller và dấu đánh dấu cũ hiện lại. Idempotent: tin chưa từng ẩn → vẫn `204`.

Không phục hồi tin đã bị người gửi thu hồi hay đã xoá cứng — những tin đó nằm ngoài lịch sử vì lý do khác.

Response: `204 No Content`. Publish `message.unhidden` lên `system:<callerId>`.

**Lỗi**: `404 NOT_FOUND` (tin ngoài hội thoại của caller).

### POST `/api/chat/messages/hide-for-me/undo`

Hoàn tác hàng loạt, cùng ràng buộc với batch ẩn.

```json
{ "messageIds": ["m_1", "m_2"] }
```

Response: `{ "restoredCount": 2 }` (chỉ đếm tin thực sự đang ẩn trước đó).

### Realtime events qua kênh cá nhân `system:<userId>`

Chỉ các thiết bị của chính người thao tác nhận được — dùng để đồng bộ đa thiết bị mà không lộ gì cho người khác trong hội thoại.

| `type` | Payload | Phát khi |
|---|---|---|
| `message.hidden` | `{conversationId, messageIds, at}` | Ẩn tin ở phía tôi (single/batch) |
| `message.unhidden` | `{conversationId, messageIds, at}` | Hoàn tác ẩn |
| `conversation.history_cleared` | `{conversationId, at}` | Xoá lịch sử hội thoại ở phía tôi |

### Realtime events mới qua kênh `chat:dm:<dmKey>` (nhóm: `chat:room:<roomId>`)

| `type` | Payload | Phát khi |
|---|---|---|
| `message.recalled` | `{messageId, recalledAt}` | RecallService recall (DM và nhóm) |
| `pin` (action=unpinned, reason=recall) | shape pin event hiện hữu | RecallService auto-unpin (DM và nhóm) |
| `message` (mở rộng) | `MessagePayload` với `isForwarded=true` | ForwardService publish ở DM đích |

Hide-for-me **không** publish realtime (caller-only).

---

## Trạng thái đã đọc / chưa đọc (per-user)

Trạng thái đọc lưu trên `conversation_members` của caller (`last_read_at` + `last_read_message_id`). Unread count = số tin của người khác có `created_at > last_read_at`. Tất cả endpoint dưới đây **chỉ** tác động tới caller.

### POST `/api/conversations/{conversationId}/read`

Đánh dấu đã đọc tới một tin (query param `messageId`, mặc định = tin mới nhất). Chỉ tiến mốc đọc, không lùi. Với DM và nhóm nhỏ, phát read-receipt realtime cho các thành viên khác; **nhóm lớn** (> `app.read-receipts.max-group-members`, mặc định 50) vẫn cập nhật mốc đọc của caller nhưng **không** phát receipt để tránh fan-out.

```http
POST /api/conversations/c_abc123/read?messageId=m_xyz
Authorization: Bearer <jwt>
```

### POST `/api/conversations/read-all`

Đánh dấu đã đọc **toàn bộ** hội thoại của caller. Phát `read_all_sync` lên kênh `system:<userId>` để đồng bộ đa thiết bị.

### POST `/api/conversations/{conversationId}/unread`

Đánh dấu hội thoại là **chưa đọc** (tham chiếu Zalo "Mark as unread"): lùi mốc đọc của caller về ngay trước tin đến mới nhất → hội thoại hiện lại đúng 1 tin chưa đọc, giữ được sau khi reload. Nếu không có tin đến nào (hội thoại rỗng hoặc chỉ có tin của chính caller) → **no-op**. Không phát read-receipt.

```http
POST /api/conversations/c_abc123/unread
Authorization: Bearer <jwt>
```

Body: rỗng. Response: **200 OK** (không body).

**Lỗi** (chung cho `/read` và `/unread`):
- `401 UNAUTHENTICATED` — thiếu / sai token.
- `403 FORBIDDEN` — caller không phải thành viên hội thoại.
- `404 NOT_FOUND` — hội thoại không tồn tại.

### GET `/api/conversations/unread-sync`

Trả map `conversationId → unread count` cho mọi hội thoại của caller. Dùng để đồng bộ badge sau khi kết nối lại, và để client **gỡ nốt thông báo cục bộ** của hội thoại đã đọc ở thiết bị khác (xem dưới).

### Ảnh đại diện trên push tin nhắn (feature 032)

`MessagePushHandler` đính thêm field `avatarUrl` vào `data` của push loại `message` (DM và nhóm) — URL bản **64px** (`AvatarDto.smallUrl`) của **người gửi tin nhắn cụ thể**, kể cả trong hội thoại nhóm (không phải avatar của nhóm). Vắng mặt (không có field) khi người gửi chưa có avatar.

URL này trỏ tới bucket MinIO **public-read** (`app.avatar.public-base-url`), không cần token để tải — client (Android background isolate, iOS Notification Service Extension, macOS/Windows) tải trực tiếp bằng HTTP thường.

Khi `data` có `avatarUrl`, `PushNotificationService` bật thêm `aps.mutable-content = 1` để iOS chạy Notification Service Extension (đính `UNNotificationAttachment`) trước khi hiển thị — xem `PushNotificationService.shouldSetMutableContent`.

Ảnh lỗi/timeout ở phía client **không được** làm mất hoặc trễ thông báo — chỉ rơi về ảnh mặc định (FR-006/FR-007, xem `specs/032-notification-avatar/`).

**Desktop (macOS/Windows) không đi qua FCM** — không có push nền, thông báo hệ thống do client tự vẽ từ sự kiện realtime. Vì vậy payload realtime tin nhắn **nhóm** mang thêm field `senderAvatar` (`AvatarDto` đủ 4 size) của người gửi, đi cặp với `senderName` vốn đã có và vì cùng một lý do: lúc thông báo nổi lên client thường không mở nhóm đó nên chưa có danh sách thành viên trong bộ nhớ, mà chờ tải thì thông báo sẽ trễ. Vắng mặt với DM (client đã biết avatar peer) và khi người gửi chưa đặt avatar.

### Đồng bộ trạng thái đọc sang thiết bị khác (silent push)

`ReadSyncPushHandler` tiêu thụ hai sự kiện outbox và gửi FCM **không hiển thị** tới mọi thiết bị của chính người đọc:

| Sự kiện outbox | Push `type` | Tác dụng ở client |
|---|---|---|
| `message.read` | `read` | Gỡ thông báo của `data.chatId`, dời mốc đọc |
| `read_all_sync` | `read_all` | Gỡ toàn bộ thông báo, reset badge |

**Bất biến `data.chatId`** — cùng quy ước với push tin nhắn (`MessagePushHandler`): **DM → id người đối diện**, **nhóm → `conversationId`**. Client vẽ local notification với id dẫn xuất từ `chatId` và gỡ cũng bằng `chatId`, nên hai phía lệch nhau là thông báo không bao giờ được dọn. `conversationId` vẫn được gửi kèm như một field riêng.

Đặc tính chuyển phát của push đồng bộ (khác push hiển thị): APNs `content-available` để iOS đánh thức app ở nền, `apns-priority: 5` / Android priority `NORMAL`, TTL 10 phút, và gộp theo `collapse key = "<type>:<chatId>"`.

Silent push là **best-effort** (máy offline, FCM gộp/bỏ push, iOS không đánh thức). Nguồn chân lý là bước đối chiếu `GET /api/conversations/unread-sync` mà client chạy mỗi lần app resume / có mạng lại: hội thoại nào về `unread = 0` thì thông báo cục bộ của nó bị gỡ. Vì có bước này nên việc gộp push ở trên là an toàn — bỏ bước đối chiếu thì phải bỏ luôn collapse key.

### Số tin chưa đọc trên icon app (badge)

Mọi push gửi theo người (`message`, `appointment`, `read`, `read_all`, …) mang số tin chưa đọc của người nhận tại thời điểm gửi. Push theo thiết bị (`sendDeviceBroadcast`, vd báo có bản mới) không mang các số này.

| Trường | Ý nghĩa | Ai dùng |
|---|---|---|
| `aps.badge` | Tổng tin chưa đọc | iOS tự đặt lên icon khi app ở nền |
| `data.badge` | Tổng tin chưa đọc (cùng giá trị) | Android, launcher nhận số trực tiếp (Samsung…): isolate nền của app đọc rồi tự đặt, vì Android không có khái niệm tương đương `aps.badge` |
| `data.conversationUnread` | Tin chưa đọc của riêng hội thoại mà push nói tới | Android, launcher suy số từ thông báo (Oppo, Xiaomi, Samsung ở chế độ số…): gắn vào thông báo của hội thoại đó (`setNumber`); launcher cộng số trên từng thông báo để ra số trên icon. Client chỉ dùng cho push `message` |

`data.conversationUnread` chỉ có khi `data` mang `conversationId` (push tin nhắn có từ khi hội thoại có bản ghi; push `read`; push cuộc gọi) **và** số đó lớn hơn 0 **và** hội thoại không đang tắt thông báo. Vắng mặt thì client để thông báo tự tính là một mục. Lưu ý `data.chatId` của DM là id người đối diện chứ không phải id hội thoại, nên push tin nhắn mang thêm `data.conversationId`.

Luật đếm (`ConversationSummaryRepository.unreadBadgeCountsFor`, một truy vấn trả cả hai số): mỗi hội thoại cap ở 100, **bỏ hội thoại đang tắt thông báo** (`muted_until` còn ở tương lai). Luật này phải khớp với tổng mà client tự tính lúc app đang mở (`totalUnreadCountProvider`) — lúc đó client tự đặt số, không chờ push. Chi tiết phía client: [dev-guide.md](dev-guide.md#số-tin-chưa-đọc-trên-icon-app-badge).

---

## Cài đặt thông báo (per-user)

Ba công tắc ở màn Cài đặt (hiển thị thông báo / xem trước nội dung / phát âm thanh) lưu **theo tài khoản** ở server (bảng `user_notification_settings`, V49) — không chỉ trong `SharedPreferences` của từng máy — để push nền (app đóng/bị kill) cũng tôn trọng đúng lựa chọn, và đổi ở máy này thì máy khác thấy đúng khi mở app.

### GET `/api/me/notification-settings`

```http
GET /api/me/notification-settings
Authorization: Bearer <jwt>
```

```json
{ "showNotifications": true, "previewMessage": true, "playSound": true }
```

Chưa từng đổi cài đặt (chưa có dòng trong DB) → trả mặc định bật cả ba.

### PUT `/api/me/notification-settings`

Ghi đè toàn bộ ba công tắc (không phải PATCH — thiếu field là lỗi 400, không phải "giữ nguyên"). Idempotent.

```http
PUT /api/me/notification-settings
Authorization: Bearer <jwt>
Content-Type: application/json

{ "showNotifications": true, "previewMessage": false, "playSound": true }
```

Response: giống body `GET`. **Lỗi**: `401 UNAUTHENTICATED`, `400 VALIDATION_FAILED` (thiếu field).

### Tác động tới push (`PushNotificationService`)

Chỉ loại push **whitelist** trong `HIDDEN_BODY_BY_TYPE` (`message`, `appointment`) chịu chi phối — push cuộc gọi (`call.*`) và push đồng bộ đọc (`read`, `read_all`) luôn được gửi bất kể cài đặt, để không nhỡ cuộc gọi hay tồn đọng badge:

| Cài đặt | `showNotifications=false` | `previewMessage=false` | `playSound=false` |
|---|---|---|---|
| Tác động | Bỏ hẳn push (không gửi tới FCM) | Nội dung push thay bằng nhãn chung ("Tin nhắn mới", "Bạn có một nhắc hẹn"), title vẫn giữ | Push vẫn gửi nhưng không có âm thanh (Android: kèm `data.silent=true` để app tự chọn kênh im lặng; iOS: bỏ `aps.sound`) |

---

## Xóa lịch sử trò chuyện (per-user, tham chiếu Zalo)

### POST `/api/conversations/{conversationId}/clear-history`

Xóa lịch sử một hội thoại (DM hoặc room) **chỉ ở phía caller**. Đối phương/thành viên khác **không** bị ảnh hưởng; tin nhắn **không** bị xóa vật lý.

Cơ chế: đặt mốc `history_cleared_at = now()` trên `conversation_members` của caller. Mọi query lịch sử + preview danh sách + unread count chỉ tính tin có `created_at > history_cleared_at`. Tin nhắn gửi/nhận **sau** thời điểm xóa vẫn hiển thị bình thường (đúng hành vi Zalo). Idempotent — gọi lại chỉ dời mốc tới hiện tại.

```http
POST /api/conversations/c_abc123/clear-history
Authorization: Bearer <jwt>
```

Body: rỗng. Response: **200 OK** (không body).

**Lỗi**:
- `401 UNAUTHENTICATED` — thiếu / sai token.
- `403 FORBIDDEN` — caller không phải thành viên hội thoại.
- `404 NOT_FOUND` — hội thoại không tồn tại.

### DELETE `/api/conversations/{conversationId}`

Xóa hội thoại khỏi danh sách **chỉ ở phía caller** (tham chiếu Zalo — nút `Delete` khi vuốt trái một dòng hội thoại).

Dùng chung mốc `history_cleared_at` với `clear-history`: vì query danh sách chỉ trả hội thoại có ít nhất một tin hiển thị được, đặt mốc = `now()` khiến hội thoại biến mất khỏi danh sách và **tự quay lại khi có tin nhắn mới**. Caller **vẫn là thành viên** — không rời nhóm, đối phương không bị ảnh hưởng. Idempotent.

Khác `clear-history` ở loại sự kiện realtime (xem bảng bên dưới): client nhận `conversation.deleted` thì gỡ hẳn item khỏi danh sách, còn `conversation.history_cleared` chỉ reset dòng preview.

```http
DELETE /api/conversations/c_abc123
Authorization: Bearer <jwt>
```

Body: rỗng. Response: **200 OK** (không body).

**Lỗi**: giống `clear-history` — `401 UNAUTHENTICATED`, `403 FORBIDDEN`, `404 NOT_FOUND`.

### Realtime event qua kênh `system:<userId>`

Đồng bộ đa thiết bị: publish lên kênh cá nhân của **chính caller** để các thiết bị khác (web/mobile) cập nhật ngay.

| `type` | Payload | Phát khi |
|---|---|---|
| `conversation.history_cleared` | `{conversationId, at}` | `ConversationsService.clearHistory` |
| `conversation.deleted` | `{conversationId, at}` | `ConversationsService.deleteForViewer` |

Không publish cho peer/thành viên khác.

---

## Typing (feature 004)

Chỉ báo "đang soạn tin..." cho DM 1-1. Sự kiện **phù du**: không persist DB, không lưu history Centrifugo, không replay khi reconnect.

### POST `/api/chat/dm/{peerId}/typing` — phát tín hiệu typing

Caller báo "tôi đang gõ trong DM với peerId". Server set `userId` từ JWT (chống giả mạo) và publish lên kênh phụ `typing:dm:<dmKey>`.

```http
POST /api/chat/dm/u_bob/typing
Authorization: Bearer <jwt>
```

Body: rỗng. Response: **204 No Content**.

Server rate-limit 1 publish / 2s / cặp `(userId, dmKey)` (debounce server-side). Khi bị drop bởi rate-limit, endpoint **vẫn trả 204** (client không cần phân biệt).

**Lỗi**:
- `400 BAD_REQUEST` (message `"Cannot send typing to self"`) — `peerId == caller`.
- `401 UNAUTHENTICATED` — thiếu / sai token.
- `404 NOT_FOUND` — peer không tồn tại.

### Realtime event qua kênh `typing:dm:<dmKey>`

| `type` | Payload | Phát khi |
|---|---|---|
| `typing` | `{userId, ts}` | `TypingService.publishTyping` khi `RateLimiter.tryAcquire = true` |

Client tự ẩn chỉ báo sau 3s không có event mới của cùng userId (timeout), khi nhận tin nhắn từ userId đó, hoặc khi mất kết nối realtime.

### Realtime event qua kênh `system:<userId>`

Cùng `TypingService.publishTyping` (khi vượt qua rate-limit) còn publish thêm 1 event lên kênh hệ thống của **người nhận** để màn conversations list của họ hiển thị chỉ báo "đang gõ" trên item DM tương ứng — không cần subscribe N kênh `typing:dm:*` riêng cho từng cuộc.

| `type` | Payload | Phát khi |
|---|---|---|
| `typing` | `{userId, dmKey, ts}` | mỗi lần `TypingService.publishTyping` publish thành công (song song với event kênh `typing:dm:`) |

Sự khác biệt với event ở `typing:dm:*` là field `dmKey` thêm vào để conversations list biết item nào cần hiển thị. Client B chỉ subscribe `system:<myId>` để nhận signal từ mọi DM của mình.

---

## Stickers (feature 011)

Catalog sticker do admin seed. Mọi endpoint yêu cầu JWT app token (giống `/api/**` khác). Chỉ pack có `active = true` được trả qua catalog; tin cũ tham chiếu sticker thuộc pack bị disable vẫn render qua URL trực tiếp.

### GET `/api/stickers/packs` — danh sách pack active

Response 200:
```json
{
  "items": [
    {
      "id": "sp_xxx",
      "slug": "cuteness",
      "name": "Cuteness",
      "coverUrl": "http://localhost:9000/chat-attachments/sticker/cuteness/01.png",
      "stickerCount": 12,
      "sortOrder": 1,
      "version": 1
    }
  ]
}
```

### GET `/api/stickers/packs/{packId}` — chi tiết pack + danh sách sticker

`packId` chấp nhận id (`sp_xxx`) hoặc slug (`cuteness`).

Response 200:
```json
{
  "pack": { "id": "sp_xxx", "slug": "cuteness", ... },
  "stickers": [
    {"id": "st_aaa", "url": "http://.../01.png", "mime": "image/png", "width": 256, "height": 256},
    ...
  ]
}
```

404 `NOT_FOUND` khi pack inactive hoặc không tồn tại.

### Gửi tin sticker — mở rộng `POST /api/chat/dm/{peerId}/messages`

Endpoint không tách mới; thêm field optional `stickerId` vào body. Mutually exclusive với `text` và `attachment` (chính xác 1 nhóm non-null).

```json
{
  "stickerId": "st_aaa",
  "clientMessageId": "<uuid>"
}
```

Response 200 — `MessagePayload` thêm field `sticker`:
```json
{
  "id": "m_xxx",
  "type": "message",
  "contentType": "sticker",
  "from": "u_alice",
  "to": "u_bob",
  "text": null,
  "sticker": {"id": "st_aaa", "url": "...", "mime": "image/png", "width": 256, "height": 256},
  "createdAt": 1718000000000,
  ...
}
```

Error codes mới:
| HTTP | error | Khi nào |
|------|-------|---------|
| 400 | `INVALID_STICKER` | `stickerId` không tồn tại HOẶC sticker thuộc pack `active=false` |
| 400 | `CONFLICTING_FIELDS` | ≥2 nhóm nội dung (`attachment` / `stickerId` / …) cùng non-null, hoặc `text` đi kèm nhóm khác `attachment` |
| 400 | `EMPTY_MESSAGE` | Cả `text`, `attachment`, `stickerId` đều null/blank |

`StickerRef` (trong catalog, tin nhắn, bookmark) có thêm `"personal": true|false` từ feature 039. Client cũ bỏ qua trường lạ, nên vẫn tương thích.

## Sticker cá nhân — "Sticker của tôi" (feature 039)

Mỗi người có một bộ sticker riêng. Sticker cá nhân **không** nằm trong `/api/stickers/packs`. Mọi endpoint cần JWT. Hợp đồng đầy đủ: [specs/039-personal-sticker/contracts/personal-stickers-api.yaml](../specs/039-personal-sticker/contracts/personal-stickers-api.yaml).

Giới hạn (cấu hình `app.personal-sticker.*`, xem `application.yml`):
- Tối đa 100 sticker đang có.
- 30 lượt tạo/lưu/khôi phục mỗi ngày, ngày tính theo giờ Việt Nam.
- File gửi lên ≤ 5MB, mỗi cạnh ≤ 4096, tỉ lệ ≤ 4:1.
- Sticker sau xử lý: cạnh dài ≤ 512, ≤ 500KB. PNG nếu có điểm ảnh trong suốt, JPEG nếu không.
- Tối đa 2 ảnh xử lý cùng lúc toàn backend; yêu cầu thứ 3 chờ tối đa 30 giây.

### GET `/api/stickers/mine`

```json
{
  "items": [{"id": "ps_01J…", "url": "…/chat-attachments/sticker/personal/<sha256>.png", "mime": "image/png", "width": 512, "height": 384, "personal": true}],
  "quota": {"maxActive": 100, "activeCount": 12, "dailyLimit": 30, "usedToday": 3}
}
```

Mới thêm/khôi phục đứng trước. Không phân trang.

### POST `/api/stickers/mine` — tạo từ ảnh (multipart `file`)

Máy chủ luôn kiểm và mã hoá lại ảnh: dò định dạng theo nội dung, chặn kích thước từ header trước khi giải mã, xoá EXIF. Response:

```json
{ "sticker": { …StickerRef… }, "alreadyInCollection": false, "quota": { … } }
```

- Cùng nội dung với sticker đang có → `alreadyInCollection: true`, không trừ lượt (chống tạo lặp).
- Cùng nội dung với sticker đã xoá → khôi phục, trừ 1 lượt.

### POST `/api/stickers/mine/from-message` — lưu sticker cá nhân từ một tin

Body `{"messageId": "m_…"}`.
- Người gọi phải xem được tin: là thành viên, sau mốc đọc lịch sử, tin chưa thu hồi, chưa "xoá ở phía tôi". Không thì 404.
- Sticker mới dùng chung ảnh với sticker gốc, không tải gì lên kho.

### DELETE `/api/stickers/mine/{stickerId}` → 204

- Sticker **đã từng gửi** → chỉ ẩn khỏi bộ sưu tập; tin cũ vẫn hiện.
- Sticker **chưa từng gửi** → xoá hẳn. File bị xoá khỏi kho nếu không còn sticker nào (của bất kỳ ai) dùng.
- Gọi lại với sticker đã ẩn → 204.

### Gửi sticker cá nhân

Qua `POST /api/chat/dm/{peerId}/messages` / `POST /api/rooms/{roomId}/messages` như sticker hệ thống.
- Chỉ chủ gửi được như tin mới.
- Chuyển tiếp (`/api/chat/messages/forward`) tin chứa sticker cá nhân của người khác vẫn được.

### Mã lỗi

| HTTP | error | Khi nào |
|------|-------|---------|
| 413 | `STICKER_FILE_TOO_LARGE` | file > 5MB |
| 400 | `STICKER_UNSUPPORTED_FORMAT` | nội dung không phải JPG/PNG/WebP |
| 400 | `STICKER_INVALID_IMAGE` | không giải mã được |
| 400 | `STICKER_IMAGE_TOO_LARGE` | cạnh > 4096 |
| 400 | `STICKER_BAD_ASPECT_RATIO` | tỉ lệ > 4:1 |
| 409 | `STICKER_COLLECTION_FULL` | đã đủ 100 sticker đang có |
| 429 | `STICKER_DAILY_LIMIT` | đã dùng hết 30 lượt hôm nay |
| 503 | `STICKER_PROCESSING_BUSY` | chờ xử lý quá 30 giây (không trừ lượt) |
| 400 | `NOT_PERSONAL_STICKER` | lưu từ tin không phải sticker cá nhân |
| 404 | `NOT_FOUND` | tin không xem được / sticker không thuộc bộ sưu tập |
| 403 | `PERSONAL_STICKER_NOT_OWNED` | gửi sticker cá nhân của người khác như tin mới |
| 400 | `STICKER_DELETED` | gửi sticker đã xoá khỏi bộ sưu tập |

Sticker xuất hiện trong `MessagePayload.sticker` cho cả realtime publish và history; client KHÔNG cần round-trip thêm. Khi sticker đã bị hard-delete (admin xoá row) → `sticker` = `null` ở response, client render fallback placeholder.

---

## Contact Card (feature 012)

### Gửi tin contact — mở rộng `POST /api/chat/dm/{peerId}/messages`

Thêm field optional `contact` vào body (mutually exclusive với text/attachment/stickerId).

```json
{
  "contact": { "userId": "u_charlie" },
  "clientMessageId": "<uuid>"
}
```

Chỉ `userId` có tác dụng. `username`, `displayName`, `avatarUrl` client gửi kèm (app cũ vẫn gửi)
bị **bỏ qua**: server tự chụp hồ sơ thật của người được giới thiệu (SEC-13). Trước đây ba
trường này lấy nguyên từ client — gửi được thẻ mang tên người khác, và `avatarUrl` trỏ ra máy
chủ ngoài thành pixel theo dõi IP người xem. Độ dài các trường vẫn được kiểm (`@Valid`).

Response 200 — `MessagePayload` field `contact` snapshot info:
```json
{
  "id": "m_xxx",
  "type": "message",
  "contentType": "contact",
  "from": "u_alice",
  "to": "u_bob",
  "text": null,
  "contact": {
    "userId": "u_charlie",
    "username": "charlie",
    "displayName": "Charlie",
    "avatarUrl": "http://cdn/charlie.png"
  },
  ...
}
```

Error codes mới:
| HTTP | error | Khi nào |
|------|-------|---------|
| 400 | `INVALID_CONTACT` | `contact.userId` không tồn tại |
| 400 | `CONFLICTING_FIELDS` | ≥2 nhóm nội dung cùng non-null, hoặc `text` đi kèm `stickerId` / `contact` (chỉ `attachment` được kèm text làm caption) |

Privacy: snapshot chỉ gồm `userId/username/displayName/avatarUrl` (ảnh cỡ vừa, null khi chưa có avatar), lấy từ hồ sơ tại send-time. KHÔNG lưu email/phone/PII, KHÔNG live re-fetch khi user đổi tên.

---

## Bình chọn trong hội thoại (feature 012 · thứ tự voterIds: feature 026)

Bình chọn sống như một tin nhắn (`contentType = "poll"`) trong DM hoặc nhóm. Tin nhắn tham chiếu bình chọn mềm qua `messages.metadata->>'poll_id'`.

| Endpoint | Ai gọi được | Ghi chú |
|---|---|---|
| `POST /api/polls` | thành viên hội thoại | body `{conversationId \| peerId, question, options[2..10], allowMultiple}` → `MessagePayload` (chứa `poll`) |
| `POST /api/polls/{id}/vote` | thành viên | body `{optionIds[]}` — **thay toàn bộ** lựa chọn hiện tại; mảng rỗng = huỷ phiếu. → `PollRef` |
| `POST /api/polls/{id}/close` | người tạo | → `PollRef` (`closed=true`) |

`PollRef`:

```json
{
  "id": "...", "conversationId": "...", "creatorId": "...",
  "question": "Đi đâu ăn trưa?",
  "allowMultiple": false, "closed": false,
  "totalVoters": 3,
  "options": [
    { "id": "...", "text": "Quán A", "voteCount": 2, "voterIds": ["u1", "u2"] }
  ]
}
```

Không có `votedByMe` — client tự suy từ `voterIds` so với id của mình, nhờ vậy một payload dùng chung cho mọi người xem.

**Thứ tự `voterIds` là hợp đồng, không phải chi tiết cài đặt** (feature 026): sắp tăng dần theo `(poll_votes.created_at, poll_votes.user_id)` — người bỏ phiếu trước đứng trước. Màn "Chi tiết bình chọn" liệt kê người theo đúng thứ tự này, nên đổi thứ tự là thay đổi phá vỡ. `voterIds.length` luôn bằng `voteCount`. Chi tiết: [specs/026-room-poll/contracts/poll-voter-order.md](../specs/026-room-poll/contracts/poll-voter-order.md).

| Lỗi | Khi nào |
|---|---|
| 403 `NOT_A_MEMBER` | Người gọi không thuộc hội thoại |
| 403 `ACTION_FORBIDDEN` | Đóng bình chọn nhưng không phải người tạo |
| 400 `SINGLE_CHOICE_ONLY` | Gửi >1 phương án cho bình chọn chọn một |
| 400 `POLL_CLOSED` | Bỏ phiếu sau khi bình chọn đã đóng |

Realtime: `poll.updated` trên kênh hội thoại, mang full snapshot `PollRef` để client thay thế trạng thái bong bóng.

---

## Conversation Info Panel (Feature 013)

Panel "Thông tin hội thoại" cho DM 1-1 — header + counters, pin/mute per-user, media/file/link aggregator.

### GET `/api/conversations/{conversationId}/info`

Trả thông tin tổng hợp 1 hội thoại + trạng thái pin/mute của viewer.

Response 200:
```json
{
  "conversationId": "c_3f9a8b2c1d0e",
  "type": "dm",
  "peer": {
    "id": "u_bob",
    "username": "bob",
    "displayName": "Bob Trần",
    "avatarUrl": null,
    "lastSeenAt": null,
    "online": false
  },
  "isPinned": true,
  "pinnedAt": "2026-05-19T03:12:00Z",
  "mutedUntil": null,
  "mediaCount": 12,
  "fileCount": 3,
  "linkCount": 5
}
```

`mediaCount` / `fileCount` / `linkCount` đếm theo **đúng** luật lọc của các tab kho bên dưới (loại tin recall, deleted, hide-for-me, và cắt theo mốc hiển thị của người gọi). Lệch nhau thì panel hiện "Xem tất cả" cho một kho mở ra rỗng.

**Nhóm (`type = "room"`)**: thay `peer` bằng `name`, `avatar`, `memberCount`, `myRole`, `createdBy`, `amIOwner` và `topMembers`. `topMembers` chứa **mọi** thành viên (bản cũ chỉ trả 5 người đầu), thứ tự admin trước rồi theo lúc vào nhóm; trần là `app.room.max-members` (mặc định 100). Tên field giữ nguyên vì app bản cũ dựng bộ lọc "Người gửi" của panel tìm kiếm thẳng từ đây. Client mới lấy danh sách đầy đủ qua `GET /api/rooms/{id}/members`.

### GET `/api/chat/dm/{peerId}/info`

Tương tự endpoint trên nhưng nhận `peerId` — dùng cho mobile route `/chat/:peerId/info`. Nếu chưa có DM thì trả info "rỗng" với peer info từ users (counters=0) và `conversationId` = **dm-key tổng hợp** `"<userA>_<userB>"` (2 id sắp xếp tăng dần) thay vì id conversation thật.

### GET `/api/conversations/{id}/media?type=&limit=&before=`

Liệt kê ảnh/video gần nhất.
- `type`: `image` | `video` | `both` (default).
- `limit`: 1..50, default 8.
- `before`: ISO-8601 timestamp; bỏ trống = trang đầu.

`{id}` nhận cả id conversation thật (`c_…`) lẫn dm-key tổng hợp của **chính người gọi** (xem endpoint info ở trên). Với dm-key, backend map về conversation thật nếu đã tồn tại; cặp chưa từng chat → `items: []` chứ không 403. Cùng quy tắc cho `/files`, `/links`, `/voices`.

Mọi tab kho (media, files, links, voices, texts) chỉ trả nội dung tạo **sau** mốc hiển thị của người gọi — mốc muộn hơn trong hai mốc, cùng luật với hàng tin:
- `history_cleared_at` của chính người gọi ("Xoá lịch sử trò chuyện" / "Xoá hội thoại"). Đối phương không bị ảnh hưởng.
- Mốc tham gia, khi nhóm tắt "cho thành viên mới đọc tin cũ" (Feature 029 FR-018/SC-007).

Response 200:
```json
{
  "items": [
    {
      "messageId": "m_aa11bb22",
      "senderId": "u_alice",
      "contentType": "image",
      "url": "https://cdn/x.jpg",
      "mime": "image/jpeg",
      "width": 1024,
      "height": 768,
      "durationMs": null,
      "createdAt": "2026-05-19T03:10:00Z"
    }
  ],
  "nextBefore": "2026-05-18T22:00:00Z"
}
```

### GET `/api/conversations/{id}/files?limit=&before=`

Liệt kê file gần nhất (`limit` default 5). Item shape:
```json
{
  "messageId": "m_...",
  "senderId": "u_...",
  "name": "report.pdf",
  "url": "https://cdn/report.pdf",
  "mime": "application/pdf",
  "sizeBytes": 234567,
  "createdAt": "2026-05-19T..."
}
```

### GET `/api/conversations/{id}/links?limit=&before=`

Liệt kê link gần nhất (`limit` default 5). Backend tự extract URL (regex `https?://...`) khi gửi tin và đánh cờ `has_url` + lưu `first_url`. Item shape:
```json
{
  "messageId": "m_...",
  "senderId": "u_...",
  "url": "https://github.com/anthropics/claude-code",
  "domain": "github.com",
  "snippet": "Xem cái này: https://github.com/anthropics/claude-code",
  "createdAt": "2026-05-19T..."
}
```

### PUT `/api/conversations/{id}/pin`

Ghim/bỏ ghim conversation cho user hiện tại (per-user).

Body: `{ "pinned": true }` hoặc `{ "pinned": false }`.

Response 200: `{ "pinned": true, "pinnedAt": "2026-05-19T..." }`.

### PUT `/api/conversations/{id}/mute`

Tắt thông báo / bỏ tắt cho user hiện tại.

Body:
- `{ "durationMinutes": 60 }` — mute 1 giờ (chấp nhận 1..43200, max 30 ngày).
- `{ "durationMinutes": -1 }` — mute vĩnh viễn.
- `{ "durationMinutes": null }` — bỏ tắt thông báo.

Response 200: `{ "mutedUntil": "9999-12-31T23:59:59Z" }` hoặc `{ "mutedUntil": null }`.

Error codes mới: `INVALID_DURATION` (400) khi giá trị không hợp lệ.

### GET `/api/conversations` (cập nhật)

Trả thêm 2 field cho mỗi conversation: `isPinned`, `mutedUntil`. Sort: pinned trên cùng theo `pinned_at DESC NULLS LAST`, rồi `last_message_at DESC`.

---

## Search-in-Conversation (Feature 018)

Tìm tin nhắn / file trong một DM cụ thể.

### GET `/api/chat/dm/{peerId}/search`

Query params:
| Param | Type | Default | Mô tả |
|---|---|---|---|
| `q` | string | — | Bắt buộc, 1..100 ký tự (sau trim). Khớp chuỗi con nguyên văn — `%` `_` không phải ký tự đại diện. |
| `senderId` | string? | null | Lọc theo người gửi |
| `from` | date (`YYYY-MM-DD`) | null | Inclusive 00:00 UTC |
| `to` | date | null | Inclusive 23:59:59.999 UTC |
| `scope` | `text`\|`file` | `text` | Phạm vi: `text` khớp nội dung chữ của tin văn bản **và lời nhắn kèm ảnh/video/tệp/thoại** (hit có `contentType` là loại tệp); không khớp nhãn tin cuộc gọi/hệ thống. `file` khớp `attachment_name` |
| `limit` | int | 20 | 1..50 |
| `before` | ISO datetime | null | Cursor: trả tin có `createdAt < before` |

Chỉ trả tin trong phần lịch sử người gọi còn được thấy — sau mốc "xoá lịch sử phía tôi" (`history_cleared_at`) và, ở nhóm tắt cờ đọc lịch sử cũ (029), sau lúc người gọi vào nhóm. Xoá lịch sử chỉ ảnh hưởng người xoá; đối phương vẫn tìm ra tin cũ.

Response 200:
```json
{
  "items": [
    {
      "messageId": "m_...",
      "senderId": "u_alice",
      "contentType": "text",
      "text": "Hello world",
      "attachmentName": null,
      "attachmentUrl": null,
      "attachmentMime": null,
      "attachmentSize": null,
      "createdAt": "2026-05-19T03:10:00Z"
    }
  ],
  "nextBefore": "2026-05-18T22:00:00Z"
}
```

Hành vi:
- Search **case-insensitive** (PostgreSQL `ILIKE`).
- Loại tin recall, deleted, hide-for-me theo viewer.
- `text` của hit đã dịch lượt nhắc `<@userId>` thành `@Tên` (ưu tiên tên gợi nhớ người gọi đặt); không bao giờ lộ id.
- Từ khoá khớp tên hiển thị hoặc tên gợi nhớ của một thành viên (bỏ `@` đầu) → trả thêm tin có lượt nhắc người đó.
- DM chưa tồn tại với peer → 200 + `items=[]`, `nextBefore=null` (không lỗi).
- 401 nếu thiếu JWT; 404 nếu peer không tồn tại; 400 nếu `q` rỗng hoặc > 100 ký tự.

---

## Rich Link Preview (Feature 017)

Tin nhắn TEXT/caption chứa URL `https?://...` sẽ tự động được fetch Open Graph metadata (og:title, og:description, og:image, og:site_name) bằng `LinkPreviewFetcher` **ASYNC** (không block sendDm). Khi fetch xong, backend publish event qua Centrifugo để FE swap rich card.

### Payload mở rộng — `MessagePayload.linkPreview`

Khi tin có metadata, mọi response trả `MessagePayload` (POST send, GET history, pins, bookmarks, forward) sẽ kèm field `linkPreview`:

```json
{
  "linkPreview": {
    "url": "https://kouji-samurai-construction.greentomatoes.online/",
    "title": "Kouji Samurai",
    "description": "Construction theme",
    "imageUrl": "https://cdn.example.com/cover.jpg",
    "siteName": "Themeforest"
  }
}
```

Field `null` khi:
- Tin không có URL, hoặc
- Fetcher chưa chạy xong, hoặc
- Fetcher lỗi (timeout, non-2xx, response không phải HTML, SSRF block).

### Realtime event: `message.link_preview.updated`

Khi fetcher hoàn tất sau khi tin đã gửi, server publish vào kênh DM `chat:dm:{minId}_{maxId}`:

```json
{
  "type": "message.link_preview.updated",
  "messageId": "m_3f9a8b2c1d0e",
  "preview": {
    "url": "https://...",
    "title": "...",
    "description": "...",
    "imageUrl": "...",
    "siteName": "..."
  }
}
```

Client lookup message theo `messageId` rồi copyWith `linkPreview` để render rich card.

### Bảo mật

- Chỉ scheme `http/https`.
- SSRF guard: chặn host resolve về loopback (127/8, localhost), private (10/8, 172.16/12, 192.168/16), link-local (169.254/16, cloud metadata), site-local, multicast.
- Timeout: connect 3s, request 5s; max response body 1MB.
- User-Agent định danh bot rõ ràng.

---

## Room (giai đoạn 3)

### POST `/api/chat/rooms` — tạo phòng
### GET `/api/chat/rooms` — danh sách phòng của user
### POST `/api/chat/rooms/{id}/members` — thêm thành viên
### POST `/api/chat/rooms/{id}/messages` — gửi tin nhắn nhóm
### GET `/api/chat/rooms/{id}/messages` — lịch sử

Query: `before` (cursor lùi — messageId hoặc epoch ms), `limit`, và `until` (nhảy
tới tin). `until` hoạt động y hệt bản DM ở trên — một request trả liền mạch từ tin
mốc tới tin mới nhất, trần 500 tin, `404` khi tin mốc không còn. Response là **mảng
thuần** nên không có `hasMore`: client suy "còn tin cũ hơn" từ số phần tử trả về.

#### @mention (tin nhóm)
Body gửi tin text hỗ trợ thêm 2 field (đều tuỳ chọn, chỉ dùng cho nhóm):
```json
{
  "text": "chào @Bob nhé",
  "clientMessageId": "uuid",
  "mentionedUserIds": ["u_bob"],
  "mentionsAll": false
}
```
- `mentionedUserIds` — userId người được nhắc. Server **lọc**: bỏ trùng, bỏ chính người gửi, bỏ id không tồn tại, cắt tối đa 100. Lưu bền theo id (không vỡ khi đổi tên hiển thị).
- `mentionsAll` — `true` khi nhắc cả nhóm (`@All`).

Payload trả về / broadcast realtime kèm 2 field tương ứng để client quyết định "mình có bị nhắc không" (không so khớp text):
```json
{ "type": "message", "id": "m_abc", "...": "...",
  "mentionedUserIds": ["u_bob"], "mentionsAll": false }
```
Người được nhắc nhận **push notification với nội dung nổi bật riêng** ("… đã nhắc đến bạn: …"). Tin đã thu hồi trả về mention rỗng.

---

## Attachments (feature 008/009 — siết bảo mật feature 016)

Từ feature 016, bucket `chat-attachments` tắt anonymous download. Mọi link tải là
**presigned GET URL ngắn hạn** (TTL mặc định 15 phút, config `app.storage.download-url-ttl-minutes`)
do backend ký sau khi xác thực. File upload nhưng không gắn vào tin nhắn nào bị dọn
sau `app.attachment.orphan-hours` (mặc định 24h).

**Chấp nhận MỌI định dạng file** — không còn allowlist mime. Server vẫn detect
mime thật qua magic-byte (Tika, kèm tên file làm hint) nhưng chỉ để ghi metadata
+ áp size limit theo loại, không dùng để từ chối. Presigned GET ép
`Content-Disposition: attachment` để file HTML/SVG tải về thay vì render trên
domain MinIO (chống stored-XSS).

### POST /api/attachments (multipart)

Upload trực tiếp qua backend — đường của app trước feature 016, app hiện tại dùng presign.
Server detect mime magic-byte (Tika) trên 16KB đầu + check size theo kind (ảnh 20MB / video
100MB / audio 10MB / file 200MB) rồi **đẩy lên MinIO theo luồng** từ tệp tạm, tạo hồ sơ
attachment trạng thái `PENDING` (đã kiểm chứng). Rate limit 20/60s/user. Kích thước ảnh
đọc từ header, không giải mã điểm ảnh (SEC-08).

```json
// 200 — response (shape mới feature 016)
{
  "id": "att_01J...",              // dùng để gắn vào tin nhắn + refresh link
  "url": "http://...?X-Amz-Signature=...",   // presigned GET ngắn hạn
  "urlExpiresAt": 1783156800000,   // epoch millis
  "mime": "image/png", "size": 12345, "name": "photo.png",
  "width": 800, "height": 600, "durationMs": null
}
```

### POST /api/attachments/presign

Xin presigned PUT URL để client upload thẳng lên MinIO (không qua backend).
Server validate size **khai báo**; nội dung thật được kiểm chứng lại lúc gắn
vào tin nhắn (HEAD size + magic-byte 16KB đầu): mime thật **ghi đè** mime khai
báo (file HTML đội lốt .png vẫn bị ghi nhận là text/html); size thật vượt limit
→ tin nhắn bị từ chối và object bị xoá.

```json
// request
{ "name": "report.pdf", "mime": "application/pdf", "size": 1048576 }
// 200
{ "uploadUrl": "http://...presigned-PUT...", "attachment": { /* shape như trên */ } }
```

### GET /api/attachments/{id}/url (MỚI — feature 016)

Refresh link tải khi presigned URL trong payload hết hạn. Điều kiện: người gọi
là **thành viên hiện tại** của conversation chứa ít nhất một tin nhắn sống
(không recall/xoá/ẩn-với-tôi) tham chiếu attachment, **và** tin đó nằm trong
phần lịch sử người gọi được xem: sau `history_cleared_at` của chính người gọi, và
sau mốc tham gia khi nhóm tắt đọc tin cũ (Feature 029 FR-018). Rate limit 120/60s/user.

```json
// 200
{ "url": "http://...?X-Amz-Signature=...", "expiresAt": 1783156800000 }
```

| HTTP | error | Khi nào |
|------|-------|---------|
| 400 | `FILE_TOO_LARGE` / `EMPTY_FILE` | Upload/verify thất bại (size vượt limit / file rỗng) |
| 400 | `INVALID_MIME` | Presign với field `mime` để trống (mọi giá trị khác đều được chấp nhận) |
| 400 | `ATTACHMENT_NOT_FOUND` | attachmentId không tồn tại / không thuộc uploader (khi gửi tin) |
| 400 | `ATTACHMENT_EXPIRED` | Object đã bị dọn (mồ côi quá 24h) — "file đã hết hạn, vui lòng gửi lại" |
| 403 | `FORBIDDEN` | Refresh link khi không phải thành viên / tin đã recall / tin nằm ngoài phần lịch sử được xem |
| 404 | `NOT_FOUND` | Attachment không tồn tại hoặc đã DELETED |

### Thay đổi contract gửi tin nhắn (breaking — feature 016)

Field `attachment` trong `POST /api/chat/dm/{peerId}/messages` và
`POST /api/rooms/{roomId}/messages` đổi từ `{url, mime, size, ...}` sang:

```json
{ "attachment": { "attachmentId": "att_01J..." } }
```

**Caption**: `attachment` được gửi kèm `text` trong cùng một tin (ảnh/tệp có lời
nhắn, giống Zalo) — `contentType` vẫn là `image`/`video`/`file`/`audio`, `text`
giữ nguyên lời nhắn. Đây là **ngoại lệ duy nhất** của quy tắc "chính xác 1 nhóm
nội dung": `stickerId`, `contact`, `appointmentId`, `location`, `pollId` kèm
`text` vẫn là 400 `CONFLICTING_FIELDS`.

Metadata do server lấy từ hồ sơ đã kiểm chứng — không tin client khai. Payload
attachment trong MỌI response chứa tin nhắn (history, realtime, pin, bookmark,
forward, media/files, search) có shape:

```json
{ "id": "att_01J...", "url": "<presigned>", "urlExpiresAt": 1783156800000,
  "mime": "...", "size": 1, "name": "...", "width": null, "height": null, "durationMs": null }
```

## Call — gọi thoại/video (feature 017)

Control-plane REST + Centrifugo; media chạy qua LiveKit (SFU, self-host).
Contract chi tiết: [specs/017-livekit-call/contracts/](../specs/017-livekit-call/contracts/).

### POST `/api/calls` — bắt đầu cuộc gọi

Body: `{ "conversationId" | "peerId", "mediaType": "audio"|"video" }` (khuôn poll).
200 → `JoinInfo { call, livekitUrl, livekitToken }` — token TTL ~120s, grant đúng 1 room.
Hội thoại đã có cuộc gọi sống → trả JoinInfo cuộc hiện có (join thay vì tạo).
Hai bên bấm gọi nhau cùng lúc cũng vậy: bên mở sau nối vào cuộc của bên mở trước, không nhận lỗi hay `CALLEE_BUSY`.

### POST `/api/calls/{id}/accept | decline | cancel | leave`

- `accept` → 200 JoinInfo (tham gia; nhóm join được giữa chừng).
- `decline`/`cancel`/`leave` → 204. `cancel` chỉ dành cho người gọi khi đang đổ chuông.

### GET `/api/calls/active?conversationId=` — cuộc gọi sống (nguồn banner)

200 + `Call` hoặc body rỗng. Chỉ thành viên (403 nếu không).

### GET `/api/calls/{id}` — trạng thái cuộc gọi theo id (feature 018)

200 + `Call` (trả CẢ khi đã `ended`, kèm `outcome`) — client xác minh cuộc gọi
còn đổ chuông trước khi hiển thị UI từ push (chống chuông ma). Chỉ thành viên
(403); id không tồn tại → 404. Contract:
[specs/018-call-background-ring/contracts/call-push.md](../specs/018-call-background-ring/contracts/call-push.md).

### GET `/api/calls/history?limit=&cursor=` — lịch sử cuộc gọi (feature 046)

Tab "Cuộc gọi" kiểu Viber: mọi cuộc gọi **đã kết thúc** mà người đang đăng nhập được
mời hoặc tham gia, gom từ mọi hội thoại, mới nhất lên đầu. Cuộc gọi trước mốc
"xoá lịch sử" của hội thoại bị ẩn (cùng quy tắc với tin nhắn). `limit` mặc định 30,
tối đa 100.

```json
{
  "items": [{
    "callId": "call_01J…", "conversationId": "c_…", "conversationType": "dm",
    "title": "Bob", "peerUserId": "u_bob", "mediaType": "audio",
    "direction": "OUTGOING", "result": "ANSWERED",
    "startedAt": "2026-12-01T08:00:00Z", "durationSeconds": 95
  }],
  "nextCursor": "MjAyNi0xMi0wMVQw…"
}
```

- `title`: tên người kia (DM) hoặc tên nhóm (null nếu nhóm chưa đặt tên); `peerUserId` null với nhóm.
- `direction`: `OUTGOING` (mình gọi) | `INCOMING`.
- `result` theo góc nhìn người xem: `ANSWERED`, `MISSED` (gọi đến không nghe),
  `DECLINED` (gọi đến bấm từ chối), `NOT_ANSWERED` (gọi đi không ai nghe), `CANCELLED` (gọi đi tự huỷ).
- `durationSeconds` chỉ có khi `ANSWERED`.
- `nextCursor` null khi hết; trang sau gửi lại nguyên giá trị. Con trỏ hỏng → 400 `INVALID_CURSOR`.

### POST `/api/livekit/webhook` — LiveKit gọi vào (không dùng app JWT)

Xác thực JWT HS256 (API secret) + claim `sha256(body)`. Idempotent.

### Mã lỗi riêng

| HTTP | error | Ý nghĩa |
|------|-------|---------|
| 409 | CALLER_BUSY | Người gọi đang trong cuộc gọi khác |
| 409 | CALLEE_BUSY | Gọi 1-1 khi người kia bận (cuộc gọi ghi outcome=busy) |
| 410 | CALL_ENDED | Cuộc gọi đã kết thúc/hết hạn chuông |
| 422 | CALL_FULL | Đủ 8 người (app.call.max-participants) |
| 403 | NOT_INITIATOR | Chỉ người gọi được cancel |
| 400 | TOO_MANY_INVITEES | `POST /api/calls/{id}/invite` mời quá `max-participants` người trong một lượt (SEC-18) |
| 429 | TOO_MANY_REQUESTS | Mời quá 10 lượt/phút/người — mỗi lượt làm máy người nhận đổ chuông |

Mời vào cuộc gọi bỏ qua (không báo lỗi) tài khoản đã bị khoá.

### Realtime events (Centrifugo)

| Event | Kênh | Ý nghĩa |
|-------|------|---------|
| `call.invite` | `system:{userId}` | Đổ chuông — mọi thiết bị của user |
| `call.ring.stop` | `system:{userId}` | Dừng chuông (nhận/từ chối ở thiết bị khác, hủy, timeout) |
| `call.status` | `chat:room:*` / `chat:dm:*` | Trạng thái + số người (banner) |

Tin nhắn lịch sử cuộc gọi: `contentType=call` + field `call`
(`{callId, mediaType, outcome, durationSeconds, initiatorId}`) — sinh đúng 1
tin/cuộc gọi khi kết thúc (mọi outcome: completed/missed/declined/cancelled/busy/disconnected).

### Push cuộc gọi — FCM data message (feature 018, Android)

`CallPushHandler` tiêu thụ 2 sự kiện outbox trên và gửi FCM data-only priority
HIGH tới mọi thiết bị Android của người được mời — để đổ chuông khi app
kill/background:

| Push `type` | Từ sự kiện | Payload chính |
|-------------|-----------|---------------|
| `call_invite` | `call.invite` | `callId, conversationId, isRoom, mediaType, callerName, callerAvatarUrl?, at` |
| `call_cancel` | `call.ring.stop` | `callId, reason` |

App foreground bỏ qua push `call_*` (Centrifugo là nguồn chuông duy nhất).
Chi tiết + hành vi client:
[specs/018-call-background-ring/contracts/call-push.md](../specs/018-call-background-ring/contracts/call-push.md).

## Call — Bình chọn & Hỏi–Đáp trong cuộc gọi (feature 022)

Tương tác trong một cuộc gọi đang diễn ra. Dữ liệu lưu bền (Postgres), realtime đẩy
qua Centrifugo tới kênh `system:{userId}` của từng participant (khách được mời vẫn
nhận). Host = `calls.initiator_id`. Chi tiết:
[specs/022-call-polls-qa/contracts/](../specs/022-call-polls-qa/contracts/).

**Bình chọn (Poll)** — `{callId}` là cuộc gọi còn sống; người gọi phải là participant.

| Method & Path | Quyền | Ghi chú |
|---|---|---|
| `POST /api/calls/{callId}/polls` | host | body `{question, type: single\|multiple, options[2..10]}` → `PollView`. 409 `POLL_ALREADY_OPEN` nếu đang có poll mở |
| `POST /api/calls/{callId}/polls/{pollId}/vote` | participant | body `{optionIds[]}` → `PollView`. 409 `ALREADY_VOTED` (khoá sau submit) / `POLL_CLOSED` |
| `POST /api/calls/{callId}/polls/{pollId}/close` | host | → `PollView` (`closed=true`), idempotent |
| `GET /api/calls/{callId}/polls` | participant | → `{activePoll, history}` (kèm `myVote`) — dùng khi join giữa chừng |

**Hỏi–Đáp (Q&A)**

| Method & Path | Quyền | Ghi chú |
|---|---|---|
| `POST /api/calls/{callId}/questions` | participant | body `{text}` → `QuestionView` |
| `POST /api/calls/{callId}/questions/{questionId}/upvote` | participant | body `{up: bool}` → `QuestionView`, idempotent, rút lại được |
| `POST /api/calls/{callId}/questions/{questionId}/answer` | host | body `{answered: bool}` → `QuestionView` |
| `GET /api/calls/{callId}/questions` | participant | → `{questions[]}` xếp theo `upvoteCount` giảm dần |

Sự kiện realtime (envelope `{v,type,callId,ts,payload}` trên `system:{userId}`):
`call.poll.opened`, `call.poll.results`, `call.poll.closed`, `call.qa.created`,
`call.qa.updated`. Poll tự đóng khi cuộc gọi kết thúc.

## Ghi chú hội thoại — Bảng tin (feature 027)

Ghi chú là thực thể riêng, **không phải tin nhắn**: sửa ghi chú không đi qua luật
thu hồi / lịch sử chỉnh sửa của tin. Khi tạo, backend sinh thêm một tin
`content_type='system'` để người không mở bảng tin vẫn biết.

Xác định hội thoại bằng `conversationId` (nhóm) hoặc `peerId` (DM chưa có tin nhắn
nào) — cùng khuôn với bình chọn.

| Method & Path | Quyền | Ghi chú |
|---|---|---|
| `POST /api/notes` | thành viên | body `{conversationId?, peerId?, content, pinned?}` → `NoteView`. `peerId` không tồn tại → 404; `peerId` là chính mình → 400 `INVALID_PEER` |
| `GET /api/notes?conversationId=&peerId=` | thành viên | → `NoteView[]`, ghi chú đã ghim đứng đầu rồi tới mới nhất trước, trần 50 mục. Theo `peerId` mà hai người chưa từng nhắn → `[]`, **không** tạo hội thoại DM (SEC-24) |
| `PUT /api/notes/{id}` | **chỉ tác giả** | body `{content}` → `NoteView` (`edited=true`). Quản trị viên KHÔNG sửa lời người khác → 403 `ACTION_FORBIDDEN` |
| `PUT /api/notes/{id}/pin` | tác giả hoặc quản trị viên | body `{pinned}` → `NoteView`, idempotent |
| `DELETE /api/notes/{id}` | tác giả hoặc quản trị viên | → 200 |

`NoteView`: `{id, conversationId, creatorId, creatorDisplayName, creatorAvatar,
content, createdAt, updatedAt, edited, pinned}`.

`creatorAvatar` là object 4 size URL như `AvatarDto`, hoặc `null` khi tác giả chưa
đặt ảnh / tài khoản đã bị xoá. Trả kèm để bảng tin không phải tra danh sách thành
viên — vẫn đúng ảnh cả khi tác giả đã rời nhóm.

**Ghim ghi chú dùng chung băng ghim với tin nhắn nhưng KHÔNG dùng chung dữ liệu**:
cờ `pinned` nằm trên hàng `notes`, không ghi vào `message_pins`. Client gộp hai
nguồn khi dựng băng ghim đầu khung chat (ghi chú đứng trước tin ghim), nên ghi chú
không tính vào trần số tin được ghim, không sinh log sự kiện ghim và không bị tự bỏ
ghim khi thu hồi tin.

Realtime trên kênh hội thoại (`chat:room:{id}` / `chat:dm:{a}_{b}`):
`note.created`, `note.updated`, `note.deleted` với payload
`{type, noteId, conversationId, at}` — client nhận rồi tự nạp lại danh sách.

## Thẻ phân loại hội thoại (feature 028)

Thẻ ("Phân loại") là **dữ liệu riêng của từng user**: cùng một hội thoại, hai người
có thể gán hai thẻ khác nhau. Trước feature 028 thẻ là 6 chuỗi hard-code ở frontend
và backend lưu **tên** thẻ; từ 028 thẻ là thực thể có id (`user_tags`) còn hội thoại
tham chiếu qua `assignedTagId` — đổi tên hay đổi màu thẻ không làm mất phân loại đã gán.

Mỗi hội thoại giữ **tối đa một thẻ**. Trần 20 thẻ/user.

### GET `/api/tags`

Danh sách thẻ theo thứ tự người dùng đã sắp. **Lần gọi đầu tiên của một user chưa có
thẻ nào sẽ tự seed 6 thẻ mặc định** (Khách hàng, Gia đình, Công việc, Bạn bè, Trả lời
sau, Đồng nghiệp) — client không cần biết bộ mặc định là gì.

```json
{ "items": [ { "id": "tag_01J…", "name": "Khách hàng", "color": "#FF424E", "orderIndex": 0 } ] }
```

### POST `/api/tags`

```json
{ "name": "Đối tác", "color": "#123456", "conversationIds": ["c_001"] }
```

- `color` bắt buộc đúng dạng `#RRGGBB`.
- `conversationIds` tuỳ chọn — gán luôn hội thoại cho thẻ vừa tạo (khối "Hội thoại đã gán"
  của màn thêm thẻ). Hội thoại người gọi không phải thành viên → `403 FORBIDDEN`.
- Thẻ mới xếp cuối danh sách (`orderIndex` = max + 1).

Lỗi: `409 TAG_NAME_EXISTS` (trùng tên, không phân biệt hoa thường) · `409 TAG_LIMIT_REACHED` ·
`400 VALIDATION_FAILED`.

### PUT `/api/tags/{tagId}`

Đổi tên và màu. Body `{ "name": "…", "color": "#RRGGBB" }`. Hội thoại đã gán **giữ nguyên**.
Thẻ của người khác → `404 TAG_NOT_FOUND`.

### DELETE `/api/tags/{tagId}`

Xoá thẻ và gỡ phân loại khỏi các hội thoại đang mang nó.

```json
{ "unassignedConversations": 3 }
```

### PUT `/api/tags/order`

Body `{ "tagIds": ["tag_b", "tag_a", …] }` — vị trí trong mảng là thứ tự mới. Mảng phải
chứa **đúng một lần mỗi thẻ** của user; thiếu hoặc dư → `400 INVALID_TAG_ORDER` (áp một
phần sẽ để lại `order_index` trùng nhau). Trả về danh sách sau khi sắp.

### PUT `/api/tags/{tagId}/conversations`

Body `{ "conversationIds": ["c_001", "c_002"] }` — đặt lại **trọn bộ** hội thoại mang thẻ:
hội thoại trong danh sách được gán (ghi đè thẻ cũ nếu có), hội thoại đang mang thẻ mà
không còn trong danh sách thì bị gỡ. Danh sách rỗng = gỡ hết. Idempotent.

### PUT `/api/conversations/{conversationId}/tag`

Gán thẻ cho một hội thoại: `{ "tagId": "tag_01J…" }`; `tagId = null` là bỏ phân loại.
Thẻ phải thuộc về chính người gọi → nếu không, `404 TAG_NOT_FOUND`.

Response: `{ "tagId": "tag_01J…" }`.

**Đổi so với trước 028**: request/response dùng `tagId` thay cho `tag` (tên thẻ), và
`GET /api/conversations` trả `assignedTagId` thay cho `assignedTag`. Client tra tên/màu
từ `GET /api/tags`.

## My Documents — kho lưu trữ cá nhân (feature 030)

Kho là một **hội thoại `type = "self"`** của riêng người gọi: đúng một thành viên, không xoá được, không sinh thông báo đẩy và luôn `unreadCount = 0`. Mọi endpoint dưới đây suy kho từ JWT — không nhận `userId` từ client, nên không có đường nào chạm vào kho của người khác.

Kênh realtime: **`chat:self:<userId>`**. Không dùng công thức dm-key với hai lần cùng một id — tên kênh đó khiến `peerFromDmKey` tách ra chính chủ kho và làm lệch mọi suy luận "đối phương là ai".

### GET `/api/me/documents`

Trả kho của người gọi, **tạo ngay trong lần gọi này** nếu chưa có. Idempotent nhờ ràng buộc `UNIQUE` của `conversations.dm_key` với khoá `self:<userId>` — hai thiết bị gọi cùng lúc vẫn ra một kho.

```json
{ "conversationId": "c_01J8X…", "type": "self", "createdAt": 1754130000000 }
```

### POST/GET `/api/me/documents/messages`

Gửi và đọc nội dung trong kho. Request/response **giống hệt** đường gửi tin DM và nhóm. `GET` nhận `limit`, `before`, `until` theo cùng quy ước phân trang.

Khác biệt duy nhất so với DM: không có thông báo đẩy (người gửi và người nhận là một), và không gắn `senderName` cho preview.

### POST `/api/me/documents/saves`

Lưu tin nhắn từ hội thoại bất kỳ vào kho. Đây là **sao chép**, không phải tham chiếu: tin gốc bị thu hồi hay cả hội thoại bị xoá đều không ảnh hưởng bản đã lưu. Tệp đính kèm dùng **chung** attachment row với tin gốc — không nhân bản byte trên MinIO.

```json
{ "messageIds": ["m_01J…"], "clientBatchId": "batch-01J…" }
```

`clientBatchId` giữ idempotency khi retry mạng; muốn lưu lại cùng một tin thành mục thứ hai thì client sinh id mới.

**Lỗi**: `400 SAVE_NOT_SUPPORTED` (tin hệ thống, nhật ký cuộc gọi, bình chọn — bình chọn vẫn thuộc hội thoại gốc nên bản trong kho sẽ chết theo nó), `409 MESSAGE_RECALLED`, `404` (tin không tồn tại hoặc người gọi không thuộc hội thoại chứa nó), `400 BATCH_TOO_LARGE`.

Xoá hoặc ẩn kho qua `DELETE /api/conversations/{id}` → `400 STORE_NOT_DELETABLE`.

## Dung lượng kho, lưu tạm và dọn dẹp (feature 031)

Hạn mức **5GB/người** (đổi bằng `APP_MY_DOCUMENTS_QUOTA_MB`, đơn vị MB), cảnh báo ở 80%, nội dung lưu tạm hết hạn sau 30 ngày. Hạn mức và ngưỡng do **server** trả về trong mỗi phản hồi — client không hard-code, đổi env là mọi nền tảng đổi theo.

Vượt hạn mức **không bao giờ** chặn thao tác lưu: nội dung mới mang diện `TEMPORARY` kèm mốc hết hạn và tự xoá khi tới hạn. `QUOTA_EXCEEDED` chỉ xuất hiện ở đúng một chỗ — khi xin giữ dài hạn một mục lưu tạm mà kho không còn chỗ.

Diện lưu trữ thuộc **mục trong kho** (bảng `my_document_items`), không thuộc file: một file có thể vừa nằm trong kho vừa nằm trong một tin ở hội thoại khác, nên nhãn hết hạn đặt lên file sẽ xoá mất nội dung ngoài kho.

### GET `/api/me/documents/storage`

```json
{
  "usedBytes": 4509715660,
  "quotaBytes": 5368709120,
  "warnPercent": 80,
  "state": "NEAR_FULL",
  "breakdown": [{ "kind": "image", "bytes": 52428800, "count": 42 }],
  "temporary": { "count": 3, "bytes": 5242880, "nextExpiryAt": 1787875200000 }
}
```

`state` là `OK` | `NEAR_FULL` | `OVER_QUOTA`. Chỉ nội dung **dài hạn** tính vào `usedBytes`, và mỗi file tính đúng một lần dù được lưu nhiều lần. Tin văn bản, liên kết, sticker không tính.

### GET `/api/me/documents/items`

Danh sách nội dung chiếm dung lượng cho màn dọn dẹp. Query: `sort` (`size_desc` mặc định | `newest`), `kind` (`image|video|file|audio`), `storageClass` (`PERMANENT|TEMPORARY`), `limit` (≤50), `cursor`.

Mỗi mục có `sizeBytes`, `storageClass`, `expiresAt`, `thumbnailUrl` (ảnh/video), và `sourceMessageId` / `sourceConversationId` để nhảy về tin gốc — `sourceConversationId` là `null` khi tin gốc đã bị thu hồi hoặc xoá.

### POST `/api/me/documents/items/delete`

```json
{ "messageIds": ["m_01J…"] }
```

Xoá **thật** (không soft-delete): mục biến mất khỏi mọi tab và dung lượng giải phóng ngay. File trên MinIO chỉ bị xoá khi không còn tin nhắn nào — trong hay ngoài kho — tham chiếu tới nó. Idempotent với id đã xoá; id thuộc kho người khác → `403 NOT_STORE_OWNER`.

Trả `{ "deletedCount": 2, "freedBytes": 39845888, "usedBytes": 33554432 }`.

### POST `/api/me/documents/items/{messageId}/keep`

Chuyển một mục lưu tạm sang dài hạn. Kho không còn chỗ → `409 QUOTA_EXCEEDED`. Mục đã dài hạn → `200` idempotent. Mục không tồn tại → `404 ITEM_NOT_FOUND`; mục của người khác → `403 NOT_STORE_OWNER`.

### Sự kiện realtime trên `chat:self:<userId>`

| Sự kiện | Khi nào | Trường chính |
|---|---|---|
| `documents.items_removed` | Người dùng xoá, hoặc job dọn nội dung hết hạn | `messageIds`, `reason` (`manual`/`expired`), `usedBytes` |
| `documents.item_kept` | Một mục lưu tạm được giữ dài hạn | `messageId`, `usedBytes` |

Cả hai đi qua outbox (phát sau commit). Payload tin nhắn **trong kho** mang thêm `attachment.storageClass` và `attachment.expiresAt`; hội thoại 1-1 và nhóm luôn null.

### GET `/api/conversations/{conversationId}/texts`

Tab "Văn bản" của kho lưu trữ: các tin `content_type = 'text'` **không kèm link** (tin có link đã thuộc tab Liên kết). Cùng quy ước tham số và phân trang với `media` / `files` / `links` / `voices`.

```json
{ "items": [ { "messageId": "m_…", "senderId": "u_…", "text": "…", "createdAt": "…" } ], "nextBefore": null }
```

## GIF (kho ngoài KLIPY)

Tab GIF trong bảng chọn của composer. Backend đứng giữa để khoá API key không lộ ra
client (KLIPY đặt key trong đường dẫn URL) và để mọi lượt gọi đi qua rate-limit chung.
Chưa cấu hình `KLIPY_API_KEY` → mọi endpoint dưới đây trả `503 GIF_DISABLED`, client
tự ẩn tab.

Nguồn: KLIPY thay Tenor — Google đã đóng API Tenor ngày 30/06/2026.

### GET `/api/gifs/config`

`{ "enabled": true }` — client hỏi trước khi hiện tab.

### GET `/api/gifs/trending?page=1&perPage=24`

### GET `/api/gifs/search?q={query}&page=1&perPage=24`

`perPage` ngoài khoảng 8..50 sẽ bị kẹp về biên.

Kết quả được **cache chung 5 phút** (`GifPageCache`, khoá theo trang + từ khoá,
trần 200 bản ghi). Lý do: key KLIPY ở chế độ Testing chỉ cho 100 lượt/giờ, mà mỗi
lần một người mở tab là một lượt gọi. Hai endpoint này không cá nhân hoá nên dùng
chung bản cache là an toàn.

Response chung:

```json
{
  "items": [
    {
      "slug": "hello-hi-662",
      "title": "Hello",
      "previewUrl": "https://static.klipy.com/…/sm.gif",
      "previewWidth": 220,
      "previewHeight": 220
    }
  ],
  "page": 1,
  "hasNext": true
}
```

`previewUrl` là bản nhẹ chỉ để render lưới — **không** phải bản sẽ gửi đi.

### POST `/api/gifs/{slug}/import`

Backend hỏi KLIPY URL file thật theo `slug`, tải về MinIO, rồi trả về đúng shape
`AttachmentDtos.UploadResponse` như upload file thường:

```json
{
  "id": "att_01J…",
  "url": "…presigned GET…",
  "urlExpiresAt": 1754000000000,
  "mime": "image/gif",
  "size": 314884,
  "name": "hello-hi-662.gif",
  "width": 220,
  "height": 220
}
```

Bản được tải là **"sm"** (~220px, vài trăm KB) chứ không phải bản nét nhất: bong bóng
ảnh trong khung chat chỉ rộng vài trăm pixel nên bản "md"/"hd" (cùng độ phân giải,
nặng vài MB) không đẹp hơn mà tốn dung lượng lưu trữ lẫn data người nhận.
`KLIPY_MAX_SEND_BYTES` (mặc định 5 MB) là lưới an toàn cho GIF bất thường.

Client gửi tiếp bằng `attachment.attachmentId` như một tin nhắn ảnh — nhờ vậy xem
trước, chuyển tiếp, tải về, tab media đều dùng lại cơ chế sẵn có, và lịch sử chat
không hỏng nếu KLIPY gỡ GIF.

Client **không** được gửi URL tuỳ ý cho backend tải (chống SSRF): chỉ `slug`, và
backend chỉ tải từ URL do chính KLIPY trả về, sau khi kiểm host resolve ra IP public.

| HTTP | error | khi nào |
|------|-------|---------|
| 404 | GIF_NOT_FOUND | slug không còn trong kho |
| 400 | GIF_TOO_LARGE | file thật vượt trần dung lượng |
| 503 | GIF_SERVICE_UNAVAILABLE | KLIPY lỗi / key sai / hết quota |
| 503 | GIF_DISABLED | chưa cấu hình `KLIPY_API_KEY` |

## Quyền & cấu hình nhóm (feature 029)

Hai endpoint dưới đây chỉ quản lý GIÁ TRỊ cấu hình. Việc THỰC THI nằm ở các
endpoint sẵn có — chúng bắt đầu trả `403 PERMISSION_DENIED` khi cờ tương ứng bị
tắt và người gọi không phải quản trị viên.

### GET `/api/rooms/{roomId}/settings`

Mọi thành viên đọc được (giao diện của họ phụ thuộc vào cấu hình). Nhóm chưa có
hàng cấu hình trong CSDL vẫn trả `200` với bộ mặc định — thiếu hàng nghĩa là
"dùng mặc định", không phải lỗi.

```json
{
  "allowMemberEditProfile": false,
  "allowMemberPin": true,
  "allowMemberCreateNote": true,
  "allowMemberCreatePoll": true,
  "allowMemberSendMessage": true,
  "highlightAdminMessages": true,
  "allowNewMemberReadHistory": true,
  "requireMemberApproval": true
}
```

`allowMemberEditProfile` là cờ duy nhất mặc định `false`: đổi tên và ảnh nhóm vốn
chỉ quản trị viên làm được, mặc định phải tái tạo đúng hành vi đang chạy.

`requireMemberApproval` (feature 037) mặc định `true` cho mọi nhóm, kể cả nhóm
tạo trước khi có cờ — xem mục "Phê duyệt thành viên mới" bên dưới.

Lỗi: `403 NOT_A_MEMBER` (không thuộc nhóm) · `404` (id của DM — DM không có cấu hình).

### PUT `/api/rooms/{roomId}/settings`

Chỉ trưởng và phó nhóm. Ghi **trọn bộ** các cờ, không cập nhật từng phần — hai
quản trị viên sửa cùng lúc thì người ghi sau thắng. Body giống hệt response ở
trên, bảy cờ của 029 bắt buộc.

Ngoại lệ: `requireMemberApproval` được vắng mặt hoặc `null`, khi đó giá trị hiện
tại được **giữ nguyên**. Bản app trước 037 chỉ gửi bảy cờ; coi thiếu là `false`
thì một lần gạt công tắc khác từ bản cũ sẽ âm thầm tắt phê duyệt.

Sau khi ghi, server đẩy `room.settings.updated` lên kênh `chat:room:{roomId}`
mang toàn bộ cấu hình mới. Riêng `allowMemberSendMessage` và
`allowNewMemberReadHistory` khi đổi giá trị còn sinh một tin nhắn hệ thống trong
hàng tin của nhóm.

Lỗi: `400 VALIDATION_FAILED` (thiếu cờ) · `403 NOT_AN_ADMIN` · `404`.

### Tác động lên endpoint sẵn có

Không đổi chữ ký, thêm một nhánh `403 PERMISSION_DENIED`:

| Endpoint | Cờ chi phối |
|---|---|
| `POST /api/rooms/{id}/messages` | `allowMemberSendMessage` |
| `POST /api/chat/messages/forward` (nhóm đích) | `allowMemberSendMessage` |
| `PUT /api/rooms/{id}` | `allowMemberEditProfile` |
| `POST` / `DELETE /api/rooms/{id}/avatar` | `allowMemberEditProfile` |
| `PUT /api/chat/messages/{id}/pin` | `allowMemberPin` |
| `PUT /api/notes/{id}/pin` | `allowMemberPin` |
| `POST /api/notes` · `POST /api/appointments` | `allowMemberCreateNote` |
| `POST /api/polls` | `allowMemberCreatePoll` |

Ngoài ra `senderRole` (`"admin"` | `"member"`) được thêm vào payload tin nhắn của
nhóm ở cả response gửi tin, response lịch sử và sự kiện realtime. Server **luôn**
trả trường này bất kể `highlightAdminMessages`; cờ đó chỉ quyết định client có vẽ
nhãn hay không.

### Kick / đổi vai trò / chặn — luật trưởng & phó nhóm

`DELETE /api/rooms/{id}/members/{userId}`, `PUT /api/rooms/{id}/members/{userId}/role` và
`POST /api/rooms/{id}/blocked-members` chung một luật (SEC-09, trước đây chỉ đường chặn có):
trưởng nhóm là bất khả xâm phạm, và chỉ trưởng nhóm mới tác động được lên phó nhóm khác.
Phó nhóm vẫn tự hạ mình xuống thành viên được.

| HTTP | error | Khi nào |
|------|-------|---------|
| 400 | `CANNOT_KICK_OWNER` / `CANNOT_BLOCK_OWNER` | Mục tiêu là trưởng nhóm |
| 400 | `CANNOT_CHANGE_OWNER_ROLE` | Đổi vai trò trưởng nhóm (kể cả tự đổi) — phải chuyển quyền trưởng nhóm |
| 403 | `ADMIN_CANNOT_KICK_ADMIN` / `ADMIN_CANNOT_BLOCK_ADMIN` / `ADMIN_CANNOT_CHANGE_ADMIN_ROLE` | Phó nhóm tác động lên phó nhóm khác |

Kick / chặn / rời nhóm xong, server cắt người đó khỏi `chat:room:{id}` và `typing:room:{id}`
qua Server API `unsubscribe` của Centrifugo (sau commit). Token kênh sống
`CENTRIFUGO_TOKEN_TTL_MINUTES` (mặc định 15 phút) — trước đây 24 giờ (SEC-10).

Sửa / huỷ nhắc hẹn và đóng bình chọn: người tạo phải **còn** là thành viên — người đã bị đá
hoặc đã rời nhận `403 NOT_A_MEMBER` (SEC-12).

Khi `allowNewMemberReadHistory` bị tắt, các endpoint đọc nội dung (lịch sử, nhảy
tới tin, danh sách ghim, bảng tin ghi chú/bình chọn/nhắc hẹn, bản xem trước ở
danh sách hội thoại, kho media/tệp/liên kết) trả **ít hơn** trước với thành viên
mới: chỉ nội dung từ mốc tham gia gần nhất của họ trở đi. Trích dẫn trả lời trỏ
tới tin cũ cũng bị gỡ. Các lối không phải "đọc" cũng theo cùng mốc: cấp lại link
tải tệp chỉ nằm trong tin cũ → `403`, chuyển tiếp / lưu vào My Documents một tin
cũ → `404` như tin không tồn tại.

---

## Phê duyệt thành viên mới (feature 037)

Mọi thành viên thêm được người vào nhóm. Người thêm là trưởng/phó nhóm, hoặc cờ
`requireMemberApproval` đang tắt → người được chọn vào thẳng. Thành viên thường
thêm khi cờ bật → mỗi người thành một yêu cầu chờ duyệt, chưa là thành viên,
không thấy nhóm và không nhận thông báo gì cho tới khi được duyệt.

Contract đầy đủ: `specs/037-room-join-approval/contracts/room-join-requests-api.yaml`.

### POST `/api/rooms/{roomId}/member-additions`

Body `{ "memberIds": ["u_…"] }` (1–99 người). Response:

```json
{
  "added": [ /* RoomMemberDto — người đã vào thẳng */ ],
  "pendingUserIds": ["u_…"],
  "skippedUserIds": ["u_…"]
}
```

- `pendingUserIds` gồm cả người đã chờ từ trước (đề xuất lại không tạo yêu cầu
  thứ hai, giữ người đề xuất gốc).
- `skippedUserIds`: với thành viên thường, người bị chặn khỏi nhóm và tài khoản
  đã khoá bị bỏ qua thay vì làm hỏng cả lô. Cố ý không nêu lý do để không lộ
  danh sách chặn. Trưởng/phó nhóm thêm người bị chặn thì vẫn là bỏ chặn và thêm
  thẳng như trước.

Lỗi: `400 MEMBER_ALREADY_EXISTS` · `400 MEMBER_NOT_ADDABLE` (không còn ai sau
khi bỏ qua) · `400 MEMBER_LIMIT_EXCEEDED` · `400 INVALID_MEMBER` ·
`403 NOT_A_MEMBER` · `404`.

### POST `/api/rooms/{roomId}/members` — deprecated

Cùng logic với `member-additions` nhưng chỉ trả mảng `RoomMemberDto` của người
vào thẳng, đúng hình dạng cũ, để bản app trước 037 không vỡ. Từ 037 endpoint này
**không còn** trả `403 NOT_AN_ADMIN` cho thành viên thường: họ nhận `200` với
mảng rỗng khi người được chọn vào hàng chờ.

### GET `/api/rooms/{roomId}/join-requests`

Mọi thành viên đọc được (màn thêm thành viên cần đánh dấu "Đang chờ duyệt"). Cũ
nhất trước.

```json
[{
  "userId": "u_…", "username": "…", "displayName": "…", "avatar": null,
  "accountActive": true,
  "requestedById": "u_…", "requestedByName": "…",
  "requestedAt": "2026-09-25T02:30:00Z"
}]
```

### POST `/api/rooms/{roomId}/join-requests/{userId}/approve`

Chỉ trưởng/phó nhóm. Người được đề xuất vào nhóm như được thêm thẳng (sự kiện
`room.member_added`, `room.joined`, push "được thêm vào nhóm"), thời điểm tham
gia là lúc duyệt. Tin hệ thống: `<@người duyệt> đã duyệt <@người mới> vào nhóm
theo đề xuất của <@người đề xuất>`. Trả `RoomMemberDto`.

Lỗi: `400 MEMBER_LIMIT_EXCEEDED` (yêu cầu vẫn còn) · `400 ACCOUNT_INACTIVE` ·
`403 NOT_AN_ADMIN` · `409 JOIN_REQUEST_ALREADY_HANDLED` (quản trị viên khác đã
xử lý, hoặc yêu cầu không tồn tại).

### DELETE `/api/rooms/{roomId}/join-requests/{userId}`

Chỉ trưởng/phó nhóm. Từ chối: không ai nhận thông báo, không có tin hệ thống.
`204`. Lỗi: `403 NOT_AN_ADMIN` · `409 JOIN_REQUEST_ALREADY_HANDLED`.

### Realtime qua kênh `chat:room:{roomId}`

| type | payload | khi nào |
|---|---|---|
| `room.join_request.created` | `roomId`, `userId`, `requestedBy` | có yêu cầu **mới** |
| `room.join_request.resolved` | `roomId`, `userId`, `outcome` (`approved` \| `rejected` \| `cancelled`) | yêu cầu rời hàng chờ: duyệt, bị quản trị viên thêm thẳng (`approved`), từ chối, người đó bị chặn (`cancelled`) |

Giải tán nhóm xoá mọi yêu cầu chờ, không phát `resolved` riêng (`room.deleted` đã đủ).

---

## Giải tán nhóm

### DELETE `/api/rooms/{roomId}`

Chỉ **trưởng nhóm** (người đang giữ `createdBy`). Phó nhóm cũng nhận
`403 NOT_ROOM_OWNER` — vai trò quản trị viên là chưa đủ, vì thao tác này không có
đường hoàn tác từ ứng dụng.

Trả `204` không body. Trong một transaction, server:

1. đánh dấu `conversations.deleted_at` — nhóm biến mất khỏi mọi đường đọc;
2. xoá mềm toàn bộ tin nhắn của nhóm (job dọn rác xử lý sau, theo cùng chính
   sách giữ dữ liệu như tin đã xoá khác);
3. gỡ mọi đánh dấu "tin nhắn quan trọng" trỏ vào nhóm — của **mọi** thành viên,
   vì màn hình đó đọc theo `messageId` chứ không qua hội thoại;
4. gỡ mọi ghim của nhóm;
5. huỷ mọi nhắc hẹn còn `active` — bộ hẹn giờ quét theo trạng thái nhắc hẹn, nếu
   không huỷ nó vẫn đẩy push cho một nhóm đã biến mất.

Sau đó phát `room.deleted` trên **hai** đường: kênh nhóm `chat:room:{roomId}` (đẩy
người đang mở nhóm ra ngoài) và kênh cá nhân `system:{userId}` của từng thành
viên tại thời điểm giải tán (người đang ở danh sách hội thoại chưa chắc đã đăng
ký kênh nhóm). Client khử trùng bằng cách nạp lại danh sách từ REST.

```json
{ "type": "room.deleted", "roomId": "c_...", "at": 1754200000000 }
```

Bản sao trong **kho cá nhân** của từng người KHÔNG bị xoá: lưu vào kho là sao
chép tin nhắn, nên nó thuộc về người đã lưu chứ không thuộc về nhóm.

Lỗi: `403 NOT_ROOM_OWNER` · `404` (nhóm không tồn tại hoặc đã giải tán — gọi lần
thứ hai rơi vào nhánh này).

---

## Bản quyền on-premise

### GET `/api/license/status`

Trạng thái bản quyền của máy chủ, dùng để vẽ dải cảnh báo hết hạn. Mọi người dùng đã
đăng nhập đều gọi được.

```json
{
  "enforced": true,
  "status": "EXPIRING_SOON",
  "customerName": "CongTyABC",
  "expiresAt": "2026-09-03T04:35:03Z",
  "graceEndsAt": "2026-09-10T04:35:03Z",
  "daysUntilExpiry": 5,
  "daysUntilShutdown": 12,
  "maxUsers": 200,
  "currentUsers": 37
}
```

| Field | Ý nghĩa |
|---|---|
| `enforced` | `false` khi chạy từ mã nguồn → client không hiển thị gì |
| `status` | `NOT_ENFORCED` · `ACTIVE` · `EXPIRING_SOON` (còn ≤ 7 ngày) · `GRACE` (quá hạn, đang trong 7 ngày ân hạn) |
| `daysUntilExpiry` | Ngày còn lại tới hạn; `0` khi đã quá hạn |
| `daysUntilShutdown` | Ngày còn lại trước khi máy chủ dừng hẳn |

Chi tiết vòng đời license: [on-premise-license.md](on-premise-license.md).

---

## Cập nhật ứng dụng

App không tự cập nhật được trên bất kỳ nền tảng nào, nên hai endpoint dưới đây là cách
duy nhất để người dùng biết mình đang chạy bản cũ.

### GET `/api/app/latest-version`

**Không cần token** — app quá cũ phải báo được ngay ở màn đăng nhập.

| Tham số | Bắt buộc | Ý nghĩa |
|---|---|---|
| `platform` | có | `android` · `ios` · `windows` · `macos` · `linux` · `web` |
| `currentVersionCode` | có | versionCode của bản đang chạy — phần sau dấu `+` trong `pubspec.yaml` |

Trả `204 No Content` khi nền tảng đó chưa công bố bản nào. Ngược lại:

```json
{
  "platform": "android",
  "latestVersionName": "1.1.0",
  "latestVersionCode": 3,
  "updateAvailable": true,
  "updateRequired": false,
  "downloadUrl": "https://tai.example.com/sync.apk",
  "releaseNotes": "Sửa lỗi gửi ảnh trên Windows",
  "publishedAt": "2026-08-24T08:12:00Z"
}
```

| Field | Ý nghĩa |
|---|---|
| `updateAvailable` | Có bản mới hơn bản đang chạy |
| `updateRequired` | Bản đang chạy thấp hơn `minSupportedVersionCode` → người dùng **không** tắt được dải thông báo |
| `downloadUrl` | `null` với iOS (chỉ đi qua TestFlight/App Store) → client ẩn nút tải |

Phép so sánh do backend làm, không phải client: bản app cũ mang theo quy tắc của thời
điểm nó được build và không sửa được nữa.

### POST `/api/app/releases`

Công bố một bản phát hành. **Chỉ admin.**

```json
{
  "platform": "windows",
  "versionName": "1.1.0",
  "versionCode": 3,
  "minSupportedVersionCode": 0,
  "downloadUrl": "https://tai.example.com/SYNC-Setup-1.1.0.exe",
  "releaseNotes": "Sửa lỗi gửi ảnh"
}
```

Lỗi có thể gặp:

| Mã | Khi nào |
|---|---|
| `409 CONFLICT` | `versionCode` đó đã công bố cho cùng nền tảng |
| `400 VALIDATION_FAILED` | `minSupportedVersionCode` > `versionCode`, hoặc `platform` không hợp lệ |
| `403 FORBIDDEN` | Người gọi không phải admin đang hoạt động |

Đặt `minSupportedVersionCode` > 0 khi backend đổi API kiểu phá vỡ tương thích — đây là
lối duy nhất chặn được bản app cũ tiếp tục gọi API đã đổi.

Công bố bản **android** hoặc **ios** sẽ xếp hàng một tác vụ nền đẩy push
`type=app_update` tới đúng những máy đang chạy bản cũ hơn (`device_tokens.app_version`).
Windows/macOS/Linux/Web **không** có FCM nên không nhận được push — người dùng những nền
tảng đó chỉ thấy dải thông báo khi mở app.

`POST /api/devices/register` nhận thêm trường tuỳ chọn `appVersion` (versionCode của máy)
để phục vụ việc lọc này. Bản app cũ không gửi trường này → coi như lạc hậu. `platform` chỉ nhận
`android` hoặc `ios` (khớp CHECK V77); giá trị khác → `400 VALIDATION_FAILED`.

### Token VoIP của iPhone (đổ chuông cuộc gọi khi app đã tắt)

iOS chỉ đánh thức một app đã tắt để đổ chuông khi push đi qua kênh VoIP (PushKit), kênh đó
dùng token riêng. iPhone gửi token này kèm lần đăng ký thiết bị:

```json
POST /api/devices/register
{
  "token": "<token FCM>",
  "platform": "ios",
  "appVersion": 7,
  "voipToken": "a1b2c3…"
}
```

```json
200 OK
{ "voipPushEnabled": true }
```

- `voipToken` — tuỳ chọn, chuỗi hex 32–200 ký tự; sai dạng → `400 VALIDATION_FAILED`. Bỏ
  trống nghĩa là "lần này không gửi", token đã lưu vẫn được giữ (PushKit cấp token muộn hơn
  FCM). Gửi kèm từ `platform` khác `ios` thì bị bỏ qua.
- Token VoIP nằm trên chính dòng thiết bị của token FCM (`device_tokens.voip_token`, V81):
  `POST /api/devices/unregister`, đá phiên, khoá tài khoản gỡ luôn khả năng đổ chuông.
  Một token VoIP chỉ thuộc về một dòng — đăng ký lại từ máy đã cài lại app sẽ gỡ nó khỏi
  dòng cũ.
- `voipPushEnabled` — máy chủ đã cấu hình APNs (`APNS_KEY_BASE64`, `APNS_KEY_ID`,
  `APNS_TEAM_ID`) hay chưa. `true` thì cuộc gọi đến trên iPhone do màn hình cuộc gọi của hệ
  thống (CallKit) đổ chuông; `false` thì app tự đổ chuông và chỉ khi đang mở. Bản app cũ bỏ
  qua thân phản hồi này.

Payload push VoIP và hành vi phía iPhone:
[specs/018-call-background-ring/contracts/call-push.md](../specs/018-call-background-ring/contracts/call-push.md) mục 5.

---

## Trạng thái hoạt động (feature 036)

Nguồn chân lý duy nhất cho chấm xanh "Đang hoạt động" và dòng "Truy cập N phút trước".
Máy khách KHÔNG tự suy trạng thái từ tín hiệu realtime của riêng nó — mỗi máy nhận một
tập tín hiệu khác nhau nên hai máy cùng nhìn một người sẽ cho hai kết quả khác nhau.

Backend quét Centrifugo mỗi 20 giây bằng một lệnh `channels` với mẫu `system:*`, ghi mốc
"lần cuối còn hoạt động" vào bộ nhớ tiến trình. Không chạm Postgres, không dùng Redis.

### GET `/api/presence?userIds=u_a,u_b,u_c`

Tối đa 200 id mỗi lần (`app.presence.max-batch-size`). Id trùng được khử.

```json
{
  "items": [
    { "userId": "u_a", "online": true,  "lastActiveAt": "2026-09-22T09:15:22Z" },
    { "userId": "u_b", "online": false, "lastActiveAt": "2026-09-22T09:10:12Z" },
    { "userId": "u_c", "online": false, "lastActiveAt": null }
  ],
  "serverTime": "2026-09-22T09:15:30Z"
}
```

- `online` — `true` khi mốc gần nhất nằm trong khoảng ân hạn (`app.presence.online-window-seconds`,
  mặc định 60s). Khoảng này cũng chính là thứ giữ cho người bấm home rồi quay lại không bị
  nhấp nháy sang "đã rời đi".
- `serverTime` — giờ máy chủ lúc trả lời. Máy khách dùng để bù lệch đồng hồ thiết bị khi
  tính "Truy cập N phút trước"; thiếu bước này thì máy chạy nhanh 10 phút sẽ hiện
  "Truy cập 10 phút trước" cho người **đang online**.

**Riêng tư — hai trường hợp cố ý không phân biệt được**: chỉ người có ít nhất một hội thoại
chung với người gọi mới được trả trạng thái thật. Người không có quan hệ trả về
`{"online": false, "lastActiveAt": null}` — **giống khít** người chưa từng hoạt động.
Không trả 403, không có mã lỗi riêng, không trường nào để phân biệt. Phân biệt được chính
là kênh rò rỉ cần chặn.

Lỗi: `400 VALIDATION_FAILED` khi thiếu `userIds` hoặc vượt trần; `401` khi thiếu token.

## Lịch họp

### POST `/api/meetings` · POST `/api/tasks`

Tạo cuộc họp / nhiệm vụ. Từ 2026-09-27 (SEC-25) server kiểm thêm:

| HTTP | error | Khi nào |
|------|-------|---------|
| 403 | `NOT_A_MEMBER` | Có `conversationId` nhưng người tạo không phải thành viên hội thoại đó |
| 400 | `INVALID_PARTICIPANT` | (họp) Có người trong `participantUserIds` không tồn tại |
| 400 | `INVALID_ASSIGNEE` | (nhiệm vụ) `assigneeId` không tồn tại |
| 400 | `VALIDATION_FAILED` | Mô tả > 2000 ký tự, địa điểm > 255, quá 100 người được mời |

### PUT `/api/meetings/{id}/status?status=accepted|declined|pending`

Phản hồi lời mời họp. Chỉ **người tạo** hoặc **người đã được mời** gọi được;
người khác nhận `404` giống hệt cuộc họp không tồn tại (không lộ tiêu đề, nội
dung, danh sách người tham gia, và không tự chèn được mình vào cuộc họp).

| HTTP | error | Khi nào |
|------|-------|---------|
| 400 | `INVALID_STATUS` | `status` ngoài ba giá trị trên |
| 404 | `NOT_FOUND` | Cuộc họp không tồn tại, hoặc người gọi không được mời |

---

## Quy ước lỗi

```json
{
  "error": "INVALID_CREDENTIALS",
  "message": "Username or password is incorrect",
  "traceId": "..."
}
```

| HTTP | error |
|------|-------|
| 400 | VALIDATION_FAILED |
| 401 | UNAUTHENTICATED |
| 403 | FORBIDDEN |
| 404 | NOT_FOUND |
| 405 | METHOD_NOT_ALLOWED |
| 409 | CONFLICT |
| 413 | PAYLOAD_TOO_LARGE |
| 415 | UNSUPPORTED_MEDIA_TYPE |
| 500 | INTERNAL_ERROR |

Lỗi phía client mà Spring tự nhận ra — JSON hỏng, tham số sai kiểu, thiếu header, đường dẫn
không tồn tại, sai method, sai Content-Type, tệp vượt trần multipart — trả đúng mã 4xx ở trên
(`VALIDATION_FAILED` với message "Yêu cầu không hợp lệ."), **không** còn rơi xuống 500 kèm stack
trace mức ERROR như trước 2026-09-27 (SEC-17).

**`message` của lỗi 500 luôn là câu cố định** ("Hệ thống đang gặp sự cố, vui lòng
thử lại sau.") — backend KHÔNG trả `exception.getMessage()` ra client: chuỗi đó
là ngôn ngữ của lập trình viên (tên bảng, tên class, "null"), người dùng đọc chỉ
hoang mang còn kẻ tấn công lại đọc được cấu trúc bên trong. Muốn biết lỗi thật
thì tra `traceId` trong log backend (xem mục dưới). Lỗi nghiệp vụ (`ApiException`,
4xx) vẫn giữ nguyên `message` — đó là câu cố ý viết cho người dùng, nên viết bằng
tiếng Việt, đủ nghĩa khi đứng một mình trên màn hình.

### Truy vết request (`traceId` / `X-Request-Id`)

Mọi response — thành công lẫn lỗi — đều mang header `X-Request-Id`; response lỗi
lặp lại chính mã đó ở trường `traceId`. Mã này xuất hiện trong mọi dòng log của
backend, nên người vận hành lấy trọn chuỗi xử lý của một request bằng:

```bash
docker logs app_chat_backend 2>&1 | grep 01K2R8QW5V3YHD6NBEXAMPLE
```

Client có thể tự đặt `X-Request-Id` khi gửi để nối nhiều request cùng một thao
tác; server chỉ giữ lại mã gồm chữ, số, `-` và `_`, tối đa 64 ký tự, còn lại tự
sinh ULID mới.

Riêng nhóm (feature 029): `403 PERMISSION_DENIED` nghĩa là hành động bị **cấu
hình nhóm** chặn, khác với `403 NOT_AN_ADMIN` (thiếu vai trò) và `403
NOT_A_MEMBER` (không thuộc nhóm). `message` nói rõ cờ nào đang tắt.
