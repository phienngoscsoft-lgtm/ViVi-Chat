# Feature Specification: Gửi tin nhắn tin cậy kiểu Zalo (hàng đợi gửi)

**Feature Branch**: `033-reliable-message-outbox`

**Created**: 2026-09-13

**Status**: Draft

**Input**: User description: "Gửi tin nhắn tin cậy kiểu Zalo (outbox): tin nhắn gửi lỗi được xử lý như Zalo — hàng đợi gửi lưu bền cục bộ theo clientMessageId, tự gửi lại khi có mạng / lỗi mạng-timeout với backoff (lỗi 4xx thì đánh dấu thất bại, không tự thử), gửi tuần tự giữ thứ tự trong mỗi hội thoại, mở lại app thì tin 'đang gửi' được tiếp tục hoặc chuyển lỗi (không kẹt), menu Gửi lại/Xoá cho tin lỗi, ảnh/tệp hiện bubble tạm với tiến trình upload và gửi lại được ngay trên bubble (giữ file cục bộ), gửi lại giữ đủ dữ liệu (location, mentionedUserIds, mentionsAll, reply). Backend chống trùng ở mức DB theo (sender_id, client_message_id) vì unique index V27 có created_at nên không chặn được request song song. Áp dụng DM, room, My Documents."

## Bối cảnh

Hiện tại tin nhắn đã hiện ngay khi bấm gửi (trạng thái "đang gửi"), và server đã chống trùng khi cùng một tin được gửi lại. Nhưng khi gửi thất bại, trải nghiệm còn nhiều lỗ hổng so với Zalo:

- Mất mạng một lúc là tin chuyển "lỗi" ngay, người dùng phải tự bấm gửi lại từng tin; có mạng lại cũng không tự gửi.
- Tắt app khi tin đang gửi thì mở lại tin quay vòng "đang gửi" mãi, không có cách gửi lại.
- Gửi lại làm rơi mất một phần nội dung (vị trí, @nhắc tên).
- Ảnh/tệp upload lỗi chỉ hiện thông báo thoáng qua, không để lại tin nào — phải chọn lại file.
- Nhiều tin gửi dồn có thể tới nơi lộn thứ tự.
- Chống trùng phía server chỉ là "kiểm tra rồi ghi", hai lần gửi cùng lúc của cùng một tin vẫn có thể lọt thành hai tin — rủi ro tăng lên khi app bắt đầu tự gửi lại.

Mục tiêu: **người dùng bấm gửi là yên tâm** — tin sẽ tới nơi đúng một lần, đúng thứ tự, khi có thể; chỉ khi thật sự không gửi được mới báo lỗi và cho chọn Gửi lại hoặc Xoá.

## Clarifications

### Session 2026-09-13

- Q: Tin soạn lúc mất mạng, trong lúc chờ người kia gửi thêm tin — tin của mình nằm ở đâu? → A: Khi đang chờ/lỗi, tin luôn nằm cuối hội thoại phía người gửi; gửi xong thì xếp theo thời điểm server nhận, giống mọi thiết bị khác (FR-028).
- Q: Danh sách hội thoại có hiện dấu "gửi lỗi" ở dòng xem trước không? → A: Không trong đợt này — dòng xem trước vẫn theo tin cuối server xác nhận; tránh đụng logic tin cuối dùng chung (ghi ở Ngoài phạm vi).
- Q: Đăng xuất khi còn tin chờ gửi có cảnh báo không? → A: Không cảnh báo; hàng đợi của tài khoản đó bị bỏ lặng lẽ (FR-005).
- Q: Server trả gì cho yêu cầu gửi trùng mã tin? → A: Trả thành công với đúng tin đã lưu, như một lần gửi bình thường — client không cần phân biệt (FR-024).
- Q: Có ghi log chẩn đoán cho hàng đợi gửi không? → A: Có, log mức chẩn đoán phía client cho chuyển trạng thái (vào hàng, thử lại, lỗi vĩnh viễn, xong) không chứa nội dung tin; server log mức debug khi gặp yêu cầu trùng (FR-029).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Gửi lúc mạng chập chờn, tin tự tới nơi (Priority: P1)

