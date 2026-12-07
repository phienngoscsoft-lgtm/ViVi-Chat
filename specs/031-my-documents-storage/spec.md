# Feature Specification: My Documents đợt 2 — dung lượng, lưu tạm và dọn dẹp

**Feature Branch**: `031-my-documents-storage`

**Created**: 2026-08-02

**Status**: Draft

**Input**: User description: "My Documents đợt 2 — dung lượng, nội dung lưu tạm và màn dọn dẹp. Nối tiếp feature 030 (đợt 1 đã xong). Mỗi người dùng có hạn mức 100MB cho kho cá nhân, ngưỡng đặt qua biến môi trường để đổi được không cần build lại. Người dùng xem được mức đã dùng, phân rã theo loại nội dung, và cảnh báo khi gần đầy. Khi kho vượt hạn mức, nội dung lưu mới vẫn lưu được nhưng mang diện 'lưu tạm' kèm mốc hết hạn 30 ngày, tự động xoá khi hết hạn, có nhãn cảnh báo trên từng mục và nhắc người dùng tải về trước khi mất. Có màn dọn dẹp: chọn nhiều mục, sắp xếp theo dung lượng giảm dần, mở nội dung, nhảy về tin nhắn gốc, xoá hàng loạt để giải phóng dung lượng."

## Bối cảnh

[Feature 030](../030-my-documents/spec.md) đã giao đợt 1: mỗi người dùng có một kho cá nhân dạng hội thoại với chính mình, lưu được nội dung từ hội thoại khác, duyệt theo tab loại nội dung. Đợt 1 **cố ý** dựng sẵn tầng dữ liệu cho hạn mức — mỗi tệp vào kho đã mang nhãn diện lưu trữ ngay từ lúc lưu — nhưng chưa đọc nhãn đó ở bất kỳ đâu (030 FR-025, FR-026).

Đợt 2 là phần bị hoãn: **biến nhãn đã ghi thành hành vi thật**. Ba năng lực, theo đúng thứ tự người dùng gặp phải khi kho đầy dần: *biết mình dùng bao nhiêu* → *dọn được thứ chiếm chỗ* → *không bị chặn khi lỡ vượt trần*.

Toàn bộ phạm vi đợt này chỉ áp cho kho cá nhân. Tệp trong hội thoại 1-1 và nhóm **không** bị tính vào hạn mức và **không** bị dọn.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Biết kho đang dùng bao nhiêu (Priority: P1)

Người dùng mở kho, thấy ngay mức dung lượng đã dùng trên tổng hạn mức, kèm phân rã theo loại nội dung (ảnh/video, tệp, tin nhắn thoại) để biết thứ gì đang chiếm chỗ. Khi sắp đầy, họ thấy cảnh báo trước chứ không phải đợi đến lúc mọi thứ chuyển sang lưu tạm mới biết.

**Why this priority**: Không đo được thì không dọn được, và cũng không giải thích được vì sao một tệp bị xếp diện lưu tạm. Đây là nền của hai story còn lại, đồng thời tự nó đã có giá trị: người dùng biết mình đang ở đâu so với trần.

**Independent Test**: Lưu vài tệp có kích thước biết trước vào kho, mở màn dung lượng, đối chiếu con số hiển thị với tổng kích thước thật và với phân rã theo loại. Không cần bất kỳ phần nào của story 2 hay 3.

**Acceptance Scenarios**:

1. **Given** kho trống, **When** người dùng mở màn dung lượng, **Then** thấy mức đã dùng bằng 0 và hạn mức đang áp dụng.
2. **Given** kho có 3 ảnh và 1 tệp với tổng kích thước đã biết, **When** người dùng mở màn dung lượng, **Then** tổng đã dùng khớp tổng kích thước thật và phân rã theo loại cộng lại đúng bằng tổng.
3. **Given** kho đã dùng vượt ngưỡng cảnh báo nhưng chưa vượt trần, **When** người dùng mở kho, **Then** thấy cảnh báo sắp đầy kèm lối vào màn dọn dẹp.
4. **Given** người dùng vừa xoá một tệp lớn khỏi kho, **When** màn dung lượng làm mới, **Then** mức đã dùng giảm đúng bằng kích thước tệp đó.
5. **Given** cùng một tệp vừa nằm trong kho vừa nằm trong hội thoại gốc, **When** tính dung lượng kho, **Then** tệp đó được tính đúng một lần và chỉ tính vào kho.

---

### User Story 2 - Dọn dẹp để lấy lại chỗ (Priority: P2)

Người dùng mở màn dọn dẹp, thấy nội dung trong kho sắp theo dung lượng giảm dần — thứ chiếm chỗ nhất nằm trên cùng. Họ xem trước từng mục để chắc chắn không xoá nhầm, nhảy về tin nhắn gốc khi cần đối chiếu ngữ cảnh, chọn nhiều mục rồi xoá một lượt, và thấy dung lượng được giải phóng ngay.

**Why this priority**: Đây là hành động duy nhất thực sự giải quyết vấn đề "kho đầy". Có nó thì hạn mức là ràng buộc quản lý được; không có nó thì hạn mức chỉ là bức tường.

**Independent Test**: Với kho chứa nhiều loại nội dung, mở màn dọn dẹp, kiểm thứ tự sắp xếp, chọn vài mục lớn nhất, xoá, rồi đối chiếu mức đã dùng trước/sau. Không cần cơ chế lưu tạm.

**Acceptance Scenarios**:

1. **Given** kho có nội dung nhiều kích thước khác nhau, **When** người dùng mở màn dọn dẹp, **Then** danh sách sắp theo dung lượng giảm dần và mỗi mục hiện kích thước của nó.
2. **Given** đang ở màn dọn dẹp, **When** người dùng chọn 5 mục rồi xác nhận xoá, **Then** cả 5 biến mất khỏi kho và mức đã dùng giảm đúng tổng kích thước của chúng.
3. **Given** một mục trong kho được lưu từ hội thoại khác, **When** người dùng chọn "về tin nhắn gốc", **Then** hệ thống mở đúng hội thoại gốc tại đúng tin nhắn đó.
4. **Given** tin nhắn gốc đã bị thu hồi hoặc hội thoại gốc không còn, **When** người dùng chọn "về tin nhắn gốc", **Then** hệ thống báo nguồn không còn khả dụng và **giữ nguyên** bản trong kho.
5. **Given** người dùng đang chọn nhiều mục, **When** họ xác nhận xoá, **Then** hệ thống hỏi xác nhận một lần, nêu rõ số mục và dung lượng sẽ giải phóng, vì thao tác này không hoàn tác được.
6. **Given** một mục vừa bị xoá khỏi kho trên điện thoại, **When** người dùng nhìn kho trên thiết bị khác đang mở, **Then** mục đó biến mất ở đó trong vòng 3 giây.

---

### User Story 3 - Vượt trần vẫn lưu được, dưới dạng lưu tạm (Priority: P3)

Khi kho đã đầy, người dùng lưu thêm nội dung thì thao tác **vẫn thành công** — nhưng nội dung mới mang diện lưu tạm kèm mốc hết hạn rõ ràng. Trên từng mục lưu tạm có nhãn "còn N ngày", kèm gợi ý tải về hoặc dọn bớt để giữ lại. Hết hạn thì hệ thống tự xoá.

**Why this priority**: Bảo vệ trải nghiệm ở tình huống xấu nhất — không bao giờ chặn thao tác cất giữ của người dùng. Nhưng nó chỉ phát huy khi kho đã đầy, mà kho đầy thì trước đó người dùng đã cần story 1 và 2.

