# Quickstart: Test đổ chuông khi app không mở (Android)

**Feature**: 018-call-background-ring

## 1. Chuẩn bị

- Máy Android thật có Google Play Services (giả lập cũng được nếu image "Google Play").
- Firebase project đã cấu hình như hạ tầng push hiện có (`firebase-service-account.json`
  cho backend, `google-services.json` cho app — không đổi gì thêm).
- Hạ tầng dev: `make up` (Postgres/Centrifugo/LiveKit/Redis) + `make backend`.
- 2 tài khoản: A trên Chrome (`make frontend`), B trên máy Android
  (`flutter run -d <device>` — xem memory/setup cho iPhone/Android thật).

## 2. Kiểm tra push đăng ký

1. Đăng nhập B trên máy Android → log backend có `Registered token` (bảng `device_tokens`
   có dòng platform=android cho B).
2. Nếu backend chạy mock Firebase (không có service account): log sẽ in `[MOCK PUSH]` —
   đủ để test backend, nhưng muốn chuông thật phải có Firebase thật.

## 3. Smoke test (theo Success Criteria)

| # | Kịch bản | Kỳ vọng | SC |
|---|----------|---------|----|
| 1 | Kill app trên B (vuốt khỏi recent). A gọi thoại B | Máy B đổ chuông + màn hình cuộc gọi đến full-screen ≤ 5s, đúng tên/avatar A, nhãn "Cuộc gọi thoại" | SC-001 |
| 2 | Từ màn hình khóa B bấm **Nghe** | App mở, vào màn hình gọi, hai bên nghe nhau ≤ 8s | SC-003 |
| 3 | Lặp lại 1, B bấm **Từ chối** | Chuông tắt ngay; A thấy "bị từ chối" (bubble lịch sử) | US1 |
| 4 | Lặp lại 1, A **hủy sau 3s** | UI cuộc gọi đến trên B tự đóng ≤ 3s | SC-002 |
| 5 | Lặp lại 1, không ai trả lời 60s | Chuông tự tắt; B thấy "Cuộc gọi nhỡ" trong chat + notification tin nhắn nhỡ | US2 |
| 6 | B mở app sẵn (foreground). A gọi B | Chỉ overlay trong app (017) + 1 chuông; KHÔNG có UI callkit chồng | SC-004 |
| 7 | B đăng nhập 2 máy Android, cả 2 kill app. A gọi; nghe trên máy 1 | Máy 2 tắt chuông ngay | US2-3 |
| 8 | Bật máy bay trên B ~2 phút, A gọi rồi hủy; tắt máy bay | B KHÔNG đổ chuông muộn (guard timestamp/status) | SC-005 |
| 9 | A gọi video B (app kill) | UI cuộc gọi đến ghi "Cuộc gọi video"; nghe → xin quyền camera → vào màn hình video | US1-5 |
| 10 | Thu hồi quyền full-screen intent của app (Settings > Apps > Special access, Android 14+) rồi lặp lại 1 | Degrade thành heads-up notification có Nghe/Từ chối, vẫn có chuông | FR-009 |

## 4. Debug nhanh

- Chuông không đổ khi kill: `adb logcat | grep -iE "callkit|fcm|FLTFireMsg"` — xem push có tới
  không; kiểm tra battery optimization của OEM (Settings > Battery > Unrestricted cho app).
- Push tới nhưng không hiện UI: kiểm tra quyền notification + full-screen intent.
- Đổ chuông nhưng bấm Nghe không vào call: xem log `acceptFromPush` — call có thể đã ended (410).
- Backend không gửi: xem log `CallPushHandler`/`[MOCK PUSH]`, bảng `device_tokens` còn token không
  (token chết bị prune tự động).