Người dùng đang ở chỗ sóng yếu hoặc mất mạng, vẫn soạn và gửi vài tin nhắn văn bản. Các tin hiện ngay trong khung chat với trạng thái "đang gửi". Khi mạng trở lại, các tin tự gửi đi lần lượt theo đúng thứ tự đã bấm, chuyển sang "đã gửi" — người dùng không phải làm gì.

**Why this priority**: Đây là tình huống gặp nhiều nhất (thang máy, tầng hầm, chuyển Wi-Fi ↔ 4G) và là khác biệt lớn nhất so với Zalo. Làm được riêng phần này đã xoá phần lớn các ca "tin gửi lỗi".

**Independent Test**: Tắt mạng, gửi 3 tin văn bản trong một hội thoại, bật lại mạng; cả 3 tin tới người nhận đúng thứ tự, không trùng, phía người gửi cả 3 chuyển "đã gửi" mà không bấm gì.

**Acceptance Scenarios**:

1. **Given** thiết bị mất mạng, **When** người dùng gửi tin "A", "B", "C", **Then** cả ba hiện ngay ở trạng thái "đang gửi" theo thứ tự A, B, C và không có thông báo lỗi nào bật lên.
2. **Given** ba tin đang chờ vì mất mạng, **When** mạng trở lại, **Then** trong vài giây các tin được gửi đi và người nhận thấy đúng thứ tự A, B, C.
3. **Given** một lần gửi bị hết thời gian chờ nhưng server thực ra đã nhận tin, **When** app tự gửi lại tin đó, **Then** người nhận chỉ thấy đúng một tin.
4. **Given** server tạm thời lỗi (quá tải, đang khởi động lại), **When** người dùng gửi tin, **Then** app tự thử lại với khoảng cách giãn dần và tin tới nơi khi server hồi phục.
5. **Given** server từ chối tin vì lý do không thể tự khắc phục (bị chặn, không còn là thành viên nhóm, nội dung không hợp lệ), **When** app nhận phản hồi đó, **Then** tin chuyển ngay sang "gửi lỗi" kèm lý do, không tự thử lại.

---

### User Story 2 - Tin lỗi có Gửi lại / Xoá, không bao giờ kẹt (Priority: P1)

Tin nhắn không gửi được hiện dấu lỗi rõ ràng. Chạm vào tin lỗi mở lựa chọn **Gửi lại** hoặc **Xoá**. Tắt app hoặc app bị hệ điều hành đóng khi tin còn đang gửi thì lần mở sau tin vẫn còn đó và tiếp tục được gửi (hoặc hiện lỗi), không quay vòng mãi.

**Why this priority**: Là lối thoát cho mọi ca tự gửi lại không cứu được. Thiếu nó, tin kẹt vĩnh viễn — lỗi đang tồn tại hôm nay.

**Independent Test**: Gửi tin rồi đóng app ngay khi đang gửi (mất mạng); mở lại app → tin vẫn còn và tự gửi khi có mạng. Tạo một tin bị server từ chối → chạm tin lỗi → thấy Gửi lại / Xoá; chọn Xoá thì tin biến mất khỏi hội thoại trên máy.

**Acceptance Scenarios**:

