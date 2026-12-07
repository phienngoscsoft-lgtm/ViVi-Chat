# Feature Specification: Định dạng văn bản tin nhắn kiểu Zalo PC

**Feature Branch**: `040-rich-text-formatting`

**Created**: 2026-12-04

**Status**: Draft

**Input**: User description: "Định dạng văn bản tin nhắn kiểu Zalo PC (rich text). Hiện trạng: đã có 4 kiểu inline dạng dấu markdown (*đậm*, _nghiêng_, ~gạch~, `code`) mở bằng nút Aa, ô soạn hiện dấu thô. Bổ sung: ô soạn hiển thị kiểu chữ ngay khi gõ (WYSIWYG), gạch chân, cỡ chữ, màu chữ, xoá định dạng, danh sách gạch đầu dòng / đánh số, tăng/giảm thụt lề, hoàn tác/làm lại, phóng to ô soạn, phím tắt Cmd/Ctrl+Shift+X mở thanh định dạng và Cmd/Ctrl+B/I/U. Tin cũ dạng dấu markdown vẫn hiển thị đúng; bản app cũ nhận tin định dạng mới vẫn đọc được chữ; xem trước hội thoại, thông báo, tìm kiếm, trích dẫn trả lời, chuyển tiếp, sửa tin đều xử lý đúng."

## Bối cảnh

Ứng dụng đã có định dạng chữ cơ bản (feature 006). Nút "Aa" mở thanh 4 nút: đậm, nghiêng, gạch ngang, code. Bấm nút thì ô soạn bọc cặp dấu quanh chữ, ví dụ `*xin chào*`. Người gửi chỉ thấy dấu thô trong ô soạn, còn người nhận thấy chữ đậm trong bong bóng. Dòng xem trước hội thoại, thông báo và phần trích dẫn khi trả lời tự bỏ dấu đi.

Khách dùng quen Zalo PC so sánh với thanh định dạng của Zalo và thấy thiếu nhiều. Bên Zalo, ô soạn hiện chữ đậm ngay khi gõ. Zalo còn có gạch chân, cỡ chữ, màu chữ, xoá định dạng, danh sách gạch đầu dòng và đánh số, thụt lề, hoàn tác/làm lại, nút phóng to ô soạn, và phím tắt `Cmd/Ctrl+Shift+X` để mở thanh định dạng.

Cặp dấu hiện nay chỉ diễn tả được kiểu chữ bật/tắt. Cỡ chữ, màu chữ và danh sách nhiều cấp không ghi được bằng cách này. Vì vậy tính năng cần một cách lưu định dạng mới. Đồng thời phải giữ ba ràng buộc: tin cũ vẫn hiện đúng, các bản app cũ khách đang cài vẫn đọc được tin mới, và mọi nơi đang đọc chữ của tin không bị vỡ.

## Clarifications

### Session 2026-12-04

Theo quy ước của dự án, các câu hỏi dưới đây được tự trả lời bằng phương án khuyến nghị và chỉnh lại khi lên plan nếu cần.

- Q: Bản app cũ (1.0.2 → 1.0.4 đang cài trên máy khách) nhận tin định dạng mới thì cần thấy gì? → A: Bắt buộc đọc được đủ chữ, đúng thứ tự dòng, có ký hiệu đầu dòng hoặc số thứ tự của danh sách, không lộ mã hay ký tự lạ. Không bắt buộc thấy bất kỳ kiểu chữ nào: đậm, nghiêng, gạch ngang, gạch chân, code, màu hay cỡ chữ. Bản cũ không thể tự hiểu định dạng mới, và bắt khách cập nhật ngay là không thực tế. Hệ quả: trong thời gian chuyển tiếp, người dùng bản cũ không còn thấy chữ đậm mà người gửi bản mới gõ bằng `*…*` (chỉnh khi lên plan, xem research.md QĐ-04).
- Q: Người dùng quen gõ tay `*chữ*` thì sao? → A: Vẫn có tác dụng. Ô soạn tự đổi thành chữ đậm ngay khi gõ dấu đóng. Bấm hoàn tác ngay sau đó thì quay về dấu thô. Cách này giữ thói quen cũ mà vẫn đúng tinh thần "thấy gì gửi nấy" (tự chọn theo khuyến nghị).
- Q: Tin cũ đã gửi bằng cặp dấu có bị chuyển đổi không? → A: Không. Tin cũ giữ nguyên dữ liệu và hiện y như hiện nay (tự chọn theo khuyến nghị).
- Q: Cỡ chữ và màu chữ chọn tự do hay theo bộ cố định? → A: Theo bộ cố định. Cỡ chữ có 4 mức: Nhỏ, Thường (mặc định), Lớn, Rất lớn. Màu chữ có 6 màu (Đỏ, Cam, Vàng, Xanh lá, Xanh dương, Tím) cộng "Mặc định". Bộ cố định giúp tin dễ đọc trên cả nền sáng, nền tối, bong bóng của mình lẫn của người khác, và chặn được tin rác màu sắc (tự chọn theo khuyến nghị).
- Q: Danh sách lồng được mấy cấp? → A: Tối đa 3 cấp. Bong bóng trên điện thoại hẹp, lồng sâu hơn thì chữ bị ép thành cột (tự chọn theo khuyến nghị).
- Q: Dán chữ từ Word hay trang web vào ô soạn thì có giữ định dạng không? → A: Bản này không. Dán luôn ra chữ thuần, giữ xuống dòng. Định dạng của nguồn ngoài rất tạp (font, nền, bảng) và dễ ra tin khó đọc. Người dùng tự định dạng lại bằng thanh công cụ (tự chọn theo khuyến nghị).
- Q: Đề bài nhắc "sửa tin" nhưng app chưa có tính năng sửa tin đã gửi. Xử lý sao? → A: Ngoài phạm vi. Khi có tính năng sửa tin, nó phải giữ và cho chỉnh định dạng. Spec này chỉ đặt ràng buộc đó, không làm tính năng sửa tin (tự chọn theo khuyến nghị).
- Q: Chú thích đi kèm ảnh/tệp có định dạng được không? → A: Có. Chú thích chính là phần chữ của tin tệp đầu tiên và đi qua cùng đường hiển thị với tin chữ, nên giữ định dạng còn rẻ hơn làm cảnh báo "sẽ mất định dạng" (chỉnh khi lên plan, xem research.md QĐ-12).
- Q: Trên điện thoại có đủ công cụ như máy tính không? → A: Có đủ kiểu định dạng, đặt trong một hàng cuộn ngang ngay trên ô soạn. Phím tắt và nút phóng to ô soạn chỉ có trên máy tính và web (tự chọn theo khuyến nghị).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Soạn tin thấy kiểu chữ ngay khi gõ (Priority: P1)

