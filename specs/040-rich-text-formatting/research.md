# Research — 040 Định dạng văn bản tin nhắn kiểu Zalo PC

Mỗi quyết định ghi theo mẫu: **Quyết định / Lý do / Phương án đã cân nhắc**. Các quyết định dựa trên code hiện có ở `main` (7eb526a4), đọc ngày 2026-12-04.

## Hiện trạng liên quan (đã đọc code)

| Chỗ | Hiện trạng | Ảnh hưởng tới 040 |
|-----|-----------|-------------------|
| `core/text/inline_format_delimiters.dart` | Luật 4 cặp dấu + `stripInlineMarkdown` | Dùng lại cho tự đổi khi gõ (FR-007) và cho tin cũ (FR-024) |
| `features/chat/text/inline_markdown_parser.dart` | Một regex quét cặp dấu + link + `<@userId>` + `@Tên` + emoticon `:v` | Tách phần token "không phải định dạng" để dùng chung với bộ vẽ mới |
| `widgets/mention_text_editing_controller.dart` | `TextEditingController` tô mention, dời vị trí mention qua mọi lần sửa ở `set value` | Điểm mở rộng tự nhiên cho controller định dạng |
| `widgets/message_composer.dart` `_submit` | `resolveOutgoingMentions` đổi `@Tên` → `<@userId>`, đổi emoticon, rồi `trim()` | Ba bước đổi chữ làm lệch vị trí định dạng, phải dời theo |
| `widgets/composer_draft.dart` | Nháp theo hội thoại, **chỉ trong bộ nhớ** | Spec FR-016 đã chỉnh cho khớp |
| `data/outbox/outbox_entry.dart` | Payload hàng đợi gửi lưu JSON, có `mentionedUserIds` | Thêm `format` theo đúng mẫu đó |
| `chat_screen.dart:3387` | Tệp đầu tiên mang chữ làm chú thích | Chú thích dùng chung đường vẽ → hỗ trợ định dạng gần như miễn phí |
| BE `MessageMetadata` (jsonb, snake_case, `NON_NULL`) | Chứa mention, link, call… | Thêm `textFormat`, **không cần migration** |
| BE `DmDtos.SendMessageRequest` / `MessagePayload` | Dùng chung cho DM, nhóm, kho cá nhân | Thêm `format` ở cả request lẫn payload |
| BE `ForwardService.forwardMessageTo` | Copy từng trường | Phải copy thêm `textFormat` |
| BE `MessagePreviewText` | Bóc cặp dấu cho trích dẫn trả lời + thông báo | Không bóc khi tin có `format` |
| BE `MessageMetadata.withOnlyStorageReference()` | Thu hồi xoá sạch metadata trừ tham chiếu tệp | Định dạng tự mất khi thu hồi, không cần làm gì |
| Text tin nhắn | Mention lưu dạng `<@userId>`, giới hạn 4000 ký tự | Vị trí định dạng tính trên chuỗi đã lưu |

## QĐ-01 — Ô soạn: tự mở rộng `TextField` hiện có, không dùng thư viện editor

**Quyết định**: Giữ nguyên `TextField` của ô soạn. Thay controller bằng `RichComposerController` (kế thừa `MentionTextEditingController`) giữ thêm mô hình định dạng (đoạn kiểu chữ + đánh dấu dòng danh sách). Controller vẽ kiểu chữ qua `buildTextSpan`. Mọi thao tác định dạng là hàm thuần trên mô hình, test được không cần widget.

**Lý do**:
- Gõ tiếng Việt (Telex/VNI qua IME macOS, Windows, web, bàn phím điện thoại) là rủi ro số một của mọi editor tự vẽ. `TextField` đã chạy ổn ở app này nhiều tháng. Ký tự đang ghép (composing) đi qua đúng `TextEditingValue` mà controller đã xử lý.
- Ô soạn đã gắn nhiều thứ quanh `TextField`: mention, emoticon, dán ảnh, watchdog phím kẹt (`KeyboardStateWatchdog`), Enter để gửi, nháp, giới hạn độ dài. Thay editor thì phải làm lại hết.
- `pubspec.lock` đang lệch phiên bản Flutter (memory `pubspec-lock-newer-flutter`). Thêm một gói lớn có nhiều phụ thuộc sẽ làm vấn đề đó nặng thêm.
- Mọi kiểu cần có (đậm, nghiêng, gạch chân, gạch ngang, font đều, cỡ, màu) đều vẽ được bằng `TextSpan`. `EditableText` chịu được nhiều cỡ chữ trong một dòng.