**Independent Test**: Ép kho vượt trần (hạ hạn mức qua cấu hình hoặc lưu đủ nội dung), lưu thêm một tệp, xác nhận tệp vào kho được và mang nhãn lưu tạm với mốc hết hạn đúng 30 ngày. Chỉnh mốc hết hạn về quá khứ rồi chạy dọn, xác nhận tệp bị xoá.

**Acceptance Scenarios**:

1. **Given** kho đã vượt hạn mức, **When** người dùng lưu thêm một tệp, **Then** thao tác thành công, tệp xuất hiện trong kho với nhãn lưu tạm và mốc hết hạn 30 ngày kể từ lúc lưu.
2. **Given** kho chưa vượt hạn mức, **When** người dùng lưu một tệp, **Then** tệp mang diện lưu dài hạn, không có mốc hết hạn.
3. **Given** kho còn trống 10MB, **When** người dùng lưu một tệp 40MB, **Then** tệp đó mang diện lưu dài hạn vì tại thời điểm lưu kho chưa vượt trần — hạn mức xét theo trạng thái trước khi lưu, không cắt đôi một tệp; lượt lưu kế tiếp mới thấy kho đã vượt.
4. **Given** một mục lưu tạm đã quá mốc hết hạn, **When** chu kỳ dọn tự động chạy, **Then** mục đó bị xoá khỏi kho và dung lượng được giải phóng.
5. **Given** một mục đang ở diện lưu tạm và kho hiện còn đủ chỗ trống cho nó, **When** người dùng chọn "giữ dài hạn" trên mục đó, **Then** mục chuyển sang diện dài hạn và mất mốc hết hạn.
6. **Given** một mục lưu tạm và kho **không** còn đủ chỗ, **When** người dùng chọn "giữ dài hạn", **Then** hệ thống từ chối kèm lý do và gợi ý dọn bớt trước.
7. **Given** một tệp trong kho hết hạn nhưng cùng tệp đó vẫn được tin nhắn ở hội thoại khác tham chiếu, **When** hệ thống dọn mục hết hạn, **Then** mục trong kho biến mất nhưng tin nhắn ở hội thoại kia vẫn xem và tải được bình thường.

---

### Edge Cases

- **Tệp đơn lớn hơn cả hạn mức**: một tệp lớn hơn hạn mức vẫn lưu vào kho được, và bản thân nó đủ để đẩy kho vượt trần — mọi lượt lưu sau đó là lưu tạm cho tới khi người dùng dọn. *(Với mặc định hiện tại 5GB thì trần từng tệp 200MB không còn chạm tới tình huống này; nó quay lại khi người vận hành hạ hạn mức xuống dưới 200MB.)*
- **Cùng một tệp nằm ở nhiều nơi**: lưu vào kho không nhân bản tệp (030 FR-010) — bản trong kho và tin gốc dùng chung một tệp vật lý. Xoá khỏi kho hoặc hết hạn trong kho **không được** làm hỏng tin nhắn ở hội thoại khác.
- **Lưu cùng lúc từ nhiều thiết bị khi kho sát trần**: hai lượt lưu song song có thể cùng thấy "còn chỗ" và cùng được xếp dài hạn, đẩy kho vượt trần một chút. Chấp nhận vượt tạm thời; lượt lưu tiếp theo sẽ thấy trạng thái đã vượt và xếp diện lưu tạm.
- **Xoá mục cuối cùng đang giữ một tệp**: khi không còn tin nhắn nào — trong kho hay ngoài kho — tham chiếu tệp, tệp mới được xoá thật khỏi nơi lưu trữ.
- **Người dùng không mở app suốt thời gian lưu tạm**: mục vẫn hết hạn và bị xoá đúng lịch; hệ thống không chờ người dùng xác nhận.
- **Đổi hạn mức bằng cấu hình sau khi đã có dữ liệu**: hạ hạn mức không xoá gì cả, không đổi diện của nội dung đã lưu — chỉ khiến kho ở trạng thái vượt trần và nội dung lưu **mới** kể từ đó là lưu tạm.
- **Xoá trong màn dọn dẹp so với "xoá ở phía tôi"**: xoá trong kho là xoá thật và giải phóng dung lượng, khác với thao tác ẩn tin ở hội thoại thường vốn không giải phóng gì.
- **Kho rỗng nhưng vẫn hiện dung lượng**: tin nhắn văn bản thuần trong kho không chiếm dung lượng đáng kể và không được tính; kho chỉ có văn bản thì mức đã dùng là 0.

