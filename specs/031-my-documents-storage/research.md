# Research: My Documents đợt 2 — dung lượng, lưu tạm và dọn dẹp

**Feature**: 031-my-documents-storage | **Date**: 2026-08-02

Bảy quyết định kỹ thuật. R1 là quyết định nặng nhất và nó **sửa lại một lựa chọn của đợt 1**.

---

## R1 — Diện lưu trữ thuộc về MỤC TRONG KHO, không thuộc về tệp

**Vấn đề**: đợt 1 đặt `storage_class` + `expires_at` lên bảng `attachments` (V50), dự trù đợt 2 sẽ đọc. Khi bắt tay vào hành vi thật thì chỗ đặt này **hỏng**, vì nó va thẳng vào một bất biến khác của chính đợt 1:

> INV-06 (030): bản sao trong kho trỏ tới **cùng** `attachment_id` với tin gốc — không tạo object mới trên MinIO (FR-010).

Nghĩa là khi người dùng lưu một ảnh từ hội thoại 1-1 vào kho, tin trong DM và mục trong kho **dùng chung một dòng `attachments`**. Nếu kho đang đầy và ta đánh dòng đó là `TEMPORARY` + hết hạn sau 30 ngày, thì đến hạn ta sẽ xoá mất tệp của **tin nhắn trong DM** — người dùng chưa từng yêu cầu điều đó. Vi phạm trực tiếp FR-015 và SC-006.

**Decision**: đưa diện lưu trữ về đúng chủ của nó — **mục trong kho**. Tạo bảng riêng `my_document_items`, mỗi dòng là một nội dung chiếm dung lượng trong kho của một người, mang `storage_class`, `expires_at`, `size_bytes` và loại nội dung. Hai cột trên `attachments` bị **gỡ bỏ** ở migration của đợt này.

**Rationale**:

- Một tệp có thể xuất hiện ở nhiều nơi với vòng đời khác nhau; diện lưu trữ là quan hệ *người dùng ↔ mục trong kho*, không phải thuộc tính của byte trên đĩa.
- Bảng riêng giữ toàn bộ đợt này gói trong một module xoá được (Nguyên tắc V) — bỏ tính năng chỉ cần drop một bảng, không đụng `messages` hay `attachments`.
- `messages` là bảng phân mảnh theo thời gian và dùng chung cho mọi hội thoại; thêm hai cột chỉ kho mới dùng là bẩn và khó gỡ.
- Có sẵn `size_bytes` trong dòng item nên phép tính dung lượng không phải chạm bảng `messages` phân mảnh.

**Gỡ hai cột `attachments` chứ không để hoang** — vì để lại sẽ có hai nguồn sự thật cho cùng một khái niệm, và nguồn sai lại là nguồn dễ nhìn thấy hơn. An toàn vì đợt 1 tự ghi nhận (INV-11) rằng chưa có đường ghi nào sinh `TEMPORARY`: mọi dòng hiện có đều là `PERMANENT` mặc định, drop không mất thông tin nào.

**Alternatives considered**:

- *Giữ nhãn trên `attachments`, chỉ áp `TEMPORARY` cho tệp upload thẳng vào kho*: hạn mức thủng ngay — nội dung lưu từ hội thoại khác (đường chính của kho) sẽ luôn dài hạn.
- *Nhân bản tệp khi lưu vào kho để mỗi bản có vòng đời riêng*: phá FR-010 của đợt 1 và làm dung lượng thật tăng gấp đôi — đúng thứ hạn mức đang cố kiểm soát.
- *Thêm cột vào `messages`*: xem trên; cột hầu như NULL trên bảng phân mảnh dùng chung.

---

## R2 — Mức đã dùng tính bằng truy vấn, không nuôi một con số tổng

**Decision**: `usedBytes` = tổng `size_bytes` của các `my_document_items` thuộc chủ kho, diện `PERMANENT`, **DISTINCT theo `attachment_id`**. Phân rã theo loại là cùng truy vấn đó nhóm theo `kind`. Không có bảng đếm, không cache.

