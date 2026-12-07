# Data Model — 040 Định dạng văn bản tin nhắn

Không có bảng hay cột mới, không có migration Flyway. Định dạng nằm trong cột `messages.metadata` (jsonb) đã có, dưới khoá `text_format`.

## 1. `MessageTextFormat` (dữ liệu định dạng của một tin)

| Trường | Kiểu | Bắt buộc | Ý nghĩa |
|--------|------|----------|---------|
| `v` | int | có | Phiên bản định dạng, hiện là `1`. Gặp phiên bản lạ hơn thì client vẽ `text` như chữ thuần, không áp cặp dấu |
| `spans` | `TextSpanFormat[]` | không (mặc định rỗng) | Các đoạn kiểu chữ, không chồng nhau, sắp tăng dần theo `s` |
| `lists` | `ListLineFormat[]` | không (mặc định rỗng) | Các dòng là mục danh sách, sắp tăng dần theo `line`, không trùng dòng |

**Ý nghĩa của sự có mặt**: Tin có `format` (kể cả `{"v":1}` rỗng) thì **không** áp luật cặp dấu `*…*` khi vẽ (research QĐ-04). Tin không có `format` thì vẽ theo đường cũ.

### 1.1 `TextSpanFormat`

| Trường | Kiểu | Ràng buộc |
|--------|------|-----------|
| `s` | int | `0 ≤ s < e`, đơn vị UTF-16 code unit trên `text` đã lưu |
| `e` | int | `e ≤ text.length` |
| `b` | bool? | đậm |
| `i` | bool? | nghiêng |
| `u` | bool? | gạch chân |
| `st` | bool? | gạch ngang |
| `code` | bool? | font đều. Khi `code=true` thì `size` và `color` bị bỏ qua lúc vẽ |
| `size` | enum? | `sm` \| `lg` \| `xl`. Không có = Thường |
| `color` | enum? | `red` \| `orange` \| `yellow` \| `green` \| `blue` \| `purple`. Không có = mặc định |

Trường `false` hoặc mặc định thì **bỏ** khi mã hoá (JSON `NON_NULL`/`NON_DEFAULT`). Đoạn không mang kiểu nào là đoạn sai và bị bỏ.

### 1.2 `ListLineFormat`

| Trường | Kiểu | Ràng buộc |
|--------|------|-----------|
| `line` | int | `0 ≤ line < số dòng của text`. Dòng tách theo `\n` |
| `type` | enum | `bullet` \| `ordered` |
| `level` | int | 1..3 |

**Tiền tố chữ thật trong `text`** (research QĐ-03): `indent(level) + marker + " "`, với `indent` = `"    " × (level − 1)`.

| type \ level | 1 | 2 | 3 |
|--------------|---|---|---|
| `bullet` | `•` | `◦` | `–` |
| `ordered` | `N.` | `N.` | `N.` |

`N` là số thứ tự trong cùng một danh sách và cùng cấp. Một cấp con bắt đầu lại từ 1 sau mỗi mục cấp cha. Bộ vẽ bóc tiền tố bằng regex `^( {4}){level-1}(•|◦|–|\d{1,3}\.) `. Không khớp thì vẽ nguyên dòng như chữ thường.

### 1.3 Luật kiểm tra ở server (`TextFormatSanitizer`)

| Luật | Vi phạm thì |
|------|-------------|
| `v` ≠ 1 | Bỏ cả `format` (lưu tin như chữ thường) |
| Đoạn có `s`/`e` ngoài `[0, text.length]` hoặc `s ≥ e` | Bỏ đoạn đó |
| Đoạn chồng lên đoạn trước (sau khi sắp theo `s`) | Bỏ đoạn đến sau |
| `size`/`color` không thuộc enum | Bỏ trường đó; đoạn không còn kiểu nào thì bỏ đoạn |
| Ranh giới đoạn cắt ngang cặp surrogate UTF-16 | Bỏ đoạn đó |
| `line` ngoài số dòng, `level` ∉ 1..3, `type` lạ, trùng `line` | Bỏ dòng đó |
| Số đoạn > `app.message-format.max-spans` (mặc định 500) | **400 `FORMAT_TOO_LARGE`** |
| Số dòng danh sách > `app.message-format.max-list-lines` (mặc định 500) | **400 `FORMAT_TOO_LARGE`** |
| `format` gửi kèm tin không có `text` (sticker, danh thiếp…) | Bỏ `format` |
| Sau khi lọc: `spans` và `lists` đều rỗng | Vẫn lưu `{"v":1}` **chỉ khi** `text` có khớp mẫu cặp dấu. Ngược lại không lưu |

Server **không** sửa `text`, và không kiểm tiền tố danh sách có đúng chữ hay không. Sai lệch giữa `lists` và chữ được bộ vẽ ở client xử lý (§1.2).

## 2. Thay đổi ở entity / DTO backend

