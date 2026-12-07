# Kiến trúc tổng thể

## Sơ đồ thành phần

```
┌──────────────────┐        REST/HTTPS         ┌──────────────────────┐
│                  │  /api/auth/login          │                      │
│  Flutter Client  │ ───────────────────────▶ │  Spring Boot Backend │
│  (mobile/web)    │  /api/chat/dm/...        │  chat-backend :8080  │
│                  │ ◀─────────────────────── │  (JWT, REST, audit)  │
└────────┬─────────┘   JWT app + JWT cent      └──────────┬───────────┘
         │ WebSocket / SSE                                │ HTTP API
         │ Subscribe kênh chat:*                          │ /api/publish
         │                                                ▼
         │                                       ┌──────────────────┐
         └─────────────────────────────────────▶│    Centrifugo    │
                  realtime push                  │     :8000        │
                                                 └─┬───────┬────────┘
                                                   │       │
                                            ┌──────▼─┐  ┌──▼────────┐
                                            │ Redis  │  │ Postgres  │
                                            │ (eng)  │  │ (history) │
                                            └────────┘  └───────────┘
```

## Các thành phần

### 1. Spring Boot Backend (`chat-backend/`)
- **Vai trò**: nguồn sự thật cho user/message, phát hành JWT app và JWT Centrifugo, audit và lưu lịch sử.
- **Stack**: Java 17, Spring Boot 3.3.5, Spring WebMVC + WebFlux (gọi Centrifugo bằng `WebClient`), JJWT, Lombok.
- **Cổng**: 8080.
- **Phụ thuộc**: Centrifugo HTTP API, (sau này) Postgres.

### 2. Centrifugo (`centrifugo/`)
- **Vai trò**: server realtime — quản lý kết nối WebSocket, kênh, history ngắn hạn, presence, join/leave.
- **Cổng**: 8000 (client + HTTP API + admin).
- **Auth**: HMAC SHA256 JWT, secret chia sẻ với backend (`hmac-secret`).
- **Namespace `chat`**: presence + history 24h, 100 message gần nhất, force_recovery.

### 3. Flutter Frontend (`chat_frontend/`)
- **Vai trò**: UI chat đa nền tảng (Android/iOS/Web/Desktop).
- **Stack đề xuất**: Riverpod, freezed, go_router, package `centrifuge` (Dart client chính thức), `http`/`dio`.
- **Luồng đăng nhập**:
  1. POST `/api/auth/login` → nhận JWT app.
  2. GET `/api/centrifugo/token` (kèm Bearer) → nhận JWT Centrifugo.
  3. Kết nối Centrifugo WebSocket với JWT đó, subscribe các kênh.

## Luồng gửi tin nhắn (đề xuất giai đoạn 1)

```
Client A              Backend                Centrifugo            Client B
   │                     │                        │                    │
   │ POST /dm/{B}/msg    │                        │                    │
   ├────────────────────▶│                        │                    │
   │                     │ persist (Postgres)     │                    │
   │                     │ (giai đoạn 2)          │                    │
   │                     │ POST /api/publish      │                    │
   │                     ├──────────────────────▶ │                    │
   │                     │                        │ push to subscribers│
   │                     │                        ├───────────────────▶│
   │ 200 OK              │                        │                    │
   │◀────────────────────┤                        │                    │
```

> Lý do publish qua backend thay vì cho client publish trực tiếp: kiểm soát quyền, lưu lịch sử, kiểm duyệt nội dung, tránh giả mạo người gửi. Khi đã có RPC proxy của Centrifugo có thể chuyển sang client-publish + proxy-publish.

## Quyết định kiến trúc (ADR ngắn)

