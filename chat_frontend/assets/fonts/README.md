# Font giao diện — Inter

Font chữ mặc định toàn app, mọi nền tảng (khai báo ở `pubspec.yaml`, áp dụng ở
`lib/core/theme/app_theme.dart`).

Các bản 1.0.2+4..+9 từng để bản native dùng font hệ thống (Segoe UI / San
Francisco / Roboto) cho giống Zalo; khách phản hồi chữ xấu hơn nên đã quay về
Inter từ 07/10/2026.

## Nguồn

- Bản phát hành chính thức: https://github.com/rsms/inter/releases/tag/v3.19
- License: SIL Open Font License 1.1 — nhúng trong ứng dụng thương mại tự do.
- Lấy 4 file trong thư mục `Inter Desktop/` của bản zip, đúng 4 weight app dùng:
  Regular (400), Medium (500), SemiBold (600), Bold (700).

Chọn Inter vì gần nhất với SF Pro — font hệ thống của Apple — nhưng dùng được
trên mọi nền tảng; SF Pro có license cấm nhúng ngoài hệ sinh thái Apple.

## Đã chỉnh sửa: gỡ emoji khỏi cmap

**File trong thư mục này KHÔNG giống hệt bản gốc.** Bản gốc Inter có glyph
đen-trắng cho 19 ký tự vốn là emoji (`❤ ♥ ☀ ⚠ ▶ ◀ ⬆ ⬜ ▪ ‼ ⁉ ↔ ↕ ↖ ↗ ↘ ↙ ↩ ↪`).

Flutter chỉ dùng `fontFamilyFallback` khi font chính **thiếu** glyph — nên
Inter luôn thắng Apple Color Emoji / Noto Color Emoji và trái tim ❤️ trong
reaction hiện ra màu đen. Cách xử lý: xoá 19 codepoint đó khỏi bảng `cmap` để
engine buộc phải fallback sang font emoji màu của hệ điều hành.

Các ký hiệu văn bản thuần (`© ® ™ ✓ ✗ ★ ☆ → ← ≠ ≤ ₫`) và toàn bộ chữ tiếng Việt
được giữ nguyên.

### Dựng lại khi nâng phiên bản Inter

```bash
pip install fonttools
python3 tool/strip_emoji_cmap.py assets/fonts/Inter-*.otf
```

Script in ra danh sách codepoint đã gỡ ở mỗi file để đối chiếu.
