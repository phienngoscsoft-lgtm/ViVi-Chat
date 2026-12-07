# Phase 0 — Nghiên cứu & quyết định kỹ thuật

**Feature**: 029-room-permissions | **Date**: 2026-08-02

Sáu quyết định dưới đây định hình phần còn lại của thiết kế. Mỗi mục ghi cả phương án bị loại, vì phương án bị loại thường quay lại dưới dạng "sao không làm đơn giản hơn?" ở review sau.

---

## QĐ-A — Lưu cấu hình ở bảng riêng, không phải cột trên `conversations`

**Quyết định**: bảng `room_settings`, khoá chính là `conversation_id`, quan hệ 1-1.

**Lý do**: `conversations` là bảng nóng nhất hệ thống và dùng chung cho cả DM lẫn nhóm. Thêm 7 cột boolean vào đó nghĩa là mọi DM mang theo 7 cột vô nghĩa, và mọi truy vấn danh sách hội thoại đọc thêm dữ liệu không bao giờ dùng tới. Bảng riêng cũng dễ xoá (Nguyên tắc V của constitution): bỏ tính năng chỉ cần drop một bảng và một cổng, không phải viết migration gỡ cột khỏi bảng đang chạy.

**Phương án đã loại**:

- *7 cột boolean trên `conversations`*: ít file hơn, không phải join. Loại vì làm bẩn bảng dùng chung và khó gỡ.
- *Một cột JSONB `settings` trên `conversations`*: linh hoạt, thêm cờ không cần migration. Loại vì mất kiểm tra kiểu ở tầng CSDL, không đặt được `NOT NULL DEFAULT` cho từng cờ, và biến mọi lỗi chính tả tên cờ thành lỗi lúc chạy. Với đúng 7 cờ đã biết trước, linh hoạt đó không mua được gì.

---

## QĐ-B — Thiếu hàng cấu hình nghĩa là "dùng mặc định", không phải lỗi

**Quyết định**: đường đọc trả về bộ mặc định khi không tìm thấy hàng. Migration vẫn backfill cho mọi nhóm hiện có, và tạo nhóm mới vẫn chèn hàng.

**Lý do**: backfill và tạo hàng là hai đường có thể lỡ (nhóm tạo ra đúng lúc đang triển khai; backfill chạy trên bản sao chưa đồng bộ; ai đó xoá hàng bằng tay). Nếu thiếu hàng ném lỗi thì một sơ suất vận hành biến thành nhóm không dùng được — hỏng nặng hơn nhiều so với việc chạy bằng mặc định. Đọc khoan dung cũng khiến thao tác tạo nhóm idempotent theo đúng Nguyên tắc III.

**Phương án đã loại**: *bắt buộc có hàng, ném lỗi nếu thiếu*. Bắt lỗi dữ liệu sớm hơn, nhưng đổi bằng rủi ro nhóm chết. Không đáng.

---

## QĐ-C — Mốc tham gia nâng "sàn thời gian" sẵn có, không thành điều kiện lọc mới

**Quyết định**: tầng service tính `visibleFrom = max(historyClearedAt, cờ bật ? EPOCH : joinedAt)` rồi truyền xuống truy vấn như một tham số, thay thế biểu thức `COALESCE(history_cleared_at, epoch)` đang có.

**Lý do**: các truy vấn lịch sử đã có sẵn đúng khái niệm "chỉ lấy tin sau mốc này" cho tính năng xoá lịch sử phía tôi. Mốc tham gia là cùng một loại khái niệm, nên nó thuộc về cùng một chỗ. Cách này giữ kế hoạch truy vấn nguyên hình dạng (không join thêm bảng), và quan trọng hơn: cho ra **một** giá trị dùng lại được ở cả bảy lối đọc, thay vì bảy bản sao của cùng một luật.

**Phương án đã loại**:

- *Thêm `AND m.created_at > cm.joined_at` khi cờ tắt*: mỗi truy vấn tự viết luật riêng, và bảy chỗ sẽ trôi khác nhau theo thời gian — đúng kiểu hỏng mà FR-020 sinh ra để chặn.
- *Join `room_settings` thẳng trong SQL*: đọc cấu hình lặp lại ở mọi truy vấn, và đưa quyết định nghiệp vụ xuống tầng SQL, ngược Nguyên tắc II.

---

## QĐ-D — Nhãn vai trò lọc ở client, không ở server