| Lớp | Thay đổi |
|-----|----------|
| `MessageMetadata` | + `MessageTextFormat textFormat` (jsonb `text_format`). `withOnlyStorageReference()` vốn đã bỏ nó khi thu hồi |
| `MessageEntity` | + `getTextFormat()` / `setTextFormat()` uỷ quyền cho metadata, theo mẫu `getMentionedUserIds()` |
| `DmDtos.SendMessageRequest` | + `@Valid TextFormatDto format` (nullable) |
| `DmDtos.MessagePayload` | + `TextFormatDto format` (null khi thu hồi, khi không có, hoặc khi tin không có chữ). Mọi hàm `with*` truyền tiếp |
| `DmDtos.TextFormatDto` | record `(int v, @Size(max=2000) List<SpanDto> spans, @Size(max=2000) List<ListLineDto> lists)`. `@Size` thô chỉ để chặn payload khổng lồ trước khi vào sanitizer; giới hạn nghiệp vụ là `max-spans` |
| `ForwardService.forwardMessageTo` | copy `textFormat` từ tin gốc |
| `MessagePreviewText.of(...)` | + tham số `boolean hasFormat`: `true` thì không bóc cặp dấu |

## 3. Mô hình phía client (Flutter)

| Lớp | Tầng | Vai trò |
|-----|------|---------|
| `MessageTextFormat`, `TextSpanFormat`, `ListLineFormat`, enum `TextSize`/`TextColorToken`/`ListType` | `data/models/message_text_format.dart` | Dữ liệu thuần + `fromJson`/`toJson` + `normalized()` (gộp đoạn liền kề, kẹp vị trí). Không import widget |
| `Message.format` | `data/models/message.dart` | `MessageTextFormat?` đọc từ payload `format` |
| `OutboxPayload.format` | `data/outbox/outbox_entry.dart` | Lưu và gửi lại kèm tin trong hàng đợi |
| `ComposerDraft.format` | `features/chat/widgets/composer_draft.dart` | Nháp trong bộ nhớ giữ định dạng |
| `FormatRemapper.remap(format, replacements)` | `features/chat/text/` | Dời vị trí qua bước đổi mention, emoticon, cắt khoảng trắng |
| `ComposerFormatModel` | `features/chat/text/rich_composer/` | Trạng thái định dạng của ô soạn: đoạn kiểu + dòng danh sách + kiểu đang gõ. Toàn hàm thuần: `applyTextChange`, `toggleStyle`, `setSize`, `setColor`, `clearFormatting`, `toggleList`, `indent`, `outdent`, `splitListItem`, `renumber` |
| `RichComposerController` | `features/chat/widgets/` | Kế thừa `MentionTextEditingController`. Giữ `ComposerFormatModel`, vẽ `buildTextSpan`, xuất `(text, format)` khi gửi |
| `ComposerUndoHistory` | `features/chat/text/rich_composer/` | Ngăn xếp ảnh chụp, gộp gõ ≤ 1s, tối đa 100 bước |
| `FormattedMessageText` | `features/chat/widgets/` | Vẽ bong bóng/chú thích: có `format` thì đường mới, không thì `parseInlineMarkdown` cũ |
| `FormattedTextPalette` | `core/theme/` | Tên màu → màu thật theo {sáng/tối} × {của mình/người khác}; hệ số cỡ chữ |

### Trạng thái của `ComposerFormatModel`

```
ComposerFormatModel
├── spans: List<StyleRun>        // không chồng nhau, theo vị trí trên chữ ô soạn
├── lists: Map<int line, ListLine>
└── typingStyle: StyleSet?       // kiểu áp cho chữ gõ tiếp khi con trỏ không bôi đen
```

Chuyển trạng thái chính:

| Sự kiện | Kết quả |
|---------|---------|
| Chèn chữ tại con trỏ (không bôi đen) | Chữ mới nhận `typingStyle` nếu có, không thì nhận kiểu của ký tự ngay trước. Đoạn phía sau dời theo |
| Xoá một vùng | Đoạn bị cắt ngắn hoặc bỏ. Dòng danh sách mất `\n` thì gộp vào dòng trên (dòng trên giữ loại danh sách của nó) |
| Đổi con trỏ sang chỗ khác | `typingStyle` về null |
| `toggleStyle(b)` có vùng chọn | Cả vùng đã có `b` thì bỏ `b`, ngược lại thêm `b` cho cả vùng |
| `toggleList(bullet)` ở dòng thường | Chèn tiền tố cấp 1, thêm dòng vào `lists` |
| `toggleList(bullet)` ở dòng đã là `bullet` | Bỏ tiền tố, bỏ dòng khỏi `lists` |
| Enter / Shift+Enter ở mục có chữ | Tách dòng, dòng mới cùng loại và cấp, đánh lại số |
| Enter ở mục rỗng | Cấp > 1 thì `outdent`, cấp 1 thì bỏ khỏi danh sách |
| Sửa tay làm tiền tố không còn khớp | Dòng đó bị bỏ khỏi `lists`, chữ giữ nguyên |
| Gửi tin | Xuất `(text, format)`, xoá mô hình và lịch sử hoàn tác |