Minh đang ở bản máy tính. Anh bấm `Cmd+Shift+X`, thanh định dạng hiện ra dưới hàng biểu tượng. Anh bấm `Cmd+B` rồi gõ "Thông báo quan trọng", chữ hiện đậm ngay trong ô soạn. Anh bấm `Cmd+B` lần nữa để tắt, xuống dòng rồi gõ tiếp nội dung. Anh bôi đen chữ "thứ Hai" và bấm nút U, chữ được gạch chân. Anh bấm Enter để gửi. Bong bóng của anh và của người nhận hiện y như những gì anh thấy trong ô soạn, không còn dấu `*` nào.

**Why this priority**: Đây là khác biệt lớn nhất so với Zalo mà khách nhìn thấy ngay. Riêng phần này đã thay được trải nghiệm "gõ dấu thô" hiện nay, kể cả khi chưa có danh sách, màu hay cỡ chữ.

**Independent Test**: Soạn một tin có đậm, nghiêng, gạch chân, gạch ngang và code, gửi đi, rồi so bong bóng hai phía với ô soạn lúc trước khi gửi.

**Acceptance Scenarios**:

1. **Given** ô soạn đang trống và thanh định dạng đang đóng, **When** người dùng máy tính bấm `Cmd/Ctrl+Shift+X`, **Then** thanh định dạng mở ra. Bấm lần nữa thì thanh đóng lại.
2. **Given** con trỏ đang ở ô soạn, **When** người dùng bấm `Cmd/Ctrl+B` (hoặc I, U) rồi gõ chữ, **Then** chữ vừa gõ hiện đậm (hoặc nghiêng, gạch chân) ngay trong ô soạn, và nút tương ứng trên thanh ở trạng thái đang bật.
3. **Given** người dùng đã bôi đen một đoạn chữ, **When** họ bấm nút B, I, U, S hoặc code, **Then** chỉ đoạn được bôi đen đổi kiểu. Bấm lại cùng nút thì đoạn đó bỏ kiểu.
4. **Given** người dùng gõ tay `*xin chào*`, **When** họ gõ xong dấu `*` đóng, **Then** ô soạn đổi thành chữ **xin chào** đậm và mất dấu. Bấm hoàn tác ngay sau đó thì quay về `*xin chào*` thô.
5. **Given** tin đã định dạng được gửi, **When** người nhận dùng bản app mới mở hội thoại, **Then** bong bóng hiện đúng các kiểu chữ người gửi thấy trong ô soạn.
6. **Given** người dùng đang ở điện thoại, **When** họ bấm "Aa", **Then** một hàng công cụ cuộn ngang hiện ngay trên ô soạn với đủ các kiểu định dạng.

---

### User Story 2 - Tin cũ và bản app cũ không bị vỡ (Priority: P1)

Hội thoại của Lan có hàng trăm tin cũ gõ bằng cặp dấu `*đậm*`, `_nghiêng_`. Sau khi cập nhật, các tin đó vẫn hiện đúng như trước. Đồng nghiệp của Lan chưa cập nhật app (vẫn dùng 1.0.2). Lan gửi cho họ một tin có danh sách đánh số, chữ đỏ, chữ lớn. Họ vẫn đọc được đủ chữ, mỗi mục một dòng có số thứ tự, không thấy mã hay ký tự lạ. Họ chỉ không thấy màu và cỡ chữ.