**Quyết định**: server luôn trả `senderRole` trong payload tin nhóm; cờ "Đánh dấu tin nhắn từ trưởng/phó nhóm" chỉ quyết định client có vẽ nhãn hay không.

**Lý do**: vai trò của thành viên vốn đã công khai với mọi thành viên qua `GET /api/rooms/{id}/members`. Giấu nó trong payload tin nhắn không bảo vệ được gì — chỉ tạo cảm giác an toàn giả. Ngược lại, lọc ở server nghĩa là mỗi lần gạt cờ, mọi client đang mở nhóm phải nạp lại toàn bộ lịch sử để nhãn biến mất, cho một thay đổi thuần thẩm mỹ.

**Cần ghi nhớ**: FR-021 ("thực thi ở server") nói về **quyền** — ai được làm gì. Nó không nói về hiển thị. Người đọc code sau này rất dễ thấy chỗ này "không nhất quán" và sửa thành lọc server. Đó là lý do quyết định này được viết ra đây.

**Phương án đã loại**: *server bỏ `senderRole` khi cờ tắt*. Nhất quán bề mặt với FR-021, nhưng trả giá bằng nạp lại lịch sử cho một thay đổi hiển thị.

---

## QĐ-E — Sự kiện realtime mang toàn bộ cấu hình, không phải phần thay đổi

**Quyết định**: `room.settings.updated` chứa cả 7 cờ ở giá trị mới nhất.

**Lý do**: payload delta buộc client phải giữ trạng thái đúng và áp thay đổi theo thứ tự. Lỡ một sự kiện (mất mạng chớp nhoáng, tab ngủ) là trạng thái lệch vĩnh viễn cho tới khi nạp lại, mà client không có cách nào biết mình đang lệch. Bộ đầy đủ thì mỗi sự kiện là một lần đồng bộ hoàn chỉnh: nhận được là đúng, bỏ lỡ thì sự kiện kế tiếp sửa xong. Bảy giá trị boolean không đáng để tối ưu kích thước.

**Phương án đã loại**: *chỉ gửi cờ vừa đổi*. Nhỏ hơn vài chục byte, đổi lấy một loại lỗi không quan sát được.

---

## QĐ-F — Hai câu hỏi quyền là hai đường riêng, không gộp

**Quyết định**: `verifyPermission(caller, conversation, permission)` trả lời "được tạo nội dung mới không". Một helper riêng trả lời "được sửa nội dung đã có không" (người tạo hoặc quản trị viên). Cả hai đặt cạnh nhau nhưng không trộn.

**Lý do**: FR-015 nói rõ hai chuyện độc lập. Nếu gộp, tắt quyền "Tạo mới bình chọn" sẽ đồng thời tước khả năng người tạo đóng chính bình chọn của họ — hành vi sai mà không ai yêu cầu. Ba bản sao `verifyCreatorOrAdmin` hiện có vẫn phải gom về một chỗ (Nguyên tắc IV: lặp ở 3 chỗ là tín hiệu tách), nhưng gom thành helper riêng chứ không nhét vào enum quyền.

**Phương án đã loại**: *một cổng duy nhất cho mọi câu hỏi quyền trong nhóm*. Trông gọn hơn, nhưng ép hai ngữ nghĩa khác nhau vào một chữ ký — đúng loại abstraction sai mà constitution cảnh báo là "đắt hơn duplication".

---

## Điểm đã khảo sát, không cần nghiên cứu thêm

| Câu hỏi | Kết luận |
|---|---|
| Có sẵn cơ chế đẩy realtime tới nhóm không? | Có — `OutboxService.saveEvent(channel, payload)` với kênh `chat:room:{id}`, đang dùng cho tin nhắn. Không cần cơ chế mới. |
| Có sẵn đường tạo tin hệ thống không? | Có — tin "Nhóm đã được tạo" đi qua cùng đường persist. Tái dùng cho FR-024a. |
| Vai trò lưu ở đâu? | `conversation_members.role` (`admin`/`member`); trưởng nhóm là `conversations.created_by`. Không cần thêm cấp vai trò. |
| Mốc tham gia lưu ở đâu? | `conversation_members.joined_at`, đã tồn tại từ V1. Người rời rồi vào lại được ghi lại `joined_at` mới — thoả US4 kịch bản 4 mà không cần làm gì thêm. |
| Số migration tiếp theo? | V49 (mới nhất là V48). |