- **Tại sao Centrifugo?** Có sẵn presence/history/recovery, scale ngang dễ, không cần tự build WebSocket layer.
- **Tại sao Spring Boot, không Node/Go?** Hệ sinh thái đầy đủ cho auth/JPA/validation, team quen Java.
- **Tại sao Flutter?** Một codebase chạy mobile + web + desktop, đủ cho app chat cá nhân.
- **Tại sao publish qua backend (giai đoạn 1)?** Đơn giản, kiểm soát; có thể chuyển sang proxy mode sau.
- **Tại sao LiveKit cho gọi thoại/video (feature 017)?** SFU self-host một container, Flutter SDK chính thức (iOS/Android/Web), TURN embedded, mô hình access token JWT giống hệt Centrifugo — một codepath cho cả 1-1 lẫn nhóm (≤8 người). Control-plane (mời/đổ chuông/kết cục) do backend làm chủ và publish qua Centrifugo; LiveKit thuần media plane. Media UDP đi thẳng port 7882 (+7881/tcp fallback, 3478/udp TURN), KHÔNG qua nginx; signal WebSocket qua nginx `/livekit/`. Chi tiết: [specs/017-livekit-call/research.md](../specs/017-livekit-call/research.md).
- **Tại sao `flutter_callkit_incoming` + FCM cho đổ chuông khi app không mở (feature 018, Android)?** Backend không đổi vòng đời cuộc gọi — chỉ thêm `CallPushHandler` tiêu thụ sự kiện outbox `call.invite`/`call.ring.stop` sẵn có và gửi FCM data-only priority HIGH (tái dùng toàn bộ hạ tầng `notification/`). Package cung cấp sẵn UI cuộc gọi full-screen/heads-up mà không cần Telecom ConnectionService (nặng, nhiều issue OEM) và hỗ trợ sẵn CallKit iOS cho giai đoạn sau. Chống chuông ma bằng guard 2 lớp phía client (timestamp ≤60s + `GET /api/calls/{id}`) + timeout hiển thị local. iOS cần VoIP push qua APNs (tài khoản Apple Developer trả phí) — chưa làm. Chi tiết: [specs/018-call-background-ring/research.md](../specs/018-call-background-ring/research.md).
- **Tại sao mốc trạng thái hoạt động giữ trong bộ nhớ tiến trình, không dùng Redis (feature 036)?** Backend **không có sẵn client Redis nào** — Redis trong compose là của Centrifugo, và đang bị siết `maxmemory 256mb` + tắt RDB có chủ ý. Thêm một phụ thuộc hạ tầng, một khối cấu hình và một chế độ hỏng mới để lưu bảng băm vài chục KB là cái giá không đáng. Mất mốc khi khởi động lại chỉ làm hiển thị lùi về "Không hoạt động", không gây lỗi. **Ràng buộc đã biết**: chỉ đúng khi backend chạy **một tiến trình** (hiện tại: `container_name: app_chat_backend_prod`, không có `replicas`). Chạy nhiều tiến trình sẽ làm trạng thái phân kỳ — lúc đó tách interface và cắm kho chia sẻ, chưa cài sẵn hôm nay. Nguồn online lấy từ một lệnh `channels` với mẫu `system:*`: mỗi client đăng ký kênh `system:<userId>` ngay khi kết nối nên đó là chỉ báo online tin cậy, không phụ thuộc danh sách hội thoại của từng máy. Chi tiết: [specs/036-presence-status-sync/research.md](../specs/036-presence-status-sync/research.md).

## Bảo mật

- JWT app: HS256, TTL ngắn (vd 1h), refresh token TTL dài.
- JWT Centrifugo: HS256, TTL ≤ 24h (config hiện tại).
- HMAC secret và API key Centrifugo phải đọc từ env, KHÔNG commit. Hiện tại đang là placeholder `my-secret-key-doi-thanh-cua-ban`.
- CORS production: chỉ origin của frontend, không `*`.
- Centrifugo `allow_publish_for_client` nên đặt `false` ở namespace `chat` khi backend đảm nhận publish.

## Mở rộng

- Engine Redis cho Centrifugo khi scale > 1 instance.
- Postgres + Kafka cho event sourcing (giai đoạn xa).
- Object storage (S3/MinIO) cho file đính kèm.
