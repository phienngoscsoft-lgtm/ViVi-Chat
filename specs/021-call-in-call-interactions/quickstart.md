# Quickstart — Nâng cấp tương tác trong cuộc gọi

**Feature**: 021-call-in-call-interactions | **Date**: 2026-07-21

Hướng dẫn chạy & kiểm thử feature. Đây là thay đổi **chỉ frontend** — không cần migration DB, không cần đổi cấu hình backend/LiveKit.

## Chạy môi trường

```bash
make up            # centrifugo + redis (+ postgres/minio) — cho phần chat/auth nền
make backend       # Spring Boot :8080 (cấp token LiveKit)
# LiveKit server: dùng cấu hình dev hiện có (livekit/)
cd chat_frontend && flutter pub get
flutter run -d chrome        # hoặc -d <deviceId> cho Android/iOS
```

> Cần **≥2 client** để kiểm thử realtime: chạy 2 tab Chrome, hoặc 1 web + 1 thiết bị thật.

## Chạy test tự động

```bash
cd chat_frontend
dart format .
flutter test test/services/call_data_channel_test.dart
flutter test test/features/call
flutter test        # toàn bộ
```

## Kịch bản kiểm thử thủ công (map tới Success Criteria)

Chuẩn bị: 2 tài khoản A, B; mở một cuộc gọi nhóm (hoặc 1-1) giữa A và B.

### US1 — Reactions & Giơ tay

1. **Reaction (SC-001)**: A bấm nút Reaction → chọn 👍. Kỳ vọng: emoji bay lên trên ô của A ở **cả A và B**, tắt sau ~2s. Đo: xuất hiện ở B ≤ 1s.
2. **Reaction của mình (FR-008)**: A thấy chính emoji của mình trên ô A ngay khi bấm.
3. **Spam (SC-007)**: A bấm 👍 liên tục ~10 lần nhanh. Kỳ vọng: không tồn đọng vô hạn (≤ ~5 đồng thời/ô), giao diện mượt.
4. **Giơ tay (SC-002)**: A bấm Giơ tay → badge ✋ hiện trên ô A ở cả A và B ≤ 1s; nút A chuyển trạng thái "đang giơ tay".
5. **Panel danh sách (FR-011)**: A và B cùng giơ tay theo thứ tự A→B. Mở panel giơ tay → thấy A trước, B sau.
6. **Hạ tay / rời phòng**: A bấm hạ tay → badge biến mất ở mọi máy. B rời cuộc gọi khi đang giơ tay → B biến mất khỏi panel.

### US2 — Active speaker & chế độ xem

7. **Mặc định lưới (clarify)**: vào cuộc gọi → hiển thị **chế độ lưới** như hiện tại.
8. **Viền speaking nhiều người (SC-003, FR-013)**: A nói → ô A viền sáng ≤1s; A và B cùng nói → **cả hai** ô viền sáng; im lặng → tắt viền.
9. **Chuyển chế độ (SC-004)**: bấm chuyển sang **người nói** → người đang nói nổi trội chiếm ô lớn, người khác xuống thumbnail; đổi người nói → ô lớn đổi theo; chuyển về **lưới** → về bố cục cũ. Không màn hình trống/giật.
10. **Không vỡ layout (SC-005)**: lặp lại kiểm 1-1, nhóm 3, 4, 8 người — bố cục đúng, không mất ô.

### US3 — Phân trang (chuẩn bị nền tảng)

11. **Ngưỡng trang (FR-017)**: tạm hạ `kTilesPerPage` xuống nhỏ (ví dụ 2) để test với 4 người → lưới chia trang, có điều khiển lật, lật trang hiển thị đúng nhóm còn lại, không trùng/sót. Trả `kTilesPerPage` về 6 sau khi kiểm.

### Dọn nợ (FR-019)

12. **Smoke "cuộc gọi thứ 2 im lặng khi app nền"** (làm TRƯỚC khi gỡ log): A gọi B, kết thúc; A gọi B lần 2 khi app B chạy nền → B đổ chuông bình thường. Xác nhận ổn.
13. **Sau khi gỡ log**: build lại, xác nhận không còn dòng `[CALLPUSH]` trong console và luồng nhận cuộc gọi vẫn hoạt động.

## Kiểm chứng "không chạm backend/DB" (SC-006)

- Trong lúc thả reaction/giơ tay: mở tab Network của trình duyệt → **không** có request REST mới tới `:8080` cho các thao tác này.
- Không có bảng/bản ghi mới nào được tạo (feature không có migration).

## Definition of Done (đối chiếu constitution)

- [ ] `flutter test` xanh (unit codec + widget test giơ tay/reaction/view mode).
- [ ] `dart format .` sạch.
- [ ] Kiểm thử thủ công US1–US3 trên ≥2 client đạt.
- [ ] Không còn log `[CALLPUSH]`.
- [ ] Cập nhật tài liệu chạm tới (`docs-app-chat/roadmap.md` và mục call nếu có).
- [ ] Không secret/log nhạy cảm bị commit.