## Requirements *(mandatory)*

### Đo và hiển thị dung lượng

- **FR-001**: Hệ thống MUST tính được mức dung lượng kho đã dùng của một người dùng, bằng tổng kích thước các tệp thuộc diện lưu dài hạn đang được nội dung sống trong kho tham chiếu.
- **FR-002**: Mỗi tệp MUST chỉ được tính một lần cho một kho, kể cả khi có nhiều mục trong kho cùng trỏ tới nó.
- **FR-003**: Nội dung thuộc diện lưu tạm MUST không tính vào mức đã dùng.
- **FR-004**: Tệp nằm ngoài kho (trong hội thoại 1-1 hoặc nhóm) MUST không tính vào mức đã dùng của kho, kể cả khi cùng tệp đó cũng có mặt trong kho.
- **FR-005**: Hệ thống MUST cung cấp phân rã mức đã dùng theo loại nội dung — ảnh/video, tệp, tin nhắn thoại — với tổng các phần bằng đúng mức đã dùng.
- **FR-006**: Người dùng MUST xem được mức đã dùng, hạn mức, và phần trăm đã dùng từ bên trong kho, không quá 2 thao tác kể từ khi mở kho.
- **FR-007**: Hệ thống MUST cảnh báo khi kho đạt ngưỡng gần đầy, và cảnh báo ở mức rõ ràng hơn khi đã vượt trần; mỗi cảnh báo MUST có lối vào trực tiếp tới màn dọn dẹp.
- **FR-008**: Hạn mức, ngưỡng cảnh báo và thời hạn của nội dung lưu tạm MUST đọc được từ cấu hình môi trường, đổi được mà không phải build lại ứng dụng. Mặc định: hạn mức 5GB *(2026-08-10 nâng từ 100MB — chỉ đổi giá trị mặc định, không đổi hành vi nào)*, cảnh báo ở 80%, thời hạn lưu tạm 30 ngày.

### Diện lưu trữ và nội dung lưu tạm

- **FR-009**: Khi một tệp được đưa vào kho, hệ thống MUST xác định diện lưu trữ của nó ngay tại thời điểm đó: dài hạn nếu kho chưa vượt hạn mức, lưu tạm nếu đã vượt.
- **FR-010**: Việc lưu hay gửi nội dung vào kho MUST không bao giờ bị từ chối vì lý do hết dung lượng.
- **FR-011**: Mọi nội dung thuộc diện lưu tạm MUST mang mốc hết hạn, tính từ thời điểm đưa vào kho.
- **FR-012**: Giao diện MUST hiển thị nhãn cảnh báo trên từng mục lưu tạm, nêu rõ thời gian còn lại trước khi mất, và MUST gợi ý hành động giữ lại — tải về hoặc dọn bớt để chuyển sang dài hạn.
- **FR-013**: Người dùng MUST chuyển được một mục lưu tạm sang diện dài hạn khi kho còn đủ chỗ trống cho mục đó; nếu không đủ chỗ, hệ thống MUST từ chối kèm lý do rõ ràng.
- **FR-014**: Hệ thống MUST tự động xoá nội dung lưu tạm đã quá mốc hết hạn, theo chu kỳ định trước, không phụ thuộc việc người dùng có mở ứng dụng hay không.
- **FR-015**: Việc dọn nội dung hết hạn MUST chỉ tác động tới kho của chủ sở hữu, và MUST không làm hỏng hay mất nội dung ở bất kỳ hội thoại nào khác đang tham chiếu cùng tệp.
- **FR-016**: Hạ hạn mức qua cấu hình MUST không đổi diện lưu trữ của nội dung đã có trong kho và MUST không kích hoạt xoá bất kỳ nội dung nào.

