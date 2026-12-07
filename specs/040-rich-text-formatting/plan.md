# Implementation Plan: Định dạng văn bản tin nhắn kiểu Zalo PC

**Branch**: `040-rich-text-formatting` | **Date**: 2026-12-04 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/040-rich-text-formatting/spec.md`

## Summary

Nâng định dạng chữ hiện có (4 kiểu bằng cặp dấu, ô soạn hiện dấu thô) lên ngang Zalo PC. Ô soạn hiện kiểu chữ ngay khi gõ, có thêm gạch chân, 4 cỡ chữ, 6 màu, xoá định dạng, danh sách gạch đầu dòng / đánh số 3 cấp, thụt lề, hoàn tác/làm lại, nút phóng to ô soạn và phím tắt.

Cách làm (chi tiết ở [research.md](research.md)):

- **Lưu trữ**: `text` vẫn là chữ thuần, gồm cả ký hiệu đầu dòng danh sách bằng chữ thật. Định dạng nằm ở trường mới `format` (đoạn kiểu chữ theo vị trí UTF-16 + đánh dấu dòng danh sách), lưu trong `messages.metadata.text_format` (jsonb). Không có migration.
- **Tương thích**: Tin có `format` thì không áp luật cặp dấu; tin không có thì vẽ như cũ. Bản app cũ đọc `text` nên thấy đủ chữ và ký hiệu danh sách. Server cũ bỏ qua `format`.
- **Ô soạn**: Giữ `TextField` (an toàn cho IME tiếng Việt). Controller mới kế thừa `MentionTextEditingController` và giữ mô hình định dạng thuần. Có lịch sử hoàn tác riêng.
- **Hiển thị**: Widget `FormattedMessageText` dùng chung cho bong bóng chữ và chú thích, có thụt lề treo cho danh sách.
- **Backend**: package `chat/message/format/` gồm sanitizer thuần + properties. Chuyển tiếp copy `format`.

## Technical Context

**Language/Version**: Java 17 (Spring Boot 3.3.5); Dart 3.11 / Flutter 3.x

**Primary Dependencies**: Có sẵn: Spring Web/Validation/Data JPA, Jackson; Flutter `flutter_riverpod`, `go_router`. **Không thêm gói mới** (research QĐ-01)

**Storage**: PostgreSQL. Cột jsonb `messages.metadata` có sẵn, thêm khoá `text_format`. Không migration

**Testing**: JUnit 5 + MockMvc + AssertJ + Testcontainers (`*IT`); `flutter test --no-pub` + `mocktail`

**Target Platform**: Backend Linux (docker-compose); app macOS, Windows, web, Android, iOS

**Project Type**: Mobile + desktop + web app (Flutter) + web-service (Spring Boot)

**Performance Goals**: Ô soạn không trễ khi gõ ở 4000 ký tự có định dạng dày (SC-005). Mở hội thoại 400 tin định dạng chậm hơn tối đa 10% (SC-006)

**Constraints**: Bản app 1.0.2–1.0.4 phải đọc đủ chữ. Giới hạn 4000 ký tự giữ nguyên. Tối đa 500 đoạn và 500 dòng danh sách mỗi tin (cấu hình được). Payload realtime < 40 KB

**Scale/Scope**: Khoảng 15 file Dart mới hoặc sửa, khoảng 10 file Java. Không endpoint mới. 3 endpoint gửi tin + payload chung thêm 1 trường

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Nguyên tắc | Đánh giá | Ghi chú |
|-----------|----------|---------|
| I. Code dễ đọc | ✅ | Mô hình định dạng là hàm thuần, mỗi thao tác một hàm. Enum thay magic string (`TextColor`, `TextSize`, `ListType`). Giới hạn là hằng hoặc properties |
| II. Module theo nghiệp vụ | ✅ | BE: `chat/message/format/`. FE: model ở `data/models/`, bảng màu ở `core/theme/`, editor và bộ vẽ ở `features/chat/`. Phụ thuộc một chiều `features → data → core` |
| III. Dễ mở rộng | ✅ | Giới hạn qua `@ConfigurationProperties("app.message-format")`. `v` trong `format` cho phép đổi định dạng sau này mà không vỡ client cũ |
| IV. Không over-engineer | ✅ | Không dùng thư viện editor, không interface cho sanitizer (một cách lọc), không cờ bật/tắt (QĐ-14). Tái dùng luật cặp dấu và token mention có sẵn |
| V. Bảo mật | ✅ | Server kiểm danh sách cho phép (màu/cỡ theo tên, không hex), giới hạn khối lượng, không sửa `text`. Không có HTML nên không có đường XSS. Không log nội dung tin |
| VI. Test ở biên | ✅ | IT cho 3 endpoint gửi (happy + `FORMAT_TOO_LARGE`) + chuyển tiếp. Unit cho sanitizer, `MessagePreviewText`. FE unit cho mô hình, remap, bộ vẽ, tương phản màu |
| VII. Vietnamese-first | ✅ | Artifact, `@DisplayName`, nhãn UI có vi + en |

**Re-check sau Phase 1**: Không phát sinh vi phạm. Complexity Tracking để trống.

## Project Structure

### Documentation (this feature)

```text
specs/040-rich-text-formatting/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── message-format-api.yaml
├── checklists/
│   └── requirements.md
└── tasks.md             # /speckit-tasks tạo
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/
├── chat/message/format/                     # MỚI
│   ├── MessageTextFormat.java               # record domain + TextColor/TextSize/ListType
│   ├── TextFormatSanitizer.java             # lọc/giới hạn — hàm thuần
│   └── MessageFormatProperties.java         # app.message-format.*
├── chat/message/MessageMetadata.java        # + textFormat
├── chat/message/MessageEntity.java          # + get/setTextFormat
├── chat/message/MessageService.java         # persist: sanitize; buildPayload: format
├── chat/message/MessagePreviewText.java     # + hasFormat → không bóc cặp dấu
├── chat/dm/DmDtos.java                      # + TextFormatDto; SendMessageRequest/MessagePayload.format
└── chat/forward/ForwardService.java         # copy textFormat

