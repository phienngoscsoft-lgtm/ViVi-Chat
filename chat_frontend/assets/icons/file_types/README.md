# Logo loại file (Office / PDF)

Thả các file logo CHÍNH HÃNG vào đúng thư mục này với ĐÚNG tên bên dưới. Khi có
file, bubble tin nhắn file trong màn chat sẽ hiển thị logo thật; khi thiếu file
nào thì loại đó tự động fallback về icon vẽ-code (ô vuông màu + chữ) nên app
không bao giờ vỡ.

## Tên file bắt buộc (PNG, nền trong suốt, vuông, tối thiểu 128×128)

| File cần thả          | Dùng cho đuôi                         |
|-----------------------|---------------------------------------|
| `excel.png`           | xls, xlsx, xlsm, csv                  |
| `word.png`            | doc, docx, rtf                        |
| `powerpoint.png`      | ppt, pptx                             |
| `onenote.png`         | one, onepkg, onetoc2                  |
| `pdf.png`             | pdf                                   |

- Ảnh nên vuông (tỉ lệ 1:1), nền trong suốt, cạnh ≥ 128px để nét khi hiển thị ở 40px.
- Ánh xạ tên file ↔ loại nằm ở `_assetForExtension` trong
  `lib/features/chat/widgets/message_bubble_file.dart`.
- Nếu chỉ có file SVG: cần thêm package `flutter_svg` rồi đổi `Image.asset` sang
  `SvgPicture.asset` — báo mình để làm giúp.