1. **Given** app bị đóng khi tin đang ở "đang gửi", **When** người dùng mở lại app, **Then** tin vẫn hiện trong hội thoại và được gửi tiếp tự động; nếu đã quá thời hạn tự gửi lại thì hiện "gửi lỗi" kèm Gửi lại / Xoá.
2. **Given** tin ở trạng thái "gửi lỗi", **When** người dùng chạm vào tin, **Then** hiện lựa chọn Gửi lại và Xoá.
3. **Given** tin lỗi là tin trả lời, có vị trí, hoặc có @nhắc tên, **When** người dùng chọn Gửi lại và gửi thành công, **Then** tin tới nơi đủ nội dung như lần gửi đầu (trích dẫn, vị trí, người được nhắc, @Tất cả).
4. **Given** tin lỗi, **When** người dùng chọn Xoá, **Then** tin biến mất khỏi hội thoại trên thiết bị này và không bao giờ được gửi đi nữa.
5. **Given** tin đang chờ gửi (chưa lỗi), **When** người dùng mở menu tin, **Then** có thể Xoá để huỷ gửi.
6. **Given** một tin trong hàng đợi của hội thoại bị lỗi vĩnh viễn, **When** các tin sau nó đang chờ, **Then** các tin sau vẫn được gửi tiếp, không bị tin lỗi chặn lại.

---

### User Story 3 - Ảnh, tệp gửi lỗi vẫn giữ trên bong bóng để gửi lại (Priority: P2)

Người dùng chọn ảnh, tệp, ghi âm, GIF hoặc dán tệp vào ô soạn. Bong bóng tin hiện ngay với ảnh xem trước (hoặc tên tệp) và tiến trình tải lên ngay trên bong bóng. Nếu tải lên hoặc gửi thất bại, bong bóng ở lại với dấu lỗi và Gửi lại / Xoá — không phải chọn lại file. Mất mạng giữa chừng thì khi có mạng lại tự tiếp tục như tin văn bản.

**Why this priority**: Ảnh/tệp là loại tin dễ lỗi nhất (nặng, lâu), và hiện mất trắng khi lỗi. Xếp sau P1 vì cần giữ tệp trên thiết bị, phức tạp hơn tin văn bản.

**Independent Test**: Tắt mạng, chọn gửi 2 ảnh → hai bong bóng hiện ngay với ảnh xem trước; bật mạng → cả hai tải lên và gửi xong, đúng thứ tự. Làm lại với một tệp và chặn tải lên → bong bóng hiện lỗi, bấm Gửi lại gửi được mà không chọn lại tệp.

**Acceptance Scenarios**:

1. **Given** người dùng chọn một ảnh để gửi, **When** việc tải lên bắt đầu, **Then** bong bóng hiện ngay với ảnh xem trước và tiến trình tải lên trên chính bong bóng.
2. **Given** tải lên thất bại vì mạng, **When** mạng trở lại, **Then** tệp được tải lên lại và tin được gửi, không cần người dùng thao tác.
3. **Given** tải lên bị từ chối (tệp quá lớn, định dạng bị chặn, hết dung lượng), **When** app nhận phản hồi, **Then** bong bóng hiện "gửi lỗi" kèm lý do, không tự thử lại.
4. **Given** bong bóng ảnh/tệp đang lỗi, **When** người dùng chọn Gửi lại, **Then** tệp đã giữ trên thiết bị được dùng lại, không mở bộ chọn tệp.
5. **Given** người dùng gửi nhiều ảnh cùng lúc, **When** chúng được gửi đi, **Then** người nhận thấy đúng thứ tự đã chọn, và tin văn bản gửi sau các ảnh không nhảy lên trước.
6. **Given** tin ảnh/tệp gửi thành công hoặc bị Xoá, **When** việc gửi kết thúc, **Then** bản tệp tạm giữ trên thiết bị cho việc gửi lại được dọn đi.

---

### User Story 4 - Server không bao giờ tạo tin trùng (Priority: P2)

Dù cùng một tin được gửi tới server nhiều lần — do tự gửi lại, người dùng bấm Gửi lại, hay hai lần gửi chạy song song — server chỉ lưu và phát đúng một tin, và mọi lần gửi đều nhận về cùng tin đó.

**Why this priority**: Là điều kiện an toàn để bật tự gửi lại ở Story 1 và 3. Người dùng không trực tiếp thấy, nhưng thiếu nó sẽ thấy tin nhân đôi.

**Independent Test**: Bắn đồng thời nhiều yêu cầu gửi cùng một mã tin từ cùng người gửi; trong hội thoại chỉ có một tin, mọi yêu cầu nhận về cùng một tin, người nhận chỉ nhận một sự kiện tin mới.