**Phương án đã cân nhắc**:
- `flutter_quill`: nhiều tính năng nhất, có sẵn danh sách và hoàn tác. Bị loại vì phải thay toàn bộ ô soạn, định dạng Delta riêng phải chuyển đổi hai chiều, và có lịch sử lỗi IME/composing trên desktop và web.
- `super_editor`: rất mạnh nhưng API lớn, tự xử lý IME theo cách riêng. Bị loại vì chi phí tích hợp và rủi ro IME.
- `appflowy_editor`: editor dạng khối, quá nặng cho một ô chat.

**Đánh đổi chấp nhận**: Trong ô soạn, dòng danh sách bị xuống dòng không có thụt lề treo (dòng thứ hai bắt đầu sát lề trái). Bong bóng tin đã gửi thì có thụt lề treo đúng (QĐ-08).

## QĐ-02 — Cách lưu: chữ thuần + phần mô tả định dạng gắn theo vị trí

**Quyết định**: Trường `text` của tin vẫn là chữ thuần, đúng những gì người đọc thấy (gồm cả ký hiệu đầu dòng của danh sách, xem QĐ-03). Định dạng nằm ở một trường riêng `format`:

```json
{
  "v": 1,
  "spans": [ { "s": 0, "e": 18, "b": true, "size": "lg", "color": "red" } ],
  "lists": [ { "line": 2, "type": "bullet", "level": 1 } ]
}
```

- `s`/`e`: vị trí bắt đầu (tính) và kết thúc (không tính), đơn vị là **UTF-16 code unit** trên `text` đã lưu. Dart, Java và JavaScript đều đếm theo UTF-16 nên hai đầu khớp nhau mà không phải đổi.
- Các đoạn **không chồng nhau**, sắp tăng dần. Mỗi đoạn mang đủ bộ kiểu của nó. Client gộp các đoạn liền kề cùng kiểu trước khi gửi.
- Server lưu `format` vào `messages.metadata.text_format` (jsonb). Không thêm cột, không migration.

**Lý do**:
- Tìm kiếm (`strpos` không dấu), dòng xem trước, thông báo đẩy, link preview (`UrlExtractor`) và dịch mention đều đọc `text`. Giữ `text` là chữ thuần thì tất cả chạy đúng mà không phải sửa (FR-027, FR-029).
- Bản app cũ chỉ đọc `text` và bỏ qua trường lạ, nên tự động thấy đủ chữ (FR-026).
- Đoạn không chồng nhau thì kiểm tra ở server và vẽ ở client đều đơn giản: một lượt quét, không cần cây.

**Phương án đã cân nhắc**:
- HTML: bản cũ lộ thẻ `<b>`, phải lọc XSS cho web, tìm kiếm vỡ.
- Markdown mở rộng (thêm cú pháp cho màu, cỡ, gạch chân): bản cũ lộ cú pháp lạ, tìm "xin chào" không khớp `*xin* _chào_`, và luật thoát ký tự rất rối.
- Quill Delta làm nguồn chân lý: dài dòng, mọi nơi đọc `text` phải đổi sang đọc Delta.
- Đoạn được phép chồng nhau (mỗi kiểu một danh sách riêng): gọn hơn một chút khi gửi, nhưng vẽ và kiểm tra phức tạp hơn. Không đáng.

## QĐ-03 — Danh sách: ký hiệu đầu dòng là chữ thật trong `text`

**Quyết định**: Mỗi mục danh sách có tiền tố là chữ thật trong `text`:

| Cấp | Gạch đầu dòng | Đánh số |
|-----|---------------|---------|
| 1 | `• ` | `1. ` |
| 2 | 4 dấu cách + `◦ ` | 4 dấu cách + `1. ` |
| 3 | 8 dấu cách + `– ` | 8 dấu cách + `1. ` |

`format.lists` chỉ đánh dấu dòng nào là mục danh sách, loại gì, cấp mấy. Số thứ tự là chữ thật, do controller tự đánh lại khi thêm, xoá hoặc đổi cấp (FR-010). Bản mới nhận tin thì bóc tiền tố (khớp regex theo cấp) và tự vẽ ký hiệu với thụt lề treo. Dòng nào tiền tố không khớp (dữ liệu hỏng) thì vẽ nguyên dòng như chữ thường.

