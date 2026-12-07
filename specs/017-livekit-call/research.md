# Research: Gọi thoại/video (017-livekit-call)

**Date**: 2026-07-17 | **Plan**: [plan.md](plan.md)

## R1. Media server: LiveKit self-host

- **Decision**: Dùng LiveKit OSS (image `livekit/livekit-server`, pin minor version lúc deploy)
  làm SFU cho cả gọi 1-1 và gọi nhóm. Không dùng P2P thuần cho 1-1.
- **Rationale**:
  - Một codepath duy nhất cho 1-1 và nhóm → ít code hơn, dễ bảo trì (Nguyên tắc IV).
  - Flutter SDK chính thức (`livekit_client`) hỗ trợ đủ iOS/Android/Web — đúng 3 nền tảng
    đã chốt ở Clarifications.
  - Tự host bằng một container, dùng lại Redis sẵn có; TURN embedded — không cần coturn riêng.
  - Mô hình access token JWT giống hệt pattern Centrifugo token đã có trong backend.
- **Alternatives considered**:
  - *WebRTC P2P + coturn cho 1-1*: rẻ băng thông hơn nhưng phải maintain 2 cơ chế khi có
    gọi nhóm → loại.
  - *Jitsi*: UI đóng hộp qua wrapper, không hòa vào app; stack 4-5 container → loại.
  - *mediasoup/Janus/Pion*: không có Flutter SDK chính thức, phải tự viết client layer → loại.
  - *Agora/managed*: đi ngược triết lý self-host của dự án, phát sinh chi phí theo phút → loại.

## R2. Phiên bản & dependency

- **Decision**:
  - Server: image `livekit/livekit-server` (v1.x hiện hành; pin digest/minor khi deploy).
  - Flutter: `livekit_client` ^2.8 (pub.dev).
  - Backend: KHÔNG thêm SDK `io.livekit:livekit-server`. Tự ký access token bằng
    `jjwt 0.12.x` đã có trong dependency tree.
- **Rationale**: access token LiveKit chỉ là JWT HS256 với claim `video` (grant) + `iss` =
  API key, `sub` = identity, `exp`. Ký bằng jjwt ~30 dòng, tránh thêm dependency chỉ để làm
  một việc backend đã làm với Centrifugo (Nguyên tắc IV — không thêm abstraction khi chưa có
  nhu cầu thứ hai; nhu cầu thứ hai xuất hiện khi cần server API như xoá room chủ động — lúc đó
  cân nhắc lại).
- **Alternatives considered**: `io.livekit:livekit-server` 0.13.x — dùng nếu về sau cần gọi
  RoomService API (kick participant, delete room) nhiều; giai đoạn này kick participant khi bị
  xoá khỏi phòng (FR-018) gọi 1 REST endpoint của LiveKit (Twirp `RoomService/RemoveParticipant`)
  bằng RestClient + token admin ký jjwt — vẫn chưa đáng thêm SDK.

## R3. Signaling vòng đời cuộc gọi qua Centrifugo

- **Decision**: Toàn bộ control-plane (mời/đổ chuông/chấp nhận/từ chối/hủy/timeout/kết thúc/
  bận) đi qua backend REST + Centrifugo publish; media-plane đi LiveKit. LiveKit KHÔNG được
  dùng làm kênh signaling mời gọi.
- **Rationale**: Centrifugo đã là kênh realtime tin cậy tới từng user (personal channel);
  backend là nguồn sự thật về quyền thành viên và trạng thái cuộc gọi (FR-008, FR-017).
  Đổ chuông đa thiết bị (FR-021) tự có: mọi thiết bị cùng subscribe personal channel; sự kiện
  `call.accepted`/`call.declined` do backend publish sẽ dừng chuông các thiết bị còn lại.
- **Alternatives considered**: dùng LiveKit webhook/participant events làm signaling — loại vì
  người được mời chưa join room thì LiveKit không biết họ, không đổ chuông được.

## R4. Vòng đời cuộc gọi & trạng thái phía server

- **Decision**: Backend giữ trạng thái cuộc gọi trong Postgres (bảng `calls`,
  `call_participants`) với state machine:
  `RINGING → ACTIVE → ENDED(outcome)` và `RINGING → ENDED(missed|declined|cancelled|busy)`.
  Outcome: `completed | missed | declined | cancelled | busy | disconnected`.
  Timeout đổ chuông 60s và dọn cuộc gọi treo chạy bằng scheduled job trong backend
  (`@Scheduled`, kiểm tra `ring_started_at`).
- **Rationale**: FR-007 (tin nhắn hệ thống 100% cuộc gọi) và FR-008 (busy theo tài khoản) cần
  một nguồn sự thật duy nhất; client không tin được (kill app giữa chừng). LiveKit webhook
  (`participant_joined/left`, `room_finished`) là tín hiệu bổ sung để backend chốt thời lượng
  và kết thúc cuộc gọi khi người cuối rời (FR-015).
- **Alternatives considered**: trạng thái chỉ ở client + Centrifugo presence — loại vì mất
  chuông ma/cuộc gọi treo khi client chết đột ngột (edge case "chuông ma" trong spec).

## R5. Quy ước room & authorization

- **Decision**: Room LiveKit đặt tên `call-<callId>` (callId là UUID do backend sinh khi tạo
  cuộc gọi). Access token chỉ được cấp qua endpoint backend, sau khi kiểm tra: (a) user là
  thành viên conversation/room chat chứa cuộc gọi, (b) cuộc gọi đang RINGING/ACTIVE, (c) số
  người trong cuộc < 8 (FR-016), (d) user không bận cuộc gọi khác (FR-008). Token TTL ngắn
  (~2 phút, đủ để join), grant `roomJoin` đúng 1 room.