**Rationale**: quy mô cá nhân (hàng trăm tới hàng nghìn dòng) nên một `SUM` có index theo `owner_id` là dưới mười mili-giây. Con số nuôi sẵn sẽ trôi khỏi thực tế mỗi khi có một đường xoá quên cập nhật — mà đợt này có tới ba đường xoá (thủ công, hết hạn, dọn rác tin nhắn cũ).

`DISTINCT attachment_id` là bắt buộc chứ không phải tối ưu: người dùng lưu cùng một tệp hai lần thì kho chỉ tốn một lần dung lượng, và FR-002 nói đúng điều đó.

**Alternatives considered**: cột `used_bytes` trên `users` cập nhật tăng/giảm (nhanh hơn, nhưng trôi số và cần job đối soát — đổi một truy vấn rẻ lấy một lớp nợ); materialized view (thêm hạ tầng làm mới cho bài toán chưa có vấn đề hiệu năng).

---

## R3 — Phân loại diện lưu trữ đọc trạng thái TRƯỚC lượt lưu

**Decision**: `MyDocumentsStorageClassifier` trả `PERMANENT` khi `usedBytes < quota` tại thời điểm bắt đầu lưu, ngược lại trả `TEMPORARY` + `expiresAt = now + ttl`. Không khoá bảng, không so sánh `usedBytes + sizeMới`.

**Rationale**: hạn mức là hàng rào mềm, không phải ràng buộc tài chính. Cho một lượt lưu vượt trần thì tệp vào kho nguyên vẹn và người dùng thấy ngay cảnh báo "đã vượt" — dễ hiểu hơn nhiều so với việc một tệp bị xếp lưu tạm chỉ vì nó *sẽ* làm tràn. Hai thiết bị lưu song song có thể cùng thấy "còn chỗ": kho vượt trần một chút, lượt sau tự vào diện lưu tạm. Chấp nhận, và đã ghi thành edge case trong spec.

Điểm cắm là **hai** đường đưa nội dung vào kho, cả hai đã tồn tại từ đợt 1: `MyDocumentsMessageService.send` (gửi trực tiếp) và `MyDocumentsSaveService.save` (lưu từ hội thoại khác). Cùng gọi một classifier để luật hạn mức chỉ có một bản.

**Alternatives considered**: khoá bi quan theo chủ kho khi lưu (chính xác tuyệt đối, đổi lại một điểm tranh chấp trên đường nóng để đổi lấy độ chính xác không ai đo được); tính theo `usedBytes + size` (chặt hơn nhưng gây bất ngờ như trên).

---

## R4 — Xoá thật trong kho tái dùng lõi dọn của `MessageGcJob`

**Decision**: xoá mục trong kho đi qua `MessagePurgeService.purge` (đã có, dọn cả dữ liệu con rồi xoá cứng), còn phần "chỉ xoá object khi không còn tin nào tham chiếu" được **tách khỏi** `MessageGcJob` thành collaborator dùng chung `AttachmentReferenceCleaner` trong package `attachment/`.

**Rationale**: quy tắc ở `MessageGcJob.cleanupAttachmentOf` chính xác là thứ FR-024 yêu cầu, gồm cả nhánh tin cũ chỉ có `attachment_url`. Chép lại sang `mydocuments/` là nhân bản một quy tắc an toàn dữ liệu ở hai nơi — đúng loại nhân bản Nguyên tắc IV cấm. Tách ra giữ nguyên hành vi, và cả hai job cùng dùng.

Xoá trong kho là xoá cứng ngay, **không** đi qua grace period 30 ngày của `MessageGcJob`: kho chỉ có một thành viên, người dùng vừa xác nhận, và mục đích của thao tác là lấy lại chỗ ngay — giữ lại 30 ngày thì màn dọn dẹp không giải phóng được gì (FR-025).

**Alternatives considered**: soft-delete rồi để `MessageGcJob` dọn (dung lượng không giảm trong 30 ngày — vô nghĩa với mục đích của màn dọn dẹp); viết đường xoá riêng trong `mydocuments/` (nhân bản quy tắc tham chiếu).

---

