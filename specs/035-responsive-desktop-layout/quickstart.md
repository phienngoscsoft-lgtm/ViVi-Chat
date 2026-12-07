# Quickstart — kiểm tra 035

## Test tự động

```bash
cd chat_frontend
flutter test test/core/layout/responsive_test.dart \
  test/features/chat/widgets/side_panel_drawer_test.dart \
  test/features/chat/widgets/chat_panes_layout_test.dart \
  test/core/router_test.dart
flutter test   # so số test đỏ với baseline (77) — không được tăng
```

## Smoke tay trên macOS (hoặc web Chrome máy tính)

```bash
cd chat_frontend && flutter run -d macos
```

1. **Cửa sổ ~1400px**: 4 cột; bấm nút thông tin → panel nằm cạnh.
2. **Kéo về ~1000px** khi panel đang mở → panel thành ngăn kéo phủ khung chat, phần chat tối lại; bấm vùng tối → đóng; mở lại, nhấn Esc → đóng.
3. **Mở ngăn kéo thông tin rồi bấm kính lúp** → ngăn kéo chuyển sang tìm kiếm.
4. **Kéo về ~600px** đang ở khung chat, gõ dở một tin → vẫn thấy nav rail + khung chat có nút `<`, tin gõ dở còn nguyên.
5. Rê chuột lên tin → có nút hành động; bôi đen chữ; chuột phải → menu; mở danh sách người thả cảm xúc → hộp thoại, không phải sheet.
6. Bấm `<` → danh sách; mở hội thoại khác → khung chat; kéo rộng ra ~900px → danh sách + chat song song, đúng hội thoại.
7. Ở 600px: bấm tab Lưu trữ / Tài liệu / Quản trị trên nav rail → khung tương ứng hiện, không lỗi tràn.
8. Kéo xuống ~360px → không có sọc vàng-đen tràn nội dung.
9. Mở trình xem ảnh ở 600px → vẫn có mũi tên và sidebar.

## Smoke tay trên Android

10. Mở app trên điện thoại: header xanh, bottom nav, bấm thông tin mở màn riêng — y như trước.