**Acceptance Scenarios**:

1. **Given** hai yêu cầu gửi cùng mã tin tới server gần như cùng lúc, **When** cả hai được xử lý, **Then** chỉ một tin được lưu, cả hai yêu cầu đều trả về tin đó.
2. **Given** một tin đã lưu thành công, **When** cùng tin đó được gửi lại sau vài phút, **Then** server trả lại tin đã có, không lưu thêm và không phát lại thông báo cho người nhận.
3. **Given** hai người gửi khác nhau tình cờ dùng trùng mã tin, **When** cả hai gửi, **Then** cả hai tin đều được lưu bình thường.

---

### Edge Cases

- **Đổi tài khoản / đăng xuất** khi còn tin chờ gửi: tin của tài khoản A không bao giờ được gửi dưới danh nghĩa tài khoản B; đăng xuất thì hàng đợi của tài khoản đó bị bỏ.
- **Phiên đăng nhập hết hạn** giữa lúc gửi: làm mới phiên rồi gửi tiếp như bình thường; nếu không làm mới được thì tin chờ đến khi đăng nhập lại (vẫn cùng tài khoản) chứ không báo lỗi vĩnh viễn.
- **Tin chờ quá lâu** (quá thời hạn tự gửi lại): chuyển "gửi lỗi", để người dùng quyết định — tránh tin cũ vài ngày tự nhiên bật ra giữa cuộc trò chuyện.
- **Tin trả lời một tin đã bị thu hồi / xoá** trong lúc chờ: gửi theo luật trả lời hiện có của hệ thống; nếu server từ chối thì thành "gửi lỗi".
- **Bị mất quyền gửi** trong lúc chờ (bị chặn, bị xoá khỏi nhóm, nhóm bị giải tán, nhóm chỉ trưởng nhóm được nhắn): tin thành "gửi lỗi" kèm lý do; các tin chờ khác của hội thoại đó cũng lỗi theo cùng lý do khi tới lượt.
- **Hội thoại đang không mở** khi mạng trở lại: tin vẫn được gửi; danh sách hội thoại cập nhật tin cuối như bình thường.
- **Mở cùng tài khoản trên nhiều thiết bị**: tin chỉ xuất hiện ở thiết bị khác sau khi server nhận; tin chờ/lỗi chỉ tồn tại trên thiết bị đã soạn.
- **Tệp gốc bị xoá khỏi máy** sau khi chọn gửi: dùng bản đã giữ riêng của app; nếu bản giữ riêng cũng mất (ví dụ bị dọn bộ nhớ) thì tin thành "gửi lỗi" và Gửi lại báo cần chọn lại tệp.
- **Rất nhiều tin chờ** (ví dụ gửi 50 ảnh lúc mất mạng): vẫn giữ đúng thứ tự, không làm treo khung chat.
- **Phản hồi thành công tới sau khi sự kiện realtime của chính tin đó đã tới**: vẫn chỉ hiện một bong bóng.
- **Người dùng Xoá tin đúng lúc tin đó đang được gửi**: nếu server đã nhận thì tin coi như đã gửi (hiện lại như tin bình thường, có thể thu hồi theo luật hiện có); nếu chưa thì huỷ hẳn.

## Requirements *(mandatory)*

### Hàng đợi gửi và trạng thái tin

- **FR-001**: Mọi tin nhắn người dùng soạn và gửi từ khung chat (văn bản, trả lời, @nhắc tên, sticker, danh thiếp, vị trí, ảnh, tệp, ghi âm, GIF, tệp dán) MUST được đưa vào một hàng đợi gửi lưu bền trên thiết bị trước khi gửi đi, với một mã tin duy nhất do thiết bị sinh ra.
- **FR-002**: Hàng đợi MUST sống sót qua việc đóng app, app bị hệ điều hành đóng, và khởi động lại thiết bị.
- **FR-003**: Mỗi tin MUST hiện ngay trong hội thoại với một trong các trạng thái: **đang gửi** (gồm cả đang tải lên / đang chờ mạng), **đã gửi**, **gửi lỗi**.
- **FR-004**: Tin ở trạng thái "đang gửi" MUST NOT tồn tại mãi không tiến triển: khi app mở lại, mọi tin chưa hoàn tất MUST được gửi tiếp hoặc chuyển "gửi lỗi" nếu đã quá thời hạn tự gửi lại.
- **FR-005**: Hàng đợi MUST gắn với tài khoản đã soạn tin; tin MUST NOT được gửi dưới một tài khoản khác. Đăng xuất MUST bỏ hàng đợi của tài khoản đó.