**Why this priority**: Khách đang dùng thật, và các bản cài cũ còn tồn tại lâu, nhất là trên điện thoại. Tính năng mới mà làm mất chữ ở máy người nhận thì gây hại nhiều hơn lợi.

**Independent Test**: Gửi một tin có đủ mọi kiểu định dạng từ bản mới tới tài khoản đang dùng bản 1.0.2 và 1.0.4. Đồng thời mở lại một hội thoại có tin cũ dạng cặp dấu trên bản mới.

**Acceptance Scenarios**:

1. **Given** một tin cũ có nội dung `*Họp* lúc _9h_`, **When** người dùng bản mới mở hội thoại, **Then** "Họp" hiện đậm, "9h" hiện nghiêng, giống hệt trước khi cập nhật.
2. **Given** một tin mới có danh sách 3 mục đánh số, chữ đỏ và cỡ Lớn, **When** người nhận đang dùng bản app cũ mở tin, **Then** họ thấy đủ 3 mục trên 3 dòng có "1.", "2.", "3." ở đầu, không có ký tự lạ hay mã định dạng.
3. **Given** người gửi dùng bản cũ gõ `~huỷ~` rồi gửi, **When** người nhận dùng bản mới, **Then** "huỷ" hiện gạch ngang như hiện nay.
4. **Given** tin chỉ có chữ thường, không định dạng, **When** gửi từ bản mới, **Then** người dùng bản cũ thấy tin y như trước khi có tính năng.

---

### User Story 3 - Danh sách và thụt lề (Priority: P2)

Hùng soạn biên bản họp gửi vào nhóm. Anh bấm nút danh sách đánh số và gõ 3 việc, mỗi việc một dòng. Số 1, 2, 3 tự hiện. Ở việc thứ 2, anh bấm "Tăng thụt lề" rồi gõ hai ý con, các ý con lùi vào và có ký hiệu cấp 2. Gõ xong, anh bấm Enter hai lần ở dòng trống để thoát danh sách và viết câu kết. Cả nhóm thấy danh sách đúng cấp và đúng số thứ tự.

**Why this priority**: Đây là nhu cầu thật khi gửi thông báo hoặc biên bản trong nhóm công việc. Nó cần User Story 1 có trước, nhưng không phụ thuộc màu hay cỡ chữ.

**Independent Test**: Soạn danh sách gạch đầu dòng và danh sách đánh số có lồng 2–3 cấp, gửi đi, đối chiếu hiển thị ở người nhận trên máy tính và điện thoại.

**Acceptance Scenarios**:

1. **Given** con trỏ ở một dòng chữ, **When** người dùng bấm nút danh sách gạch đầu dòng (hoặc đánh số), **Then** dòng đó thành một mục danh sách. Bấm lại cùng nút thì dòng trở về chữ thường.
2. **Given** con trỏ ở cuối một mục danh sách có chữ, **When** người dùng xuống dòng, **Then** một mục mới cùng cấp được tạo. Mục đánh số tự tăng số.
3. **Given** con trỏ ở một mục danh sách trống, **When** người dùng xuống dòng, **Then** ô soạn thoát danh sách và trả về dòng chữ thường.
4. **Given** con trỏ ở một mục danh sách cấp 1 hoặc 2, **When** người dùng bấm "Tăng thụt lề" (hoặc Tab trên máy tính), **Then** mục lùi vào một cấp. Đã ở cấp 3 thì nút tăng bị mờ.
5. **Given** con trỏ ở mục cấp 2 hoặc 3, **When** người dùng bấm "Giảm thụt lề" (hoặc Shift+Tab), **Then** mục lùi ra một cấp.
6. **Given** người dùng chọn nhiều dòng, **When** họ bấm nút danh sách hoặc thụt lề, **Then** thao tác áp cho mọi dòng được chọn.

---

### User Story 4 - Cỡ chữ, màu chữ và xoá định dạng (Priority: P2)

Thảo gửi thông báo lịch nghỉ lễ. Cô bôi đen tiêu đề, chọn cỡ "Rất lớn" và màu Đỏ. Cô bôi đen ngày nghỉ và chọn màu Xanh dương. Thấy rối mắt, cô bôi đen cả đoạn và bấm "Xoá định dạng", mọi kiểu chữ biến mất, chữ giữ nguyên. Cô làm lại gọn hơn rồi gửi. Người nhận ở chế độ tối vẫn đọc rõ chữ màu.

**Why this priority**: Giúp nhấn mạnh thông báo quan trọng. Ít dùng hơn đậm/nghiêng nên xếp sau.

**Independent Test**: Áp từng mức cỡ chữ và từng màu, gửi đi, xem ở cả giao diện sáng và tối, cả bong bóng của mình lẫn của người khác.