### Màn dọn dẹp

- **FR-017**: Người dùng MUST mở được màn dọn dẹp từ kho và từ mọi cảnh báo dung lượng.
- **FR-018**: Màn dọn dẹp MUST liệt kê nội dung chiếm dung lượng trong kho, sắp theo kích thước giảm dần, mỗi mục hiện kích thước và thời điểm đưa vào kho.
- **FR-019**: Màn dọn dẹp MUST lọc được theo loại nội dung và MUST tách riêng được nhóm nội dung lưu tạm.
- **FR-020**: Người dùng MUST xem trước được nội dung của một mục ngay trong màn dọn dẹp, không phải rời màn để xác minh trước khi xoá.
- **FR-021**: Với mục được lưu từ hội thoại khác, người dùng MUST nhảy được về tin nhắn gốc; khi nguồn không còn, hệ thống MUST báo rõ và giữ nguyên bản trong kho.
- **FR-022**: Người dùng MUST chọn được nhiều mục và xoá chúng trong một thao tác, với ít nhất một bước xác nhận nêu số mục và dung lượng sẽ giải phóng.
- **FR-023**: Xoá trong kho MUST là xoá thật — mục biến mất khỏi mọi tab của kho và dung lượng được giải phóng — khác với thao tác ẩn tin ở hội thoại thường.
- **FR-024**: Sau khi xoá, hệ thống MUST chỉ xoá tệp khỏi nơi lưu trữ khi không còn bất kỳ nội dung nào — trong hoặc ngoài kho — tham chiếu tới tệp đó.
- **FR-025**: Mức dung lượng hiển thị MUST cập nhật ngay sau khi xoá, không cần người dùng tải lại thủ công.

### Đồng bộ và ranh giới

- **FR-026**: Xoá thủ công và xoá do hết hạn MUST đồng bộ tới các thiết bị khác của cùng người dùng đang mở kho.
- **FR-027**: Không thao tác nào của đợt này được phát sinh thông báo đẩy — kho vẫn im lặng đúng như đợt 1 quy định.
- **FR-028**: Hạn mức và cơ chế lưu tạm MUST chỉ áp cho kho cá nhân; hội thoại 1-1 và nhóm MUST giữ nguyên hành vi hiện tại.
- **FR-029**: Cơ chế đánh dấu (bookmark) và thẻ phân loại MUST giữ nguyên hành vi, không bị đợt này đụng tới.

### Key Entities

