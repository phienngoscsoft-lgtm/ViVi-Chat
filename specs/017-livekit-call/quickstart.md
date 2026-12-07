# Quickstart: 017-livekit-call (dev local)

## 1. Sinh secret & cấu hình env

```bash
# .env (dev) — thêm:
LIVEKIT_API_KEY=devkey
LIVEKIT_API_SECRET=$(openssl rand -hex 32)   # ≥ 32 bytes
LIVEKIT_WS_URL=ws://localhost:7880            # URL client kết nối (dev không TLS)
LIVEKIT_API_URL=http://localhost:7880         # URL backend gọi RoomService/webhook verify
```

`.env.example` có mẫu đầy đủ. Prod dùng `wss://chat.sync.greentomatoes.online/livekit`
(qua nginx).

## 2. Chạy hạ tầng

```bash
make up          # centrifugo + redis + postgres + minio + livekit (service mới)
docker compose -f docker-compose.dev.yml logs -f livekit   # xem log LiveKit
```

Kiểm tra LiveKit sống: `curl http://localhost:7880` → HTTP 200 (`OK`).

## 3. Chạy backend + frontend

```bash
make backend     # :8080 — đọc LIVEKIT_* từ env
make frontend    # flutter run -d chrome
```

## 4. Smoke test luồng gọi (2 client)

1. Mở 2 trình duyệt (hoặc chrome + iPhone) đăng nhập 2 tài khoản có DM với nhau.
2. Client A bấm nút gọi thoại trên AppBar chat → A thấy "đang đổ chuông".
3. Client B thấy overlay cuộc gọi đến trong ≤ 3s → bấm nghe.
4. Nói chuyện 2 chiều; thử mute, bật camera, (mobile) loa ngoài.
5. Một bên kết thúc → cả hai thoát màn hình gọi, luồng chat hiện bubble
   "Cuộc gọi thoại · 0:xx".
6. Test nhỡ: A gọi, B không bấm gì 60s → A thấy "không trả lời", B thấy "Cuộc gọi nhỡ".
7. Test đa thiết bị: B đăng nhập thêm tab thứ 2 → cả 2 tab đổ chuông, nghe ở tab 1
   → tab 2 tắt chuông.
8. Test nhóm: phòng 3 thành viên, A gọi → B, C đổ chuông + banner trong phòng;
   C vào sau khi B đã vào; lần lượt rời → người cuối rời thì có bubble tổng kết.

## 5. Test tự động

```bash
make backend-test    # gồm CallControllerIT, LivekitWebhookControllerIT (cần Postgres chat_test)
make frontend-test   # parse event call.*, call_controller, bubble call
```

## 6. Troubleshooting

| Triệu chứng | Nguyên nhân thường gặp |
|---|---|
| Join room được nhưng không có tiếng/hình | UDP 7882 chưa mở firewall, hoặc `use_external_ip` phát hiện sai IP → khai `rtc.node_ip` tĩnh trong `livekit/config.yaml` |
| Web không xin được mic/camera | Web cần secure context — dev localhost OK, LAN IP thì không; dùng localhost hoặc TLS |
| Backend không nhận webhook | `webhook.urls` trong `livekit/config.yaml` phải trỏ `http://backend:8080/api/livekit/webhook` (tên service trong compose, dev local thì `http://host.docker.internal:8080`) |
| Đổ chuông không tới | Xem Centrifugo admin (:8000) — kênh `system:<userId>` có publish `call.invite` không |
