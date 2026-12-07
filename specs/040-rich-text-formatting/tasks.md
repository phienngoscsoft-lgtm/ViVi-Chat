---
description: "Task list — 040 Định dạng văn bản tin nhắn kiểu Zalo PC"
---

# Tasks: Định dạng văn bản tin nhắn kiểu Zalo PC

**Input**: `specs/040-rich-text-formatting/` (plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md)

**Tests**: Theo Constitution VI — IT cho 3 endpoint gửi tin + chuyển tiếp (happy + `FORMAT_TOO_LARGE`); unit cho sanitizer, preview, và toàn bộ logic thuần phía client (mô hình, tiền tố, remap, dựng span, tương phản màu).

Đường dẫn gốc: BE = `chat-backend/src/main/java/com/example/chat/`, BE test = `chat-backend/src/test/java/com/example/chat/`, FE = `chat_frontend/lib/`, FE test = `chat_frontend/test/`.

## Phase 1: Setup

- [x] T001 Thêm cấu hình `app.message-format.max-spans: 500` và `max-list-lines: 500` vào `chat-backend/src/main/resources/application.yml`

---

## Phase 2: Foundational (chặn mọi user story)

**Mục tiêu**: Server nhận/lưu/trả `format`; client đọc được `format` và vẽ đúng tin có định dạng. Sau phase này gửi bằng curl đã thấy kết quả ở app mới, app cũ đọc đủ chữ.

### Backend

- [x] T002 [P] Tạo record domain `MessageTextFormat` (+ `Span`, `ListLine`, enum `TextColor`, `TextSize`, `ListType` với mã JSON `red`/`sm`/`bullet`…) trong BE `chat/message/format/MessageTextFormat.java`
- [x] T003 [P] Tạo `MessageFormatProperties` (`@ConfigurationProperties("app.message-format")`, `maxSpans`, `maxListLines`) trong BE `chat/message/format/MessageFormatProperties.java` và đăng ký properties
- [x] T004 Tạo `TextFormatSanitizer.sanitize(TextFormatDto, String text)` theo bảng luật data-model §1.3 (bỏ đoạn/dòng sai, `FORMAT_TOO_LARGE`, giữ `{v:1}` khi chữ có cặp dấu) trong BE `chat/message/format/TextFormatSanitizer.java`
- [x] T005 [P] Unit test `TextFormatSanitizerTest` (`@Nested`: hợp lệ / đoạn sai bị bỏ / dòng danh sách sai / giới hạn / giữ dấu thô) trong BE test `chat/message/format/TextFormatSanitizerTest.java`
- [x] T006 Thêm `TextFormatDto` (+ `SpanDto`, `ListLineDto`) vào `DmDtos`; thêm `format` vào `SendMessageRequest` và `MessagePayload` (mọi hàm `with*` + `withFormat`) trong BE `chat/dm/DmDtos.java`
- [x] T007 Thêm `textFormat` vào `MessageMetadata` và getter/setter uỷ quyền trong `MessageEntity` (BE `chat/message/MessageMetadata.java`, `chat/message/MessageEntity.java`)
- [x] T008 `MessageService.persist` gọi sanitizer và lưu; `buildPayload` trả `format` (null khi thu hồi) trong BE `chat/message/MessageService.java`
- [x] T009 `MessagePreviewText.of/forNotification` nhận `hasFormat` → không bóc cặp dấu; cập nhật nơi gọi (`MessageService`, `MessagePushHandler`) trong BE `chat/message/MessagePreviewText.java`
- [x] T010 `ForwardService.forwardMessageTo` copy `textFormat` trong BE `chat/forward/ForwardService.java`
- [x] T011 IT `MessageTextFormatIT` (`@Nested`: DM lưu+trả / nhóm / kho cá nhân / định dạng sai bị bỏ / `FORMAT_TOO_LARGE` 400 / thu hồi xoá format / chuyển tiếp giữ format / tin sticker bỏ format) trong BE test `chat/message/MessageTextFormatIT.java`
- [x] T012 [P] Thêm ca `hasFormat` vào BE test `chat/message/MessagePreviewTextTest.java`

### Frontend