### Tự gửi lại

- **FR-006**: Khi lần gửi thất bại do lỗi có thể tạm thời (mất mạng, hết thời gian chờ, server lỗi tạm thời / quá tải), app MUST tự gửi lại với khoảng cách giãn dần, không báo lỗi cho người dùng trong thời gian còn tự thử.
- **FR-007**: Khi thiết bị có mạng trở lại hoặc app quay lại tiền cảnh, app MUST thử gửi ngay các tin đang chờ thay vì đợi hết khoảng giãn cách.
- **FR-008**: Khi server từ chối tin vì lý do không tự khắc phục được (không có quyền, bị chặn, không tìm thấy hội thoại, nội dung/tệp không hợp lệ, vượt giới hạn), app MUST chuyển tin sang "gửi lỗi" ngay, không tự thử lại, và hiển thị lý do dễ hiểu.
- **FR-009**: Tin chưa gửi được sau **24 giờ** kể từ lúc soạn MUST ngừng tự gửi lại và chuyển "gửi lỗi".
- **FR-010**: Phiên đăng nhập hết hạn MUST NOT làm tin thành "gửi lỗi"; tin chờ tới khi có phiên hợp lệ của cùng tài khoản (hạn 24 giờ ở FR-009 vẫn áp dụng).

### Thứ tự

- **FR-011**: Trong mỗi hội thoại, các tin MUST được gửi tới server theo đúng thứ tự người dùng bấm gửi, kể cả khi trộn tin văn bản với ảnh/tệp đang tải lên.
- **FR-012**: Một tin "gửi lỗi" MUST NOT chặn các tin sau nó trong cùng hội thoại.
- **FR-013**: Hàng đợi của các hội thoại khác nhau MUST NOT chặn nhau.

### Gửi lại và Xoá bằng tay

- **FR-014**: Chạm vào tin "gửi lỗi" MUST mở lựa chọn **Gửi lại** và **Xoá**.
- **FR-015**: Gửi lại MUST gửi đúng nội dung ban đầu, gồm trích dẫn tin trả lời, vị trí, danh thiếp, sticker, tệp đính kèm, danh sách người được nhắc và cờ @Tất cả, với cùng mã tin.
- **FR-016**: Gửi lại MUST đặt tin vào cuối hàng đợi hiện tại của hội thoại và áp dụng lại luật tự gửi lại (FR-006 – FR-009) với thời hạn tính lại từ lúc bấm Gửi lại.
- **FR-017**: Xoá MUST gỡ tin khỏi hội thoại trên thiết bị và khỏi hàng đợi; tin đó MUST NOT được gửi đi sau này. Xoá MUST dùng được cho cả tin "đang gửi" chưa được server nhận.

### Ảnh, tệp và tin có tải lên

- **FR-018**: Tin có tệp MUST hiện bong bóng ngay khi người dùng chọn gửi, với ảnh xem trước (ảnh/GIF) hoặc tên và kích thước tệp, và tiến trình tải lên trên chính bong bóng.
- **FR-019**: App MUST giữ một bản tệp riêng trên thiết bị cho tới khi tin gửi thành công hoặc bị Xoá, để tự gửi lại và Gửi lại không cần chọn lại tệp; sau đó MUST dọn bản giữ riêng này.
- **FR-020**: Tải lên thất bại MUST tuân theo cùng phân loại lỗi tạm thời / vĩnh viễn như gửi tin (FR-006, FR-008).
- **FR-021**: Nếu bản tệp giữ riêng không còn, tin MUST chuyển "gửi lỗi" và Gửi lại MUST báo rõ cần chọn lại tệp.
- **FR-022**: Tệp đã tải lên thành công nhưng tin chưa gửi được MUST NOT phải tải lên lại khi gửi lại (trừ khi server báo tệp đã không còn hợp lệ).