chat-backend/src/test/java/com/example/chat/chat/message/
├── format/TextFormatSanitizerTest.java      # MỚI
├── MessageTextFormatIT.java                 # MỚI — DM/nhóm/kho: lưu, trả, lỗi, thu hồi, chuyển tiếp
└── MessagePreviewTextTest.java              # + ca hasFormat

chat_frontend/lib/
├── core/theme/formatted_text_palette.dart   # MỚI — màu theo tên × theme × phía; hệ số cỡ
├── data/models/message_text_format.dart     # MỚI — model + json + normalized()
├── data/models/message.dart                 # + format
├── data/outbox/outbox_entry.dart            # + format
├── data/{message,room,my_documents}_repository.dart  # gửi kèm format (DM nằm ở message_repository)
├── features/chat/text/
│   ├── inline_markdown_parser.dart          # tách hàm token hoá dùng chung
│   ├── formatted_text_spans.dart            # MỚI — (text, format) → dòng/đoạn InlineSpan
│   ├── format_remapper.dart                 # MỚI — dời vị trí qua replacements
│   ├── composer_mentions.dart               # resolveOutgoingMentions trả thêm replacements
│   └── rich_composer/                       # MỚI
│       ├── composer_format_model.dart       # trạng thái + thao tác thuần
│       ├── list_prefix.dart                 # tiền tố theo cấp, regex bóc, đánh số
│       ├── delimiter_autoformat.dart        # FR-007
│       └── composer_undo_history.dart
├── features/chat/widgets/
│   ├── rich_composer_controller.dart        # MỚI — kế thừa MentionTextEditingController
│   ├── formatted_message_text.dart          # MỚI — vẽ bong bóng/chú thích
│   ├── composer_format_toolbar.dart         # mở rộng đủ nút + popover cỡ/màu
│   ├── composer_draft.dart                  # + format
│   ├── message_composer.dart                # dùng controller mới, phím tắt, phóng to, gửi format
│   └── message_bubble.dart                  # dùng FormattedMessageText
├── features/chat/chat_screen.dart           # truyền format qua onSend → outbox; chú thích tệp đầu
└── l10n/app_{vi,en}.arb                     # nhãn/tooltip mới

chat_frontend/test/
├── data/models/message_text_format_test.dart
├── core/theme/formatted_text_palette_test.dart        # tương phản ≥ 4.5:1
└── features/chat/text/
    ├── composer_format_model_test.dart
    ├── list_prefix_test.dart
    ├── delimiter_autoformat_test.dart
    ├── composer_undo_history_test.dart
    ├── format_remapper_test.dart
    └── formatted_text_spans_test.dart
```

**Structure Decision**: Theo đúng phân tầng hiện có. Logic thuần (mô hình, tiền tố, remap, dựng span) tách khỏi widget để unit test không cần dựng ô soạn. Đây là nơi rủi ro lệch vị trí cao nhất.

## Phasing (đề xuất cho /speckit-tasks)

| Giai đoạn | Nội dung | User Story | Ra được gì |
|-----------|----------|-----------|------------|
| **P0 – Nền** | BE: `format` + sanitizer + lưu/trả + chuyển tiếp + preview. FE: model, `Message.format`, outbox, bảng màu, `FormattedMessageText` (vẽ được tin có `format`) | US2, US5 (phần nhận) | Gửi bằng curl → app mới vẽ đúng, app cũ đọc đủ |
| **P1 – Ô soạn kiểu chữ** | `ComposerFormatModel` (đoạn kiểu) + `RichComposerController.buildTextSpan` + toolbar B/I/U/S/code + phím tắt + tự đổi cặp dấu + remap khi gửi + nháp | US1 | MVP: soạn và thấy kiểu chữ ngay |
| **P2 – Danh sách** | Tiền tố, toggle, Enter/Tab/Shift+Tab, đánh số, dán nhiều dòng | US3 | |
| **P3 – Cỡ, màu, xoá** | Popover cỡ/màu, xoá định dạng | US4 | |
| **P4 – Hoàn tác & phóng to** | `ComposerUndoHistory` + ghi đè intent + nút. Phóng to ô soạn | US6 | |
| **P5 – Rà soát** | Kiểm tay theo quickstart, 5 nền tảng, IME Telex, bản cũ, đo SC-006, cập nhật `docs-app-chat/api.md` | tất cả | |

P0 phải đi trước. P2, P3 và P4 độc lập nhau sau khi có P1.

## Rủi ro chính

Xem bảng cuối [research.md](research.md). Ba rủi ro cần chú ý nhất khi làm:

1. **IME tiếng Việt** làm lệch đoạn khi đang ghép chữ. Phải test tay sớm, ngay sau P1, trên macOS và Windows.
2. **Lệch vị trí** khi gửi (mention → `<@userId>`, emoticon, cắt khoảng trắng). Khoá bằng test bảng trong `format_remapper_test`.
3. **Hiệu năng ô soạn** ở 4000 ký tự trên Android tầm trung.

## Complexity Tracking

Không có vi phạm constitution cần giải trình.