- [x] T013 [P] Tạo model `MessageTextFormat`/`TextSpanFormat`/`ListLineFormat` + enum + `fromJson`/`toJson`/`normalized()` trong FE `data/models/message_text_format.dart`
- [x] T014 [P] Unit test model (json khứ hồi, bỏ trường mặc định, kẹp vị trí, gộp đoạn liền kề, phiên bản lạ) trong FE test `data/models/message_text_format_test.dart`
- [x] T015 Thêm `format` vào `ChatMessage` (fromJson/copyWith) trong FE `data/models/message.dart`
- [x] T016 [P] Tạo `FormattedTextPalette` (tên màu × sáng/tối × của mình/người khác, hệ số cỡ) trong FE `core/theme/formatted_text_palette.dart` + test tương phản ≥ 4.5:1 trong FE test `core/theme/formatted_text_palette_test.dart`
- [x] T017 [P] Tạo `list_prefix.dart` (tiền tố theo loại/cấp, regex bóc, đánh số lại) trong FE `features/chat/text/rich_composer/list_prefix.dart` + test `features/chat/text/list_prefix_test.dart`
- [x] T018 Tách hàm token hoá không-định-dạng (link, `<@id>`, `@Tên`, emoticon) dùng chung trong FE `features/chat/text/inline_markdown_parser.dart`
- [x] T019 Tạo `formatted_text_spans.dart`: `(text, format, base, members, palette)` → danh sách dòng (đoạn thường / mục danh sách) với `InlineSpan`, snap ranh giới ra ngoài token, kẹp vị trí; trong FE `features/chat/text/formatted_text_spans.dart` + test `features/chat/text/formatted_text_spans_test.dart`
- [x] T020 Tạo widget `FormattedMessageText` (không format → đường cũ; có format → Column với thụt lề treo) trong FE `features/chat/widgets/formatted_message_text.dart`
- [x] T021 Dùng `FormattedMessageText` cho bong bóng chữ và chú thích trong FE `features/chat/widgets/message_bubble.dart`; truyền `format` từ nơi dựng bubble

**Checkpoint**: curl gửi tin định dạng → app mới vẽ đúng (US2 phần nhận, US5 phần hiển thị).

---

## Phase 3: User Story 1 — Soạn tin thấy kiểu chữ ngay khi gõ (P1) 🎯 MVP

**Mục tiêu**: Ô soạn WYSIWYG cho B/I/U/S/code, phím tắt, tự đổi cặp dấu, gửi kèm `format`.

**Independent Test**: Soạn tin có đủ 5 kiểu, gửi, so bong bóng hai phía với ô soạn.

- [x] T022 [US1] Tạo `ComposerFormatModel` (đoạn kiểu, `typingStyle`, `applyTextChange` theo diff tiền tố/hậu tố chung, `toggleStyle`, `activeStyleAt`, `export`) trong FE `features/chat/text/rich_composer/composer_format_model.dart` + test `features/chat/text/composer_format_model_test.dart`
- [x] T023 [P] [US1] Tạo `delimiter_autoformat.dart` (FR-007) + test `features/chat/text/delimiter_autoformat_test.dart`
- [x] T024 [P] [US1] Tạo `FormatRemapper` (dời đoạn/dòng theo replacements; cắt dòng trống đầu + khoảng trắng cuối) trong FE `features/chat/text/format_remapper.dart` + test `features/chat/text/format_remapper_test.dart`
- [x] T025 [US1] `resolveOutgoingMentions` trả thêm replacements (mention + emoticon) trong FE `features/chat/text/composer_mentions.dart`
- [x] T026 [US1] Tạo `RichComposerController` (kế thừa `MentionTextEditingController`; giữ model; `buildTextSpan` gộp kiểu + mention + composing; `buildOutgoing()` → `(text, format?)`) trong FE `features/chat/widgets/rich_composer_controller.dart`
- [x] T027 [US1] Mở rộng `ComposerFormatToolbar` (B/I/U/S/code có trạng thái bật, tooltip kèm phím tắt) trong FE `features/chat/widgets/composer_format_toolbar.dart`
- [x] T028 [US1] `MessageComposer`: dùng controller mới, phím tắt `Mod+Shift+X`/`Mod+B/I/U`, gửi kèm `format`, nháp giữ `format` (FE `features/chat/widgets/message_composer.dart`, `features/chat/widgets/composer_draft.dart`)
- [x] T029 [US1] Truyền `format` qua `onSend` → outbox → repository (FE `features/chat/chat_screen.dart`, `data/outbox/outbox_entry.dart`, `data/message_repository.dart`, `data/room_repository.dart`, `data/my_documents_repository.dart`, dispatcher outbox); chú thích tệp đầu mang `format`
- [x] T030 [P] [US1] Nhãn/tooltip mới vi + en trong FE `l10n/app_vi.arb`, `l10n/app_en.arb` (+ `flutter gen-l10n`)