### Chống trùng phía server

- **FR-023**: Server MUST đảm bảo với mỗi cặp (người gửi, mã tin) chỉ tồn tại tối đa một tin, kể cả khi nhiều yêu cầu cùng mã tới đồng thời.
- **FR-024**: Mọi yêu cầu gửi trùng mã MUST nhận về đúng tin đã lưu, và MUST NOT làm phát lại sự kiện tin mới, thông báo đẩy hay tăng số chưa đọc cho người nhận.
- **FR-025**: Bảo đảm chống trùng MUST có hiệu lực ít nhất trong suốt thời hạn tự gửi lại của client (FR-009) cộng thời gian Gửi lại bằng tay hợp lý; mặc định giữ ít nhất 7 ngày như hiện tại.

### Phạm vi hội thoại

- **FR-026**: FR-001 – FR-025 MUST áp dụng cho hội thoại 1-1, nhóm và My Documents.
- **FR-027**: Phía client MUST gộp phản hồi gửi thành công và sự kiện realtime của cùng một tin thành một bong bóng, bất kể cái nào tới trước.
- **FR-028**: Tin "đang gửi" / "gửi lỗi" MUST hiển thị ở cuối hội thoại phía người gửi (sau mọi tin đã xác nhận); khi gửi thành công, tin MUST được xếp theo thời điểm server nhận.

### Chẩn đoán

- **FR-029**: Client MUST ghi log chẩn đoán cho các chuyển trạng thái của tin chờ gửi (vào hàng, thử lại, lỗi vĩnh viễn, hoàn tất, bị xoá) chỉ gồm mã tin, hội thoại, số lần thử, loại lỗi — MUST NOT ghi nội dung tin hay tệp. Server MUST ghi log mức debug khi gặp yêu cầu trùng mã tin.

### Key Entities

- **Tin chờ gửi (mục hàng đợi)**: một tin người dùng đã bấm gửi nhưng server chưa xác nhận. Gồm: tài khoản soạn, hội thoại đích (1-1 / nhóm / My Documents), mã tin, toàn bộ nội dung cần gửi (văn bản, trả lời, nhắc tên, sticker, danh thiếp, vị trí, đính kèm), thời điểm soạn, thứ tự trong hội thoại, trạng thái, số lần đã thử, thời điểm thử lại kế tiếp, lý do lỗi gần nhất.
- **Tệp chờ tải lên**: bản tệp app giữ riêng gắn với một tin chờ gửi; gồm tên, kích thước, loại, tiến trình tải lên, và kết quả tải lên (nếu đã xong) để không phải tải lại.
- **Mã tin**: định danh do thiết bị sinh cho mỗi tin, dùng chung cho mọi lần gửi lại; cặp (người gửi, mã tin) là duy nhất phía server.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Với tin gửi lúc mất mạng dưới 24 giờ, 100% tới được người nhận sau khi có mạng lại mà người gửi không thao tác gì (miễn là người gửi mở app ít nhất một lần khi có mạng).
- **SC-002**: Khi mạng trở lại và app đang mở, tin chờ bắt đầu được gửi trong vòng 5 giây.
- **SC-003**: 0 tin trùng ở phía người nhận trong bộ kiểm thử gửi đồng thời và gửi lại (ít nhất 20 yêu cầu song song cùng mã tin).
- **SC-004**: 0 tin kẹt ở "đang gửi" sau khi mở lại app: mọi tin hoặc tiến triển, hoặc hiện "gửi lỗi" với Gửi lại / Xoá.
- **SC-005**: Người nhận thấy đúng thứ tự gửi trong 100% trường hợp gửi dồn nhiều tin (gồm trộn văn bản và ảnh) sau khi mất mạng.
- **SC-006**: Người dùng gửi lại được ảnh/tệp lỗi mà không phải chọn lại tệp trong 100% trường hợp bản giữ riêng còn tồn tại.
- **SC-007**: Tin gửi lại có nội dung khớp 100% với lần soạn đầu (trả lời, vị trí, nhắc tên, @Tất cả, đính kèm).
- **SC-008**: Số lần người dùng phải tự bấm "Gửi lại" giảm rõ rệt khi kiểm tay trong điều kiện mạng chập chờn — chỉ còn các ca server từ chối hoặc quá 24 giờ.