**Lý do**: Một quyết định này giải luôn bốn yêu cầu mà không cần code riêng cho từng chỗ: bản cũ thấy "•" và số thứ tự (FR-026), thông báo đẩy và dòng xem trước có ký hiệu, "Sao chép" ra đúng dạng "• …" (FR-031), tìm kiếm không bị ảnh hưởng. Ô soạn vốn là `TextField` (QĐ-01) cũng cần ký hiệu là chữ thật để người gõ nhìn thấy.

**Phương án đã cân nhắc**: Không đưa tiền tố vào `text`, chỉ lưu ở `lists` → bản cũ, thông báo và sao chép mất ký hiệu, phải làm riêng ở 4–5 chỗ. Dùng ký tự em space (U+2003) để thụt lề → dán sang app khác hay ra ký tự lạ, nên dùng dấu cách thường.

**Cần kiểm khi làm**: Font Inter có thể thiếu glyph `◦` hoặc `–`. Font dự phòng vẫn vẽ được, nhưng phải chụp màn hình trên cả 5 nền tảng. Không dùng `▪` (U+25AA) vì ký tự này có biến thể emoji. Theme đang có emoji font trong chuỗi fallback (memory `ios-first-testflight-gotchas`), nên `▪` có thể bị vẽ thành emoji.

## QĐ-04 — Phân biệt tin mới và tin cũ: có `format` hay không

**Quyết định**:
- Tin **có** `format` thì vẽ bằng bộ vẽ mới và **không** áp luật cặp dấu. Dấu `*`, `_`, `~` trong chữ hiện nguyên văn (FR-022).
- Tin **không có** `format` thì đi đường cũ `parseInlineMarkdown`, không đổi gì (FR-024, FR-025).
- Client gửi `format` khi có ít nhất một đoạn kiểu chữ hoặc một dòng danh sách, **hoặc** khi chữ có khớp mẫu cặp dấu, tức người dùng cố ý giữ dấu thô. Lúc đó gửi `{"v":1}` với `spans`/`lists` rỗng. Tin chữ thường không có cặp dấu thì không gửi `format`, giống hệt hiện nay (FR-023).

**Lý do**: Đây là cách duy nhất vừa giữ tin cũ, vừa tôn trọng dấu người dùng cố ý giữ, mà không phải chuyển đổi dữ liệu cũ.

**Hệ quả đã ghi vào spec**: Tin gửi từ bản mới không mang cặp dấu nữa, nên người dùng bản cũ không thấy chữ đậm/nghiêng trong thời gian chuyển tiếp. Chấp nhận, vì bản cũ vẫn đọc đủ chữ. Spec FR-026 và Clarifications đã ghi rõ điều này.

**Giới hạn biết trước**: Dòng xem trước trong danh sách hội thoại (`conversation_tile.dart`) không biết tin cuối có `format` hay không, nên vẫn bóc cặp dấu. Tin cố ý giữ `*abc*` có thể hiện là "abc" ở dòng xem trước. Chấp nhận, vì đây là trường hợp hiếm của trường hợp hiếm. Bong bóng vẫn đúng.

## QĐ-05 — Vị trí định dạng qua các bước biến đổi khi gửi

**Quyết định**: Định dạng trong ô soạn tính trên chữ của ô soạn (mention dạng `@Tên`). Lúc gửi, chữ đi qua ba bước đổi: `@Tên` → `<@userId>`, emoticon, cắt khoảng trắng. Mỗi bước trả thêm danh sách thay thế `(start, end, newLength)`. Một hàm thuần `remapFormat(format, replacements)` dời đoạn và dòng theo danh sách đó.

Cắt khoảng trắng đổi thành: chỉ bỏ **dòng trống** ở đầu và mọi khoảng trắng ở cuối. Không cắt dấu cách đầu dòng đầu tiên, vì đó có thể là thụt lề của mục danh sách cấp 2–3.

**Bộ vẽ phòng thủ**: Bộ vẽ quét token trên **toàn chuỗi** trước: link, `<@userId>`, `@Tên`, emoticon `:v`. Ranh giới đoạn nào rơi vào giữa token thì dời ra đầu token, rồi mới cắt theo đoạn. Như vậy một đoạn hỏng không bao giờ làm vỡ mention hay link. Vị trí vượt độ dài thì kẹp lại, đoạn rỗng thì bỏ.

**Phương án đã cân nhắc**: Lưu định dạng dạng chuỗi các "mẩu chữ kèm kiểu" (không dùng vị trí) → dư thừa gấp đôi dữ liệu, và bản cũ không hiểu. Tính vị trí theo grapheme hay code point → Dart, Java và JS đếm khác nhau, dễ lệch.