**Checkpoint**: MVP — soạn và gửi tin có kiểu chữ.

---

## Phase 4: User Story 2 — Tin cũ và bản app cũ không bị vỡ (P1)

- [x] T031 [US2] Test hồi quy: tin không có `format` vẽ y như `parseInlineMarkdown` cũ; tin có `format` không áp cặp dấu, trong FE test `features/chat/text/formatted_text_spans_test.dart`
- [ ] T032 [US2] Kiểm bản cũ đọc `text` có tiền tố danh sách (ghi kết quả vào quickstart mục 4 #12 khi smoke)

---

## Phase 5: User Story 3 — Danh sách và thụt lề (P2)

- [x] T033 [US3] Thêm `toggleList`, `indent`, `outdent`, `splitListItem`, xử lý dòng hỏng tiền tố, dán nhiều dòng vào danh sách trong FE `features/chat/text/rich_composer/composer_format_model.dart` + test
- [x] T034 [US3] Nút danh sách/thụt lề trên toolbar; Enter/Shift+Enter/Tab/Shift+Tab trong mục danh sách; `Mod+Enter` luôn gửi (FE `composer_format_toolbar.dart`, `message_composer.dart`)

---

## Phase 6: User Story 4 — Cỡ chữ, màu chữ, xoá định dạng (P2)

- [x] T035 [US4] Thêm `setSize`, `setColor`, `clearFormatting` vào model + test
- [x] T036 [US4] Popover cỡ chữ và bảng màu + nút xoá định dạng trên toolbar trong FE `features/chat/widgets/composer_format_toolbar.dart`

---

## Phase 7: User Story 5 — Định dạng đi đúng ở mọi nơi (P2)

- [x] T037 [US5] Rà các nơi tóm tắt (conversation tile, thông báo, trích dẫn, ghim, tin đã lưu) vẫn chữ thuần; `Sao chép` dùng `text` (có tiền tố danh sách) — sửa nếu lệch

---

## Phase 8: User Story 6 — Hoàn tác/làm lại, phóng to (P3)

- [x] T038 [US6] Tạo `ComposerUndoHistory` (gộp gõ ≤ 1s, 100 bước) trong FE `features/chat/text/rich_composer/composer_undo_history.dart` + test
- [x] T039 [US6] Ghi đè `UndoTextIntent`/`RedoTextIntent`, nút hoàn tác/làm lại, xoá lịch sử khi gửi/đổi hội thoại trong FE `features/chat/widgets/message_composer.dart`
- [x] T040 [US6] Nút phóng to/thu nhỏ ô soạn (máy tính + web) trong FE `features/chat/widgets/message_composer.dart`

---

## Phase 9: Polish

- [x] T041 `dart format` các file đã sửa; `flutter analyze` sạch lỗi mới
- [x] T042 `make backend-test` (hoặc chạy các IT/Test liên quan) xanh
- [x] T043 `flutter test --no-pub` — so đỏ với danh sách đỏ sẵn
- [x] T044 Cập nhật `docs-app-chat/api.md` (trường `format`, lỗi `FORMAT_TOO_LARGE`)
- [x] T045 Smoke trên web theo quickstart (ô soạn, bong bóng, danh sách, màu tối)

## Dependencies

- Phase 2 chặn mọi phase sau. Trong Phase 2: T002/T003 → T004 → T006–T010 → T011; FE T013 → T015, T019 → T020 → T021.
- US1 (Phase 3) chặn US3, US4, US6 (cùng model/controller/toolbar). US2 và US5 chủ yếu là kiểm tra trên nền Phase 2.
- US3, US4, US6 cùng sửa `composer_format_model.dart` và `composer_format_toolbar.dart` nên làm tuần tự.

## Parallel examples

- Phase 2: T002, T003, T013, T016, T017 chạy song song (file khác nhau).
- Phase 3: T023, T024, T030 song song sau T022.

## Implementation Strategy

MVP = Phase 2 + Phase 3 (US1). Sau đó US3 → US4 → US6, cuối cùng Polish. Mỗi checkpoint chạy test liên quan trước khi sang phase sau.