- **Hạn mức kho**: trần dung lượng áp cho kho cá nhân của một người dùng, kèm ngưỡng cảnh báo. Là giá trị cấu hình chung cho mọi người dùng, không lưu riêng theo tài khoản.
- **Mức đã dùng**: tổng dung lượng nội dung dài hạn trong kho tại một thời điểm, kèm phân rã theo loại nội dung. Là đại lượng tính ra từ dữ liệu hiện có, không phải con số được lưu và duy trì riêng.
- **Diện lưu trữ**: nhãn dài hạn hay lưu tạm gắn với một tệp trong kho, kèm mốc hết hạn khi là lưu tạm. Đã tồn tại từ đợt 1 nhưng chưa được đọc; đợt này là nơi nó có ý nghĩa.
- **Mục dọn dẹp**: một dòng trong màn dọn dẹp, đại diện một nội dung chiếm dung lượng trong kho, mang kích thước, loại, thời điểm lưu, diện lưu trữ và dấu vết về tin nhắn gốc.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Mức dung lượng hiển thị khớp tổng kích thước thật của nội dung trong kho với sai số 0 byte, kiểm trên kho có ít nhất 20 tệp thuộc đủ các loại.
- **SC-002**: Người dùng biết được kho đang dùng bao nhiêu trong không quá 2 thao tác kể từ khi mở kho.
- **SC-003**: Người dùng giải phóng được ít nhất 10 mục trong một lần thao tác dọn dẹp, và mức đã dùng phản ánh kết quả trong vòng 3 giây.
- **SC-004**: 100% nội dung lưu vào kho khi kho đã đầy vẫn lưu thành công — 0 lần bị từ chối vì dung lượng, đo trên 20 lượt lưu thử.
- **SC-005**: 100% nội dung lưu tạm quá hạn bị xoá trong vòng 48 giờ kể từ mốc hết hạn — hai chu kỳ dọn, để một chu kỳ lỗi không làm vỡ cam kết.
- **SC-006**: 0 nội dung ngoài kho bị mất hoặc hỏng sau khi dọn nội dung hết hạn, đo trên bộ kịch bản có tệp dùng chung giữa kho và hội thoại khác.
- **SC-007**: Xoá ở một thiết bị phản ánh sang thiết bị khác của cùng người dùng trong vòng 3 giây khi cả hai đang online.
- **SC-008**: 0 thông báo đẩy phát sinh từ mọi thao tác của đợt này, đo trên 20 lượt thử ở đủ bốn nền tảng.

## Assumptions

- Hạn mức áp **chung cho mọi người dùng**, không có gói riêng theo tài khoản. Khi cần phân hoá theo tài khoản, đó là đợt khác.
- Mức đã dùng được **tính từ dữ liệu hiện có** mỗi lần cần, không duy trì một con số tổng riêng. Quy mô kho ở giai đoạn này (hàng trăm tới hàng nghìn mục) đủ nhỏ để cách này chính xác và đủ nhanh.
- Nội dung lưu tạm **không tự thăng cấp** thành dài hạn khi kho có chỗ trống trở lại. Người dùng chủ động chọn giữ lại (FR-013) — tránh việc diện lưu trữ tự đổi sau lưng người dùng.
- Nhắc nhở trước khi hết hạn nằm **trong ứng dụng** (nhãn trên mục, cảnh báo trong kho), không dùng thông báo đẩy, để giữ đúng cam kết kho im lặng của đợt 1.
- Tin nhắn văn bản thuần và liên kết **không tính vào dung lượng**: phần lưu trữ chúng chiếm là không đáng kể so với tệp.
- Hạn mức xét theo trạng thái **trước khi lưu**, không chặn giữa chừng và không cắt nhỏ nội dung — một lượt lưu đơn lẻ có thể đẩy kho vượt trần.
- Kho chỉ có đúng một thành viên là chủ sở hữu, nên xoá thật trong kho không ảnh hưởng người dùng nào khác — đây là cơ sở để FR-023 khác với thao tác ẩn tin ở hội thoại thường.

## Dependencies

- Feature 030 đợt 1 đã giao: kho cá nhân, đường lưu/gửi, các tab loại nội dung, và hai trường dữ liệu diện lưu trữ + mốc hết hạn đã ghi sẵn cho mọi tệp mới.
- Nội dung đã có trong kho từ trước đợt này mang diện dài hạn (giá trị mặc định của đợt 1), nên tính vào mức đã dùng ngay khi đợt 2 lên.

## Ngoài phạm vi đợt này

- **Bộ sưu tập**: nhóm nội dung theo chủ đề bên trong kho — cần thiết kế lại quan hệ với thẻ phân loại và bookmark trước khi làm.
- **Hạn mức theo gói tài khoản** và luồng nâng hạn mức.
- **Nén hoặc hạ chất lượng tự động** để tiết kiệm dung lượng.
- **Thống kê dung lượng cho hội thoại 1-1 và nhóm** — đợt này chỉ đo kho cá nhân.
- **Khôi phục nội dung đã xoá** (thùng rác kho): xoá trong đợt này là dứt điểm.