## QĐ-06 — Bảng màu theo tên, không theo mã màu

**Quyết định**: `color` ∈ {`red`, `orange`, `yellow`, `green`, `blue`, `purple`}. Không có `color` nghĩa là màu mặc định. Mỗi tên có 4 giá trị màu thật: {nền sáng, nền tối} × {bong bóng của mình, của người khác}. Bảng này đặt trong `core/theme/` cạnh `AppColors`. Mỗi màu phải đạt tương phản ≥ 4.5:1 trên cả 4 nền (FR-009). Unit test tính tỉ lệ tương phản để khoá điều này.

**Lý do**: Server chỉ cần kiểm tên có trong danh sách cho phép (FR-020). Đổi giao diện sáng/tối hay đổi màu bong bóng không phải sửa dữ liệu cũ. Chặn được kiểu chữ trắng trên nền trắng để giấu nội dung.

**Phương án đã cân nhắc**: Lưu mã hex → phải tự chỉnh khi đổi theme, và người gửi có thể giấu chữ.

## QĐ-07 — Cỡ chữ theo hệ số

**Quyết định**: `size` ∈ {`sm`, `lg`, `xl`}. Không có `size` nghĩa là Thường. Hệ số so với cỡ gốc của nơi vẽ: sm 0.86, Thường 1.0, lg 1.24, xl 1.52 (≤ 1.6, FR-008). Bong bóng gốc 14.5 thì ra 12.5 / 14.5 / 18 / 22. Ô soạn dùng cùng hệ số trên cỡ gốc của ô soạn.

**Lý do**: Hệ số giữ đúng tỉ lệ ở mọi nơi vẽ (bong bóng, ô soạn, chú thích). Sau này có chỉnh cỡ chữ toàn app thì cũng không phải đổi gì.

## QĐ-08 — Vẽ bong bóng: widget `FormattedMessageText`

**Quyết định**: Một widget nhận `text`, `format?`, kiểu gốc, danh sách thành viên và cờ `isMe`.
- Không có `format` → `Text.rich(parseInlineMarkdown(...))` như hiện nay.
- Có `format` → `Column`. Các dòng thường liên tiếp gộp vào **một** `Text.rich` để ít widget. Mỗi mục danh sách là một `Row`: ô ký hiệu rộng cố định theo cấp và `Expanded(Text.rich)` cho nội dung, nhờ đó có thụt lề treo.

Cả cụm vẫn nằm trong `SelectableMessageText` (`SelectionArea`, bôi đen được qua nhiều widget con). Bong bóng chữ, chú thích, và màn xem trên cửa sổ riêng (nếu có chữ) đều dùng widget này, nên mọi lối vào đều hiện giống nhau (FR-028).

**Hiệu năng (SC-006)**: Dựng span là hàm thuần trên `(text, format, members)`. Nhớ kết quả trong `State` của bong bóng và chỉ dựng lại khi một trong ba thứ đó đổi. Đo trên hội thoại 400 tin: tin chữ thường so với tin định dạng dày.

## QĐ-09 — Hoàn tác/làm lại: lịch sử riêng của ô soạn

**Quyết định**: `ComposerUndoHistory` lưu ảnh chụp `(value, spans, lists)`:
- Gõ liên tiếp trong vòng 1 giây gộp thành một bước. Áp định dạng, dán, xoá vùng chọn và tự đổi cặp dấu luôn là một bước riêng.
- Giữ tối đa 100 bước (≥ 50 theo FR-013).
- Xoá lịch sử khi gửi tin và khi đổi hội thoại.
- Ghi đè `UndoTextIntent`/`RedoTextIntent` bằng `Actions` bọc quanh `TextField`. Nhờ vậy `Cmd/Ctrl+Z`, `Cmd+Shift+Z`, `Ctrl+Y` và menu chuột phải đều đi qua lịch sử của mình. Nút trên thanh công cụ gọi cùng hàm đó.

**Lý do**: Lịch sử có sẵn của Flutter (`UndoHistory`) chỉ nhớ `TextEditingValue`. Dùng nó thì hoàn tác lấy lại chữ nhưng mất định dạng.

## QĐ-10 — Phím tắt