**Acceptance Scenarios**:

1. **Given** người dùng bôi đen một đoạn chữ, **When** họ mở mục cỡ chữ và chọn "Lớn", **Then** đoạn đó hiện lớn hơn ngay trong ô soạn. Gửi đi thì người nhận cũng thấy lớn hơn.
2. **Given** người dùng bôi đen một đoạn chữ, **When** họ chọn một màu trong bảng 6 màu, **Then** đoạn đó đổi màu. Chọn "Mặc định" thì đoạn đó trở về màu chữ thường.
3. **Given** một tin có chữ màu, **When** người nhận xem ở giao diện tối, hoặc trên bong bóng của chính người gửi, **Then** chữ màu vẫn đọc rõ trên nền đó.
4. **Given** người dùng bôi đen một đoạn có nhiều kiểu chữ, **When** họ bấm "Xoá định dạng", **Then** đoạn đó mất mọi kiểu chữ (đậm, nghiêng, gạch chân, gạch ngang, code, cỡ, màu) nhưng chữ giữ nguyên và vẫn nằm trong danh sách nếu có.
5. **Given** con trỏ không bôi đen gì, **When** người dùng chọn một cỡ hoặc màu rồi gõ tiếp, **Then** chữ gõ tiếp theo mang cỡ hoặc màu đó.

---

### User Story 5 - Định dạng đi đúng ở mọi nơi tin xuất hiện (Priority: P2)

Tin đã định dạng còn xuất hiện ở nhiều chỗ ngoài bong bóng. Ở mỗi chỗ, nó phải hiện đúng kiểu của chỗ đó:

- Dòng xem trước trong danh sách hội thoại, thông báo đẩy, trích dẫn khi trả lời và banner tin ghim hiện chữ thuần trên một dòng.
- Tìm kiếm khớp theo chữ người dùng nhìn thấy.
- Chuyển tiếp giữ nguyên định dạng.
- Sao chép ra chữ thuần có ký hiệu đầu dòng.
- Nháp chưa gửi giữ nguyên định dạng khi đổi qua hội thoại khác rồi quay lại.

**Why this priority**: Nếu bỏ qua, người dùng sẽ thấy mã định dạng hoặc ký tự lạ lọt ra ở dòng xem trước, ở thông báo, hoặc tìm không ra tin. Đây là kiểu lỗi đã từng xảy ra với caption ảnh.

**Independent Test**: Gửi một tin có danh sách, màu và đậm. Sau đó kiểm từng nơi: danh sách hội thoại, thông báo đẩy, tìm trong hội thoại, tìm toàn cục, trả lời, chuyển tiếp, sao chép, ghim, tin đã lưu, nháp.

**Acceptance Scenarios**:

1. **Given** tin cuối của hội thoại có "**Họp** gấp" kèm danh sách 2 mục, **When** người dùng nhìn danh sách hội thoại hoặc nhận thông báo đẩy, **Then** dòng xem trước là chữ thuần ("Họp gấp…"), không có dấu hay mã định dạng.
2. **Given** tin có chữ "xin" đậm và "chào" nghiêng nằm cạnh nhau, **When** người dùng tìm "xin chào" trong hội thoại hoặc tìm toàn cục, **Then** tin đó xuất hiện trong kết quả.
3. **Given** một tin đã định dạng, **When** người dùng chuyển tiếp nó sang hội thoại khác, **Then** tin chuyển tiếp giữ nguyên mọi kiểu chữ, cỡ, màu và danh sách.
4. **Given** một tin đã định dạng, **When** người dùng trả lời tin đó, **Then** phần trích dẫn hiện chữ thuần, ngắn gọn như hiện nay.
5. **Given** một tin có danh sách, **When** người dùng chọn "Sao chép" rồi dán sang ứng dụng khác, **Then** họ được chữ thuần với mỗi mục một dòng có "•" hoặc "1." ở đầu.
6. **Given** người dùng đang soạn dở một tin đã định dạng, **When** họ chuyển sang hội thoại khác rồi quay lại, **Then** nháp vẫn còn nguyên chữ và định dạng.
7. **Given** mạng đang mất, **When** người dùng gửi một tin đã định dạng, **Then** tin chờ trong hàng đợi gửi và khi có mạng thì đi ra với nguyên định dạng.

---

### User Story 6 - Hoàn tác/làm lại và phóng to ô soạn (Priority: P3)

Ngọc soạn một thông báo dài trên máy tính. Cô bấm nút phóng to, ô soạn mở rộng chiếm phần lớn khung chat để dễ nhìn cả bài. Cô lỡ xoá mất một đoạn nên bấm nút hoàn tác (hoặc `Cmd/Ctrl+Z`), đoạn đó quay lại kèm định dạng cũ. Cô bấm làm lại để so sánh, rồi hoàn tác lần nữa. Cô bấm thu nhỏ và gửi.