## Assumptions

- **Thời hạn tự gửi lại 24 giờ**: đủ để phủ các ca mất mạng thường gặp (đi đường, ngủ qua đêm), mà không làm tin quá cũ tự bật ra giữa cuộc trò chuyện.
- **Tự gửi lại khi app đang chạy** (tiền cảnh, hoặc nền trong khoảng hệ điều hành cho phép). Không có tác vụ nền riêng đánh thức app chỉ để gửi tin; tin chờ sẽ được gửi ở lần mở app kế tiếp.
- **Web**: tin văn bản chờ gửi lưu bền trong trình duyệt như các nền tảng khác. Tệp đính kèm chờ gửi trên web được giữ trong phạm vi bộ nhớ trình duyệt cho phép; nếu trình duyệt không giữ được (tải lại trang, hết hạn mức) thì áp dụng FR-021.
- **Thông báo lỗi**: dùng kiểu thông báo nổi hiện có của app, chỉ cho lỗi vĩnh viễn hoặc khi người dùng thao tác; lỗi tạm thời không bật thông báo.
- **Menu tin nhắn hiện có** được mở rộng thêm lựa chọn cho tin chờ/lỗi; tin chờ/lỗi không có các thao tác chỉ dành cho tin đã gửi (thu hồi, chuyển tiếp, ghim, cảm xúc…).
- **Mã tin** tiếp tục dùng trường mã tin phía client mà server đã hỗ trợ; không đổi hợp đồng API gửi tin cho client cũ.
- Giới hạn kích thước tệp, định dạng cho phép, quyền gửi trong nhóm… giữ nguyên luật hiện có; tính năng này chỉ đổi cách xử lý khi gửi thất bại.

## Dependencies

- Bộ theo dõi kết nối hiện có (phân biệt mất mạng phía máy vs server lỗi) để biết khi nào thử gửi lại.
- Cơ chế làm mới phiên đăng nhập hiện có.
- Luật gộp tin theo mã tin hiện có ở danh sách tin và bộ đệm cục bộ.
- Khoá vòng đời theo tài khoản hiện có (tránh rò trạng thái khi đổi tài khoản).

## Ngoài phạm vi đợt này

- Chuyển tiếp tin, chia sẻ từ hệ thống vào app, chia sẻ từ kho lưu trữ, gửi từ My Documents sang hội thoại khác — các luồng này không hiện tin tạm trong khung chat; giữ nguyên hành vi hiện tại.
- Tạo bình chọn, nhắc hẹn, ghi chú — đi qua luồng tạo riêng.
- Soạn tin hoàn toàn offline khi chưa từng tải hội thoại, hay mở hội thoại mới lúc không có mạng.
- Tác vụ nền đánh thức app để gửi khi app đã đóng hẳn.
- Trạng thái "đã nhận" / "đã xem" — không thay đổi.
- Dấu "gửi lỗi" / "đang gửi" trên dòng xem trước của danh sách hội thoại.
- Tiếp tục tải lên dở dang từ byte đang dừng (resumable upload); tải lên lại từ đầu là chấp nhận được.
- Tải lên bản ghi âm: vẫn do ô soạn tin thực hiện như hiện nay; chỉ bước gửi tin thoại (sau khi đã tải lên) đi qua hàng đợi.