**Quyết định**: Dùng `CallbackShortcuts` bọc quanh ô soạn, chỉ bật trên máy tính và web. Phím bổ trợ là `meta` trên macOS/iOS và `control` trên nền tảng khác, theo cách `chat_screen.dart` đang làm với `Cmd/Ctrl+F`.
- `Mod+Shift+X`: bật/tắt thanh định dạng.
- `Mod+B`, `Mod+I`, `Mod+U`: bật/tắt đậm, nghiêng, gạch chân.
- `Tab`/`Shift+Tab`: chỉ chặn khi con trỏ ở trong dòng danh sách. Ở chỗ khác vẫn để mặc định là chuyển focus.

Shift+Enter xuống dòng và `Mod+F` tìm kiếm giữ nguyên. Enter vẫn là **gửi**, trừ khi con trỏ đang ở trong mục danh sách: lúc đó Enter tạo mục mới, hoặc thoát danh sách nếu mục đang trống (FR-011). Cách này giống Slack và khớp kịch bản User Story 3. Nhờ vậy người dùng gõ danh sách liền mạch, ra khỏi danh sách thì Enter lại gửi như cũ. `Mod+Enter` luôn gửi, kể cả khi đang ở trong danh sách. Trên điện thoại, phím Enter của bàn phím ảo vốn là xuống dòng, nên không đổi gì.

**Cần kiểm khi làm**: `Ctrl+I` trên web/Windows không trùng phím tắt nào của trình duyệt khi focus nằm trong ô soạn. `Cmd+U` trên macOS không trùng mục menu nào của app.

## QĐ-11 — Tự đổi cặp dấu khi gõ (FR-007)