**Why this priority**: Tiện cho tin dài nhưng không chặn việc gửi tin định dạng.

**Independent Test**: Soạn tin dài, thực hiện chuỗi gõ / định dạng / xoá, rồi hoàn tác và làm lại từng bước. Thử phóng to rồi thu nhỏ ô soạn trên máy tính và web.

**Acceptance Scenarios**:

1. **Given** người dùng vừa gõ chữ, áp định dạng hoặc xoá, **When** họ bấm nút hoàn tác hoặc `Cmd/Ctrl+Z`, **Then** ô soạn quay về đúng trạng thái trước bước đó, kể cả định dạng.
2. **Given** người dùng vừa hoàn tác, **When** họ bấm nút làm lại, `Cmd+Shift+Z` (macOS) hoặc `Ctrl+Y` (Windows/web), **Then** bước vừa hoàn tác được áp lại.
3. **Given** ô soạn đã có ít nhất 50 bước thay đổi, **When** người dùng hoàn tác liên tục, **Then** họ lùi lại được ít nhất 50 bước.
4. **Given** người dùng máy tính bấm nút phóng to, **When** ô soạn mở rộng, **Then** khung tin nhắn phía trên thu lại nhưng vẫn cuộn được. Bấm thu nhỏ hoặc gửi tin thì ô soạn về kích thước thường.
5. **Given** người dùng vừa gửi tin hoặc chuyển hội thoại, **When** họ bấm hoàn tác, **Then** không có gì xảy ra. Lịch sử hoàn tác không mang tin đã gửi quay lại.

---

### Edge Cases

- **Gửi tin chỉ có định dạng mà không có chữ** (vd danh sách toàn mục trống, chỉ có khoảng trắng): xử lý như tin trống, không gửi.
- **Chữ thường có dấu `*`, `_`, `~`** (tên file `NGO_VAN_PHIEN`, phép tính `2*3*4`): giữ đúng luật ranh giới từ hiện nay, không tự đổi thành định dạng.
- **Người dùng thật sự muốn gửi `*abc*` nguyên dấu**: hoàn tác ngay sau khi ô soạn tự đổi thì dấu thô được giữ. Người nhận dùng bản mới thấy đúng `*abc*`, không bị hiểu nhầm thành chữ đậm.
- **Tin dài sát giới hạn 4000 ký tự**: giới hạn tính trên chữ người dùng nhìn thấy. Định dạng không làm người dùng mất chỗ gõ.
- **Tin bị sửa tay để chứa định dạng sai hoặc quá nhiều** (gọi thẳng máy chủ: màu ngoài bảng, cỡ ngoài 4 mức, vùng định dạng vượt độ dài chữ, hàng nghìn đoạn định dạng): máy chủ bỏ phần định dạng không hợp lệ hoặc từ chối tin quá giới hạn. Chữ hợp lệ không bao giờ bị mất, và máy người nhận không bị treo.
- **Định dạng chồng lên @mention**: mention vẫn được tô màu, bấm vào vẫn mở hồ sơ và vẫn gửi thông báo nhắc tên. Nếu người dùng tô màu chữ, màu mention vẫn được ưu tiên.
- **Định dạng chồng lên đường link**: link vẫn bấm được và vẫn có xem trước link như hiện nay.
- **Emoticon tự đổi thành emoji** (`:)` → 🙂): vẫn hoạt động trong ô soạn có định dạng. Emoji mang cỡ chữ của đoạn chứa nó.
- **Code kết hợp kiểu khác**: đoạn code luôn hiện font đều. Màu và cỡ không áp vào code, giống quy ước hiện nay.
- **Dán chữ có định dạng từ nguồn ngoài**: luôn ra chữ thuần, giữ xuống dòng. Nếu con trỏ đang ở trong danh sách thì mỗi dòng dán vào thành một mục.
- **Cụm tin, thu hồi, xoá phía tôi, ghim, lưu tin**: hoạt động như với tin chữ thường.
- **Người dùng mở 2 thiết bị** (máy tính + điện thoại): tin gửi từ thiết bị này hiện đúng định dạng ở thiết bị kia.
- **Thông báo tin nhóm trên hệ điều hành**: chữ thuần, mỗi mục danh sách xuống dòng hoặc cách nhau bằng " • " tuỳ hệ điều hành cho phép. Không bao giờ hiện mã.
- **Tin cũ dạng cặp dấu khi chuyển tiếp từ bản mới**: tin chuyển tiếp vẫn hiện đúng kiểu như tin gốc.

## Requirements *(mandatory)*

### Functional Requirements

**Soạn tin (ô soạn)**