- **Rationale**: FR-017 — người ngoài dù biết callId cũng không có token; token ngắn hạn
  giảm cửa sổ lạm dụng. Số người tối đa enforce cả ở backend (khi cấp token) lẫn config
  `max_participants` của room.
- **Alternatives considered**: room theo conversation id (`dm:<id>`) — loại vì một
  conversation có nhiều cuộc gọi theo thời gian, cần tách lịch sử và tránh join lại room cũ.

## R6. LiveKit deployment & network (VPS hiện có)

- **Decision**:
  - Compose: service `livekit` (dev + prod), config `livekit/config.yaml` mount read-only,
    API key/secret qua env từ `.env` (không commit).
  - Signal WebSocket (7880/tcp) đi qua nginx: thêm `location /livekit/` proxy_pass tới
    `livekit:7880` (cùng khuôn block `/connection/websocket` của Centrifugo) → client kết nối
    `wss://chat.sync.greentomatoes.online/livekit`.
  - Media: bật chế độ **TCP/UDP port đơn** — `rtc.tcp_port: 7881` và `rtc.udp_port: 7882`
    (single UDP port muxing) publish thẳng ra host, thay vì dải 50000-50100. Ít cửa firewall
    hơn, đủ cho quy mô cá nhân.
  - `rtc.use_external_ip: true` để LiveKit tự phát hiện IP public của VPS (STUN), fallback
    khai `node_ip` tĩnh nếu phát hiện sai.
  - TURN embedded của LiveKit: bật `turn.udp_port: 3478`; KHÔNG bật turn/tls giai đoạn này
    (client sau nginx TLS + UDP mux thường đủ; bật thêm khi thực tế gặp mạng chặn UDP).
- **Rationale**: giảm thiểu diện tích cấu hình mạng mới — rủi ro lớn nhất của feature; mọi
  giá trị port/URL nằm trong config + env, không hard-code (Nguyên tắc III).
- **Alternatives considered**: dải UDP 50000+ (chuẩn LiveKit cloud-scale) — không cần cho
  ≤8 người; host network mode — loại vì phá cách ly compose hiện có, chỉ dùng nếu UDP mux
  gặp vấn đề thực tế.

## R7. Tin nhắn hệ thống về cuộc gọi trong luồng chat

- **Decision**: Khi cuộc gọi kết thúc (mọi outcome), backend chèn một message với
  content-type mới `call` vào conversation, payload JSON metadata: `callId`, `mediaType`
  (audio/video), `outcome`, `durationSeconds`, `initiatorId`. Client render bubble riêng
  (icon gọi + nhãn "Cuộc gọi thoại · 4:32" / "Cuộc gọi nhỡ"), bấm vào gọi lại.
- **Rationale**: FR-007/SC-004; đi đúng đường ống message hiện có nên tự có realtime,
  unread, preview "tin cuối" (đã có cơ chế nhãn preview theo loại nội dung từ feature trước).
- **Alternatives considered**: bảng lịch sử cuộc gọi riêng + màn hình riêng — loại giai đoạn
  này (thêm UI surface mới không cần thiết); metadata đã nằm trong bảng `calls` nếu sau cần.

## R8. Client media UX (Flutter)

- **Decision**:
  - `livekit_client` quản lý qua một `CallService`/controller trong `features/call/`
    (state Riverpod), widget không đụng trực tiếp SDK.
  - Quyền micro/camera: xin lúc bấm gọi/nghe máy (`permission_handler` nếu chưa có sẵn
    cơ chế); thiếu quyền micro → chặn + hướng dẫn mở Settings (FR-019).
  - Reconnect: dùng cơ chế auto-reconnect sẵn của SDK; UI hiển thị trạng thái
    `connectionState` (FR-012, SC-005). Ngưỡng 30s: backend kết thúc cuộc gọi khi LiveKit
    webhook báo participant disconnected quá 30s không quay lại (job quét).
  - Loa trong/ngoài: API `Hardware.setSpeakerphoneOn` của SDK (FR-011); đổi camera
    trước/sau: `CameraCaptureOptions` switch (FR-010).
  - iOS cần `NSMicrophoneUsageDescription`/`NSCameraUsageDescription`; Android cần
    `RECORD_AUDIO`, `CAMERA`, foreground service type `microphone|camera` khi gọi đang chạy.
- **Rationale**: giữ đúng kiến trúc features → services, SDK bị cô lập sau một service —
  dễ xoá (Nguyên tắc V constitution: dễ xoá).

## R9. Băng thông & giới hạn

- **Decision**: giữ giới hạn 8 người/cuộc gọi (spec); bật simulcast (mặc định SDK) và đặt
  video mặc định 720p→adaptive. Không đặt mục tiêu scale hơn giai đoạn này.
- **Rationale**: worst-case 8 người video: server egress ≈ 8×7×~600kbps ≈ 30-35 Mbps — trong
  khả năng VPS phổ thông; simulcast giảm tải cho client yếu.

## Nguồn tham khảo

- LiveKit self-host docs (config ports, external IP, TURN embedded).
- pub.dev `livekit_client` (^2.8), Maven `io.livekit:livekit-server` (0.13.x — không dùng,
  ghi lại để đối chiếu sau).
- Pattern nội bộ: `centrifugo/` package (token + publish), feature 008/016 (MinIO presigned),
  quy ước message content-type hiện có.