**Quyết định**: Sau mỗi lần thay đổi đúng **một ký tự chèn thêm** mà ký tự đó là `*`, `_`, `~` hoặc `` ` ``, chạy regex `inlineFormatDelimiterAlternatives` neo tại con trỏ. Nếu khớp thì bỏ hai dấu, thêm kiểu vào đoạn tương ứng, và ghi một bước hoàn tác riêng. Hoàn tác bước đó trả lại dấu thô. Chữ thô này khi gửi sẽ kèm `format` (QĐ-04), nên người nhận thấy đúng dấu thô.

Không đổi khi: đang ghép chữ (IME composing), con trỏ nằm trong đoạn code, hoặc dán nhiều ký tự một lúc.

**Lý do**: Dùng lại đúng luật ranh giới từ đã kiểm chứng ở feature 006 (`NGO_VAN_PHIEN`, `2*3*4` không bị đổi).

## QĐ-12 — Chú thích ảnh/tệp có định dạng

**Quyết định**: `format` đi cùng chữ của tin tệp đầu tiên (chính là chú thích). Server nhận `format` khi `text` có nội dung, bất kể tin là chữ hay tệp. Bong bóng chú thích dùng `FormattedMessageText`.

**Lý do**: Đường hiển thị chú thích dùng chung bộ parse với tin chữ (`message_bubble.dart` ~dòng 1554). Hỗ trợ định dạng rẻ hơn làm cảnh báo "sẽ mất định dạng". Spec FR-018 đã chỉnh.

## QĐ-13 — Backend: package `chat/message/format/`

**Quyết định**:
- `MessageTextFormat`: record domain gồm `spans` và `lists`, kèm enum `TextColor`, `TextSize` và `ListType`.
- `TextFormatSanitizer`: hàm thuần `sanitize(format, text) → MessageTextFormat | null`. Nó bỏ đoạn sai (vị trí ngoài chuỗi, `s ≥ e`, chồng nhau, enum lạ, không có kiểu nào) và bỏ dòng danh sách sai (`line` ≥ số dòng, `level` ∉ 1..3, trùng dòng). Vượt `maxSpans` thì ném `ApiException.badRequest("FORMAT_TOO_LARGE")` (FR-021). Sau khi lọc mà rỗng và chữ không có cặp dấu thì trả `null`, không lưu.
- `MessageFormatProperties` (`@ConfigurationProperties("app.message-format")`): `max-spans` mặc định 500, `max-list-lines` mặc định 500.
- DTO `TextFormatDto` (record, `@Valid`, `@Size` trên danh sách) đặt trong `DmDtos`, dùng cho cả request lẫn `MessagePayload`.
- `MessageService.persist` gọi sanitizer rồi `msg.setTextFormat(...)`. `buildPayload` đọc ra `format`. `ForwardService.forwardMessageTo` copy `textFormat`. `MessagePreviewText.of` nhận thêm cờ `hasFormat` để không bóc cặp dấu.

**Lý do**: Package theo nghiệp vụ (constitution II). Sanitizer là hàm thuần nên unit test dễ, và tách khỏi HTTP. Không cần interface vì chỉ có một cách lọc (constitution IV).

**Giới hạn 500 đoạn**: Mỗi đoạn mã hoá khoảng 45 byte, nên 500 đoạn ≈ 22 KB, cộng 4000 ký tự chữ (≤ 12 KB UTF-8). Payload realtime vẫn dưới 40 KB, dư xa so với giới hạn kích thước tin của Centrifugo. Một tin thật hiếm khi vượt 50 đoạn.

## QĐ-14 — Tương thích khi triển khai

| Tình huống | Kết quả | Vì sao |
|-----------|---------|--------|
| App mới → server cũ | Tin gửi được, mất định dạng, danh sách vẫn có ký hiệu | Jackson của Spring Boot mặc định bỏ qua trường lạ (`FAIL_ON_UNKNOWN_PROPERTIES=false`). Phải kiểm bằng test trong quickstart |
| App cũ → server mới | Như hiện nay | Không gửi `format`, server không bắt buộc |
| Server mới → app cũ | Đủ chữ + ký hiệu danh sách | App cũ bỏ qua trường `format` trong payload |
| Hàng đợi gửi cũ (lưu trước khi cập nhật) | Gửi như tin thường | Entry cũ không có `format` |

Không cần cờ bật/tắt: không có migration, và mọi tổ hợp phiên bản đều không mất chữ (constitution IV, không thêm cờ "phòng khi cần"). Thứ tự triển khai khuyến nghị: backend trước, app sau.

## QĐ-15 — Thanh công cụ và nút phóng to

**Quyết định**:
- `ComposerFormatToolbar` mở rộng thành một hàng gồm các nhóm: kiểu chữ | cỡ, màu, xoá | danh sách, thụt lề | hoàn tác, làm lại | phóng to (chỉ máy tính).
- Trên điện thoại, hàng này nằm trong `SingleChildScrollView` cuộn ngang (FR-006).
- Nút cỡ chữ và màu mở popover nhỏ: máy tính dùng `MenuAnchor`, điện thoại dùng bottom sheet nhỏ.
- Trạng thái bật/tắt của mỗi nút đọc từ `RichComposerController.activeStyleAt(selection)`.
- Phóng to: `MessageComposer` nhận cờ `expanded`. Khi bật, ô soạn bỏ giới hạn `maxLines` và chiếm phần lớn chiều cao khung chat qua `Flexible`. Danh sách tin phía trên vẫn cuộn được. Gửi tin xong thì tự thu lại.

**Lý do**: Giữ nút "Aa" và vị trí thanh định dạng hiện tại, người dùng không phải học lại. Các nút đều dùng widget hiện có, nên con trỏ bàn tay và tooltip đồng bộ với phần còn lại của app (memory `pointer-cursor-sweep`).

## QĐ-16 — Dán chữ (FR-015)

**Quyết định**: Dán vốn đã ra chữ thuần vì `TextField` chỉ nhận chữ. Controller chỉ thêm một việc: nếu đoạn chèn vào có nhiều dòng và con trỏ đang ở trong một mục danh sách, mỗi dòng sau dòng đầu được thêm tiền tố cùng cấp rồi đánh lại số. Chữ dán vào không mang kiểu (không kế thừa kiểu đang gõ).

## Tổng hợp rủi ro

| Rủi ro | Mức | Giảm thiểu |
|--------|-----|-----------|
| IME tiếng Việt làm lệch đoạn định dạng khi đang ghép chữ | Cao | Diff theo tiền tố/hậu tố chung, không đụng vùng composing. Test thủ công Telex trên macOS, Windows, web, Android, iOS |
| Lệch vị trí qua các bước đổi khi gửi | Trung bình | `remapFormat` thuần + test bảng mention, emoticon, cắt khoảng trắng |
| Hiệu năng ô soạn với 4000 ký tự | Trung bình | `buildTextSpan` chỉ duyệt đoạn một lượt. Đo trên máy Android tầm trung (Oppo) |
| Bôi đen trong bong bóng nhiều dòng | Thấp | `SelectionArea` hỗ trợ nhiều con. Kiểm chuột phải (memory: `SelectableRegion` nuốt chuột phải) |
| Glyph `◦`/`–` thiếu trong Inter | Thấp | Font dự phòng. Chụp màn hình 5 nền tảng |