- **FR-001**: Ô soạn MUST hiển thị kiểu chữ ngay khi gõ cho mọi kiểu được hỗ trợ: đậm, nghiêng, gạch chân, gạch ngang, code, 4 mức cỡ chữ, 6 màu chữ, danh sách gạch đầu dòng, danh sách đánh số và thụt lề. Ô soạn MUST NOT hiện dấu hay mã định dạng.
- **FR-002**: Thanh định dạng MUST có các nút: Đậm, Nghiêng, Gạch chân, Gạch ngang, Code, Cỡ chữ, Màu chữ, Xoá định dạng, Danh sách gạch đầu dòng, Danh sách đánh số, Tăng thụt lề, Giảm thụt lề, Hoàn tác, Làm lại. Trên máy tính và web có thêm nút Phóng to/Thu nhỏ ô soạn.
- **FR-003**: Mỗi nút kiểu chữ MUST thể hiện trạng thái đang bật hay tắt tại vị trí con trỏ hoặc vùng chọn hiện tại. Nút không dùng được ở vị trí hiện tại (vd tăng thụt lề ở cấp 3) MUST bị mờ.
- **FR-004**: Có vùng chọn thì định dạng MUST áp cho đúng vùng đó. Không có vùng chọn thì định dạng MUST áp cho chữ gõ tiếp theo.
- **FR-005**: Trên máy tính và web, ứng dụng MUST hỗ trợ các phím tắt: `Cmd/Ctrl+Shift+X` bật/tắt thanh định dạng; `Cmd/Ctrl+B`, `Cmd/Ctrl+I`, `Cmd/Ctrl+U` bật/tắt đậm, nghiêng, gạch chân; `Cmd/Ctrl+Z` hoàn tác; `Cmd+Shift+Z` (macOS) hoặc `Ctrl+Y` (Windows/web) làm lại; `Tab` và `Shift+Tab` tăng và giảm thụt lề khi con trỏ ở trong danh sách. Phím tắt chỉ có tác dụng khi ô soạn đang được chọn và MUST NOT làm hỏng các phím tắt sẵn có của ứng dụng (vd `Cmd/Ctrl+F` tìm kiếm, Enter gửi tin, Shift+Enter xuống dòng). Ngoại lệ duy nhất: khi con trỏ đang ở trong mục danh sách, Enter tạo mục mới hoặc thoát danh sách (FR-011), và `Cmd/Ctrl+Enter` gửi tin.
- **FR-006**: Nút "Aa" hiện có MUST tiếp tục mở/đóng thanh định dạng trên mọi nền tảng. Trên điện thoại, thanh định dạng MUST là một hàng cuộn ngang nằm ngay trên ô soạn, có đủ kiểu định dạng như FR-002 trừ nút phóng to.
- **FR-007**: Gõ tay một cặp dấu đúng luật hiện nay (`*…*`, `_…_`, `~…~`, `` `…` ``) MUST tự đổi thành kiểu tương ứng ngay khi gõ dấu đóng. Bấm hoàn tác ngay sau đó MUST trả về dấu thô và giữ nguyên dấu thô khi gửi.
- **FR-008**: Cỡ chữ MUST gồm đúng 4 mức: Nhỏ, Thường (mặc định), Lớn, Rất lớn. Mức "Rất lớn" MUST NOT lớn quá 1,6 lần cỡ Thường.
- **FR-009**: Màu chữ MUST gồm đúng 6 màu (Đỏ, Cam, Vàng, Xanh lá, Xanh dương, Tím) và lựa chọn "Mặc định". Mỗi màu MUST đọc rõ trên nền bong bóng của mình và của người khác, ở cả giao diện sáng lẫn tối.
- **FR-010**: Danh sách MUST hỗ trợ tối đa 3 cấp lồng. Ký hiệu gạch đầu dòng MUST khác nhau theo cấp để dễ phân biệt. Danh sách đánh số MUST tự đánh lại số khi thêm, xoá hoặc đổi cấp một mục.
- **FR-011**: Xuống dòng ở một mục danh sách có chữ MUST tạo mục mới cùng cấp. Xuống dòng ở một mục trống MUST thoát danh sách, hoặc lùi ra một cấp nếu đang ở cấp 2 hoặc 3.
- **FR-012**: "Xoá định dạng" MUST bỏ mọi kiểu chữ (đậm, nghiêng, gạch chân, gạch ngang, code, cỡ, màu) trong vùng chọn. Nó MUST giữ nguyên chữ và giữ cấu trúc danh sách.
- **FR-013**: Hoàn tác/làm lại MUST bao gồm cả thay đổi chữ lẫn thay đổi định dạng, với ít nhất 50 bước. Lịch sử MUST bị xoá khi tin được gửi hoặc khi chuyển sang hội thoại khác.
- **FR-014**: Nút phóng to MUST mở rộng ô soạn trên máy tính và web để soạn tin dài. Khung tin nhắn phía trên MUST vẫn cuộn được. Ô soạn MUST tự về kích thước thường sau khi gửi.
- **FR-015**: Dán chữ từ bất kỳ nguồn nào MUST cho ra chữ thuần và giữ xuống dòng. Nếu con trỏ đang ở trong danh sách, mỗi dòng dán vào MUST thành một mục.
- **FR-016**: Nháp chưa gửi của từng hội thoại MUST giữ nguyên chữ và định dạng khi người dùng chuyển qua lại giữa các hội thoại (nháp hiện chỉ nằm trong bộ nhớ, tính năng này không đổi điều đó). Tin nằm trong hàng đợi gửi lúc mất mạng MUST giữ định dạng, kể cả khi ứng dụng bị tắt trước khi gửi được.
- **FR-017**: Các tính năng có sẵn trong ô soạn MUST hoạt động như cũ khi có định dạng: @mention (gợi ý, chọn, tô màu, thông báo nhắc tên), emoticon tự đổi emoji, trả lời tin, "Like nhanh", hiển thị đang gõ, giới hạn 4000 ký tự.
- **FR-018**: Chữ đã định dạng gửi kèm ảnh hoặc tệp (chú thích) MUST giữ định dạng ở người nhận, như tin chữ.

