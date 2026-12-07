# Quickstart — Kiểm thử chia sẻ màn hình trong cuộc gọi

Feature **chỉ frontend** (Flutter) + entitlement macOS. Không cần khởi động lại backend/Centrifugo/LiveKit cho phần này (chỉ cần chúng đang chạy như mọi cuộc gọi).

## Chuẩn bị

```bash
make up                      # hạ tầng (nếu chưa chạy)
make backend                 # :8080 (nếu chưa chạy)
cd chat_frontend && flutter pub get
```

Chạy client theo nền tảng cần thử:

```bash
flutter run -d chrome        # Web — người trình bày P1
flutter run -d macos         # macOS desktop — người trình bày P2
flutter run -d windows       # Windows desktop — người trình bày P2
flutter run -d <android|ios> # điện thoại — CHỈ để kiểm chứng "xem được"
```

## Test tự động

```bash
cd chat_frontend
flutter test test/services/call_screen_share_test.dart \
             test/services/call_data_channel_test.dart \
             test/features/call/screen_share_controls_test.dart \
             test/features/call/screen_source_picker_test.dart \
             test/features/call/presentation_layout_test.dart
dart format .
```

## Kịch bản kiểm thử thủ công (DoD #4 — bắt buộc, đa thiết bị)

Gọi giữa **2+ thiết bị** cùng một cuộc gọi nhóm/DM.

### KB1 — Chia sẻ từ Web, điện thoại xem (US1)
1. Máy A (Chrome) và điện thoại B vào cùng cuộc gọi.
2. A bấm **Chia sẻ màn hình** → hộp thoại trình duyệt hiện → chọn một cửa sổ.
3. **Kỳ vọng**: B (điện thoại) thấy nội dung cửa sổ ở ô lớn ≤3s, camera mọi người xuống thumbnail (SC-002). B **không** có nút chia sẻ (SC-004).
4. A bấm **Dừng chia sẻ** → cả hai về bố cục thường ≤3s, không tàn dư (SC-003).
5. Lặp lại nhưng A dừng bằng **thanh điều khiển của trình duyệt** → app A vẫn reset đúng (FR-007).

### KB2 — Chia sẻ từ desktop native + chọn nguồn (US2)
1. Máy A chạy `-d macos` (hoặc `-d windows`), thiết bị B bất kỳ.
2. A bấm **Chia sẻ màn hình** → **UI chọn nguồn của app** hiện danh sách màn hình/cửa sổ kèm thumbnail.
3. Chọn một mục → B thấy nội dung ở ô lớn.
4. **macOS chưa cấp quyền**: lần đầu bấm chia sẻ → app hướng dẫn mở *System Settings › Privacy & Security › Screen Recording* (FR-009), không đứng im.

### KB3 — Một người trình bày tại một thời điểm (US3)
1. Cuộc gọi ≥3 người; A đang chia sẻ.
2. B bấm chia sẻ → B thấy cảnh báo "đang có người chia sẻ, thay thế?".
3. B đồng ý → chia sẻ của A **tự dừng**, chia sẻ của B lên ô lớn; chỉ một luồng hiển thị (SC-006).

### KB4 — Override bố cục của người xem
1. Đang có người chia sẻ (bố cục presentation).
2. Người xem C bấm chuyển sang **lưới** → máy C về lưới; **các máy khác không đổi** (override cục bộ, R4).

### KB5 — Người trình bày rời/mất kết nối
1. A đang chia sẻ → A cúp máy đột ngột (hoặc tắt app).
2. **Kỳ vọng**: track share biến mất → mọi người tự rời bố cục presentation, không ai kẹt ở màn hình cũ (FR-006).

### KB6 — Guard nền tảng
1. Trên Android/iOS: **không** thấy nút Chia sẻ màn hình (FR-004), nhưng xem được mọi luồng chia sẻ.
2. Trên Web/desktop: **có** nút.

## Ghi chú build desktop
- Xác minh `flutter build macos` / `flutter build windows` chạy (runner đã scaffold sẵn).
- macOS: kiểm tra entitlement camera/microphone trong `macos/Runner/*.entitlements`; quyền Screen Recording là TCC hệ thống (không phải entitlement) — xin khi capture lần đầu.
- Đóng gói/ký ứng dụng để phân phối là việc vận hành riêng, ngoài phạm vi kiểm thử tính năng.