## R5 — Hết hạn dọn bằng job riêng, không ghép vào job có sẵn

**Decision**: `MyDocumentsExpiryJob` với cron riêng, mặc định 03:00 — sau `MessageGcJob` (02:00) và `AttachmentGcJob` (02:30). Quét `my_document_items` có `expires_at < now`, xoá theo đúng đường của R4, rồi phát một sự kiện realtime cho mỗi chủ kho bị ảnh hưởng.

**Rationale**: ba job dọn ba đối tượng khác nhau với ba lý do khác nhau; ghép chung tạo một hàm phải giải thích bằng chữ "và". Cron tách rời cũng cho phép bật/tắt và chỉnh nhịp riêng khi vận hành. Xếp sau hai job kia để không tranh nhau xoá cùng một object trong cùng một phút.

**Alternatives considered**: dọn lười khi người dùng mở kho (nội dung quá hạn vẫn tính dung lượng với người ít mở app — trái FR-014); ghép vào `AttachmentGcJob` (job đó quét theo `status`, không theo chủ sở hữu; trộn vào sẽ phải thêm nhánh điều kiện vào một job đang đúng).

---

## R6 — Màn dọn dẹp là màn riêng, không nhồi vào `storage_screen`

**Decision**: dựng `documents_cleanup_screen.dart` trong `features/chat/my_documents/`. `storage_screen.dart` giữ nguyên vai trò duyệt theo ngày, chỉ nhận thêm nhãn lưu tạm trên từng ô.

**Rationale**: `storage_screen.dart` đã 980 dòng và tổ chức quanh trục *thời gian* (nhóm theo ngày, cuộn vô hạn). Màn dọn dẹp tổ chức quanh trục *kích thước*, có chế độ chọn nhiều và thanh hành động — nhồi chung sẽ tạo một widget hai chế độ mà mỗi lần sửa đều phải đọc cả hai. Hai màn tách rời dùng chung repository và ô xem trước.

**Alternatives considered**: thêm tab "Dung lượng" vào `storage_screen` (rẻ hơn lúc viết, đắt hơn mọi lần sửa sau).

---

## R7 — Cấu hình theo `AppProperties`, đơn vị MB ở env

**Decision**: thêm `AppProperties.MyDocuments(quotaMb, warnPercent, temporaryTtlDays, expiryCron)` với env `APP_MY_DOCUMENTS_QUOTA_MB=100`, `APP_MY_DOCUMENTS_WARN_PERCENT=80`, `APP_MY_DOCUMENTS_TEMPORARY_TTL_DAYS=30`, `APP_MY_DOCUMENTS_EXPIRY_CRON=0 0 3 * * *`. Backend quy đổi sang byte một lần khi khởi tạo; API trả byte để client không phải đoán đơn vị.

**Rationale**: MB ở env cho người vận hành đọc được ngay, byte ở API cho client tính phần trăm chính xác. Cùng cách `app.storage.max-*-mb` đang làm, nên không thêm quy ước mới.

Hạn mức và ngưỡng cảnh báo **do server trả về** trong mỗi phản hồi dung lượng chứ không hard-code ở client — đổi env là mọi nền tảng đổi theo, không cần phát hành lại app (FR-008).

---

## Phụ lục — điểm cần khoá bằng test

| Rủi ro | Test bắt buộc |
|---|---|
| Xoá/hết hạn trong kho làm mất tệp của tin ở hội thoại khác (R1) | IT: lưu ảnh từ DM vào kho → xoá mục trong kho → tin DM vẫn tải được ảnh |
| Cùng tệp lưu hai lần bị tính hai lần (R2) | IT: lưu cùng một tin hai lần → `usedBytes` không đổi |
| Nội dung lưu tạm bị tính vào dung lượng (FR-003) | IT: kho vượt trần → lưu thêm → `usedBytes` giữ nguyên |
| Hạ hạn mức làm xoá dữ liệu (FR-016) | IT: hạ `quotaMb` → không dòng nào đổi diện, không dòng nào bị xoá |
| Kho phát sinh push (FR-027) | IT: mọi thao tác của đợt này → 0 lượt gọi push |