**Gửi, lưu và kiểm tra**

- **FR-019**: Giới hạn 4000 ký tự MUST tính trên chữ người dùng nhìn thấy. Phần định dạng MUST NOT chiếm vào giới hạn đó.
- **FR-020**: Máy chủ MUST chỉ chấp nhận các kiểu định dạng trong danh sách cho phép (kiểu chữ, 4 mức cỡ, 6 màu, danh sách ≤ 3 cấp) và vị trí định dạng nằm trong phạm vi chữ của tin. Phần định dạng không hợp lệ MUST bị bỏ, phần chữ vẫn gửi được.
- **FR-021**: Máy chủ MUST giới hạn khối lượng định dạng của một tin (mặc định tối đa 500 đoạn định dạng, cấu hình được). Tin vượt giới hạn MUST bị từ chối kèm thông báo lỗi thân thiện. Mục đích là không để một tin làm treo máy người nhận.
- **FR-022**: Tin gửi từ bản mới MUST hiện ở người nhận dùng bản mới đúng như người gửi thấy trong ô soạn. Dấu `*`, `_`, `~` mà người gửi cố ý giữ nguyên MUST NOT bị hiểu thành định dạng.
- **FR-023**: Tin chữ thường không có định dạng MUST được gửi và lưu sao cho bản cũ hiển thị y như trước khi có tính năng.

**Tương thích**

- **FR-024**: Tin cũ đã gửi bằng cặp dấu MUST hiển thị như hiện nay. Dữ liệu của chúng MUST NOT bị chuyển đổi hay sửa.
- **FR-025**: Tin gửi từ bản app cũ bằng cặp dấu MUST hiện đúng kiểu ở bản mới, như hiện nay.
- **FR-026**: Bản app cũ đang lưu hành (1.0.2 → 1.0.4) nhận tin định dạng mới MUST hiển thị đủ chữ theo đúng thứ tự dòng. Mỗi mục danh sách MUST nằm trên một dòng có "•" hoặc số thứ tự ở đầu. MUST NOT lộ mã định dạng hay ký tự lạ. Các kiểu chữ (đậm, nghiêng, gạch ngang, gạch chân, code, màu, cỡ) không bắt buộc hiện ở bản cũ.

**Tin xuất hiện ở nơi khác**

- **FR-027**: Những nơi hiện tin trên một dòng hoặc dạng tóm tắt MUST hiện chữ thuần, không có dấu hay mã định dạng: dòng xem trước hội thoại, thông báo đẩy và thông báo trên máy tính, trích dẫn khi trả lời, banner tin ghim, danh sách tin đã lưu, kết quả tìm kiếm, tiêu đề cửa sổ hay khay hệ thống.
- **FR-028**: Bong bóng tin trong khung chat MUST hiện đúng định dạng ở mọi lối vào: cuộn bình thường, nhảy tới tin từ kết quả tìm kiếm, từ tin ghim hay từ tin đã lưu.
- **FR-029**: Tìm trong hội thoại và tìm toàn cục MUST khớp theo chữ người dùng nhìn thấy, không bị định dạng chen giữa làm hỏng. Vẫn giữ tìm không dấu như hiện nay.
- **FR-030**: Chuyển tiếp MUST giữ nguyên định dạng của tin gốc.
- **FR-031**: "Sao chép" một tin đã định dạng MUST cho ra chữ thuần. Danh sách MUST giữ mỗi mục một dòng với "•" hoặc số thứ tự.
- **FR-032**: Thu hồi, xoá phía tôi, ghim, lưu tin, thả cảm xúc, trả lời và đếm chưa đọc MUST hoạt động với tin đã định dạng như với tin chữ thường.
- **FR-033**: Khi sau này có tính năng sửa tin đã gửi, tính năng đó MUST giữ định dạng hiện có và cho phép chỉnh định dạng. Bản này không làm tính năng sửa tin.

**Giao diện và ngôn ngữ**

- **FR-034**: Mọi nhãn, tooltip và thông báo mới MUST có đủ tiếng Việt và tiếng Anh như phần còn lại của ứng dụng. Tooltip trên máy tính MUST ghi kèm phím tắt (vd "Đậm (Ctrl+B)", và "⌘B" trên macOS).
- **FR-035**: Mọi nút trên thanh định dạng MUST có con trỏ bàn tay khi rê chuột trên máy tính và web, đồng bộ với các nút khác trong ứng dụng.

### Key Entities *(include if feature involves data)*

- **Tin nhắn chữ có định dạng**: gồm phần chữ thuần (đúng những gì người dùng đọc thấy, dùng cho tìm kiếm, xem trước và thông báo) và phần mô tả định dạng gắn theo vị trí trong chữ. Thiếu phần định dạng thì tin vẫn là một tin chữ hợp lệ.
- **Đoạn định dạng**: một vùng chữ liên tục mang một hoặc nhiều kiểu (đậm, nghiêng, gạch chân, gạch ngang, code, cỡ chữ, màu chữ).
- **Khối dòng**: một dòng của tin. Nó có thể là đoạn văn thường hoặc mục danh sách (gạch đầu dòng hoặc đánh số) với cấp lồng từ 1 đến 3.
- **Nháp có định dạng**: nội dung đang soạn dở của một hội thoại, gồm chữ, định dạng và vị trí con trỏ. Mỗi hội thoại một nháp.
- **Tin cũ dạng cặp dấu**: tin chữ đã gửi trước tính năng này hoặc từ bản app cũ. Định dạng của nó được suy ra từ cặp dấu trong chữ, theo luật hiện hành.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% tin gửi từ bản mới hiện ở người nhận dùng bản mới giống ô soạn của người gửi. Đo bằng bộ tin mẫu phủ mọi kiểu định dạng, cả kết hợp chồng nhau, trên máy tính, web, Android và iOS.
- **SC-002**: 100% tin định dạng mới mở trên bản app cũ (1.0.2 và 1.0.4) hiện đủ chữ đúng thứ tự, không có ký tự lạ hay mã định dạng.
- **SC-003**: 100% tin cũ dạng cặp dấu trong bộ mẫu hiển thị giống hệt trước khi cập nhật.
- **SC-004**: Người dùng quen Zalo soạn được một tin có tiêu đề đậm, danh sách 3 mục và một dòng chữ màu trong dưới 1 phút ở lần thử đầu, không cần hướng dẫn.
- **SC-005**: Kiểu chữ hiện trong ô soạn ngay khi gõ, không có độ trễ người dùng nhận ra được, kể cả với tin dài 4000 ký tự có nhiều định dạng.
- **SC-006**: Mở một hội thoại có 400 tin định dạng phức tạp không chậm hơn quá 10% so với hội thoại cùng số tin chữ thường.
- **SC-007**: 0 trường hợp dấu hay mã định dạng lọt ra ở dòng xem trước hội thoại, thông báo đẩy, trích dẫn trả lời, banner ghim và kết quả tìm kiếm.
- **SC-008**: 100% truy vấn tìm kiếm theo chữ hiển thị tìm ra tin có định dạng chen giữa các từ.
- **SC-009**: Tin bị sửa tay chứa định dạng sai hoặc quá nhiều không làm treo hay đóng ứng dụng ở máy người nhận nào (0 sự cố trong bộ kiểm tra tin độc).

## Assumptions

- Phạm vi gồm hội thoại 1:1, nhóm và kho cá nhân, những nơi đang có ô soạn tin chữ, kể cả chú thích ảnh/tệp. Chat trong cuộc gọi, ghi chú, bình chọn và nhắc hẹn nằm ngoài phạm vi bản này.
- Khách chưa thể cập nhật đồng loạt. Bản cũ 1.0.2 → 1.0.4 còn lưu hành ít nhất vài tháng, nên tương thích ngược là ràng buộc cứng chứ không phải tuỳ chọn.
- Bộ 4 cỡ chữ và 6 màu là đủ cho nhu cầu nhấn mạnh trong chat công việc. Màu cụ thể được tinh chỉnh khi lên giao diện, miễn đạt FR-009.
- Ứng dụng chưa có tính năng sửa tin đã gửi. FR-033 chỉ là ràng buộc cho tương lai.
- Không cần phím tắt cho gạch ngang, code, cỡ chữ và màu chữ. Các kiểu đó dùng qua thanh công cụ, giống Zalo.
- Dán định dạng từ nguồn ngoài (Word, web) và dán giữ định dạng từ tin trong app có thể làm ở bản sau, nếu khách yêu cầu.
- Hàng đợi gửi tin khi mất mạng (feature 033), nháp theo hội thoại, cơ chế mention theo userId và luật ranh giới từ của cặp dấu (feature 006) được dùng lại, không thay đổi hành vi.
- Máy chủ cần nâng cấp để nhận và lưu phần định dạng. Bản mới của ứng dụng chỉ được phát hành sau khi máy chủ đã nâng cấp. Bản mới gửi tới máy chủ chưa nâng cấp thì chữ vẫn đi được, chỉ mất định dạng.
