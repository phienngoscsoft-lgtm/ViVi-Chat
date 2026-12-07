# Feature Specification: Message Actions on DM

**Feature Branch**: `003-message-actions`

**Created**: 2026-05-17

**Status**: Draft

**Input**: User description: "Mở rộng UX hành động trên từng tin nhắn DM: 10 hành động trong context menu (Reply / Forward / Copy / Pin / Bookmark / Multi-select / Details / More / Recall / Delete-for-me). Phạm vi feature này tập trung 7 mục chưa có persist server-side, đồng bộ realtime cho cả hai phía, idempotent với retry."

## Clarifications

### Session 2026-05-17

> Các quyết định mặc định đã chọn (informed defaults — có thể điều chỉnh qua `/speckit-clarify` nếu cần):
>
> 1. **Cửa sổ thu hồi (recall window)** mặc định **24 giờ** kể từ `createdAt` của tin. Sau 24h, action recall trả 409 "RECALL_WINDOW_EXPIRED" và biến mất khỏi menu (action "Thu hồi" chỉ render khi `isMe && now - createdAt < 24h`). **(Override ở Round 2 — Zalo-aligned: bỏ giới hạn thời gian, xem Q1 phía dưới.)**
> 2. **Recall không xoá** reactions/pin/bookmark gắn với tin: dữ liệu vẫn tồn tại nhưng UI render placeholder "Tin nhắn đã thu hồi"; pin/bookmark vẫn point được nhưng banner hiển thị placeholder text; reactions count vẫn giữ. **(Override ở Round 2 — Zalo-aligned: cascade xoá reactions + pin, chỉ giữ bookmark, xem Q2 phía dưới.)**
> 3. **Forward không nhúng tham chiếu nguồn vào text**: text giữ nguyên, không thêm "(Forwarded from X)". Server lưu `forwardedFromMessageId` ở metadata để phía nhận tuỳ chọn hiển thị nhãn "Đã chuyển tiếp" nếu muốn (phạm vi spec hiện tại: lưu DB nhưng UI chỉ hiển thị tin bình thường). **(Override ở Round 2 — Zalo-aligned: bật nhãn "Đã chuyển tiếp" trong UI, xem Q3 phía dưới.)**
> 4. **Bookmark giới hạn 500 mục/người dùng** (đủ rộng cho cá nhân; vượt ngưỡng → 409 "BOOKMARK_LIMIT_REACHED" + UI gợi ý bỏ bookmark cũ). Không có UI quản lý batch trong scope này. **(Override ở Round 2: nâng lên 1000 cho gần Zalo.)**
> 5. **Delete-for-me không thể undo**. Sau khi xoá, dù reload hay re-login, tin vẫn ẩn ở phía caller. Không có thùng rác / lịch sử xoá riêng.
> 6. **"Tuỳ chọn khác"** trong scope này scaffold submenu với 2 stub item: "Sao chép link tin nhắn" (placeholder generate deep-link nhưng chỉ alert "đang phát triển") và "Báo cáo tin nhắn" (placeholder alert). Mục tiêu là framework để mở rộng — không implement lõi. **(Override ở Round 2: đổi 2 stub theo Zalo — "Lưu cloud của tôi" và "Đọc thành tiếng", xem Q5 phía dưới.)**

### Session 2026-05-17 (Round 2 — Zalo-aligned)

> Người dùng yêu cầu: "tìm hiểu và phân tích về Zalo, giống nó nhất có thể". Năm câu hỏi ambiguity còn lại được auto-resolve theo behavior thực tế của Zalo (kiến thức training + UX baseline đã chuẩn hoá trong cộng đồng người dùng Việt). Các thay đổi này **override** các default ở phần trên khi mâu thuẫn.

- Q1: Cửa sổ thời gian thu hồi tin của chính mình là bao lâu?
  → A: **Không giới hạn thời gian**. Zalo cho phép sender thu hồi tin của chính mình bất kỳ lúc nào, không có chốt 24h/1h như WhatsApp/Messenger. Action "Thu hồi" luôn hiển thị trên tin của caller (trừ khi đã thu hồi rồi). Server không tính `now - createdAt`.
- Q2: Recall có cascade xoá reactions / pin / bookmark gắn với tin không?
  → A: **Cascade xoá reactions + tự bỏ pin; bookmark giữ (UI placeholder)**. Theo Zalo, tin đã thu hồi coi như nội dung không tồn tại → reactions biến mất khỏi UI cả hai phía, pin tự gỡ khỏi banner. Bookmark cá nhân vẫn giữ entry trong "Tin nhắn quan trọng" nhưng nội dung hiển thị placeholder để user nhớ có gì đã được lưu.
- Q3: Tin được forward có hiển thị nhãn nguồn không?
  → A: **Có — nhãn "Đã chuyển tiếp"** hiển thị nhỏ phía trên text bubble (kiểu italic xám). Server lưu `forwardedFromMessageId` và client luôn render label khi flag bật. KHÔNG hiển thị tên người gửi gốc (vì có thể ngoài DM hiện tại — rò rỉ thông tin).
- Q4: Forward có cho phép chọn nhiều người nhận trong một lần không?
  → A: **Có — multi-recipient**. Tương tự Zalo "Chuyển tiếp đến": chọn N tin × M người nhận (mặc dù DM hiện chưa có nhóm, vẫn cho phép multi-DM-đích). Idempotent theo `clientBatchId`, atomic theo recipient (fail một recipient → rollback toàn batch).
- Q5: Reply tới tin đã thu hồi và submenu "Tuỳ chọn khác" hiển thị gì?
  → A (Reply): **Cấm reply tin đã thu hồi** — action "Trả lời" KHÔNG xuất hiện trong context menu của tin có `isRecalled=true`. Nếu user đang soạn reply và tin gốc bị recall trước khi gửi, composer tự huỷ reply ref (giống cancel) và thông báo "Tin nhắn gốc đã thu hồi".
  → A (Submenu "Tuỳ chọn khác"): scaffold 2 stub item theo Zalo — **"Lưu cloud của tôi"** và **"Đọc thành tiếng"**. Tap → alert "đang phát triển". (Bỏ "Báo cáo tin nhắn" — không phù hợp với DM cá nhân Zalo; "Sao chép link tin nhắn" có thể chuyển thành phần "More" cấp 3 sau.)

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Trả lời có ngữ cảnh (quote reply) (Priority: P1)

Người dùng đang trong một DM dài, muốn phản hồi cụ thể về một tin cách đó vài phút mà không cần trích dẫn thủ công. Họ giữ/right-click tin gốc, chọn "Trả lời", soạn nội dung và gửi. Tin mới đính kèm trích đoạn tin gốc (tên người gửi + đoạn text ngắn), cả hai phía thấy đồng bộ realtime và sau khi reload.

**Why this priority**: Đây là tương tác cơ bản người dùng trông đợi ở mọi app chat hiện đại; thiếu nó khiến app cảm giác "yếu" so với Zalo/Messenger. Reply cũng là tiền đề cho nhiều luồng khác (focused conversation, mention…).

**Independent Test**: Alice gửi 3 tin liên tiếp cho Bob. Bob nhấp giữ vào tin số 1 → "Trả lời" → gõ "ý số 1 hay đó" → gửi. Verify: (a) bubble mới của Bob hiển thị quote tin số 1 phía trên text; (b) Alice nhận realtime thấy bubble Bob cùng quote; (c) cả hai reload trang → quote vẫn còn nguyên ngữ cảnh; (d) tap vào quote → cuộn về tin gốc.

**Acceptance Scenarios**:

1. **Given** Bob đang ở DM với Alice và có ≥1 tin của Alice, **When** Bob chọn "Trả lời" trên tin của Alice, soạn "đồng ý" và gửi, **Then** tin mới của Bob hiển thị quote tin Alice (tên + snippet) và Alice nhận realtime cùng quote.
2. **Given** Bob đã gửi tin trả lời tin X, **When** Alice reload trang chat, **Then** tin của Bob vẫn hiển thị quote X đầy đủ.
3. **Given** Bob đang soạn reply tin X, **When** Bob nhấp X trên reply preview để huỷ quote, **Then** preview biến mất và tin gửi đi không có quote.
4. **Given** Alice gửi reply tin X, **When** X bị thu hồi sau đó, **Then** quote trong tin Alice tự cập nhật thành "Tin nhắn đã thu hồi" (cả Alice và Bob thấy đồng bộ).

---

### User Story 2 — Thu hồi tin nhắn đã gửi (recall) (Priority: P1)

Người dùng vừa gửi nhầm một tin (sai chính tả, sai người nhận, nhạy cảm), muốn rút lại trong vài phút đầu. Họ giữ tin của mình, chọn "Thu hồi", xác nhận. Tin biến mất khỏi cả hai phía, thay bằng placeholder "Tin nhắn đã thu hồi" để bảo toàn ngữ cảnh hội thoại.

**Why this priority**: Là red-line UX của chat 1-1 — không có recall thì user phải xin lỗi, gửi tin chữa cháy, hoặc rời app. Đồng thời cài chốt thời gian (24h) tránh recall lạm dụng.

**Independent Test**: Alice gửi "lương tháng này là 50tr" nhầm Bob (thay vì sếp). Alice giữ tin đó → "Thu hồi" → xác nhận. Verify: (a) bubble của Alice ngay lập tức thay thành "Tin nhắn đã thu hồi" với icon, không còn text gốc; (b) Bob nhận realtime, bubble bên Bob cũng đổi thành "Tin nhắn đã thu hồi"; (c) Bob/Alice reload → vẫn placeholder; (d) Alice thu hồi một tin cũ 6 tháng tuổi → vẫn được phép (không giới hạn thời gian, theo Zalo).

**Acceptance Scenarios**:

1. **Given** Alice vừa gửi tin "test" trong DM với Bob, **When** Alice chọn "Thu hồi", **Then** bubble cả hai phía hiển thị placeholder "Tin nhắn đã thu hồi" và không lộ text gốc.
2. **Given** tin của Alice đã được Bob react ❤️ và Alice react 👍, **When** Alice thu hồi, **Then** mọi reactions trên tin bị xoá khỏi cả hai phía (UI không còn thấy emoji nào trên placeholder).
3. **Given** tin đã được Bob ghim, **When** Alice (sender) thu hồi, **Then** tin tự bị bỏ ghim — banner ghim không còn entry này; pin event log "auto-unpin-by-recall" được phát realtime cho cả hai phía.
4. **Given** tin được Alice gửi cách đây 6 tháng, **When** Alice mở context menu, **Then** mục "Thu hồi" VẪN xuất hiện và recall thành công (không giới hạn thời gian theo Zalo).
5. **Given** Bob không phải sender, **When** Bob mở menu tin của Alice, **Then** mục "Thu hồi" KHÔNG xuất hiện. Nếu Bob gọi API recall trực tiếp → 403 RECALL_FORBIDDEN.
6. **Given** Alice đã bookmark tin của chính mình, **When** Alice thu hồi tin đó, **Then** bookmark giữ entry trong "Tin nhắn quan trọng" nhưng hiển thị placeholder "Tin nhắn đã thu hồi" (không tự xoá bookmark).

---

### User Story 3 — Xoá chỉ ở phía tôi bền vững (Priority: P1)

Người dùng muốn ẩn các tin lộn xộn ở khung chat của mình (vd tin cũ vô nghĩa, tin spam đã được peer xin lỗi) mà không can thiệp lên peer. Thao tác phải bền: reload, đổi thiết bị, đăng nhập lại — tin vẫn ẩn ở phía mình.

**Why this priority**: Local-only delete hiện tại (skeleton có sẵn) là **false advertising** — user xoá xong reload thấy lại, sẽ mất niềm tin. Đây là bug-as-feature cần đóng càng sớm càng tốt.

**Independent Test**: Alice xoá 2 tin cũ "ở phía tôi". Reload trang, đăng nhập trên máy khác. Verify: (a) hai tin đó không hiển thị; (b) ở phía Bob 2 tin vẫn còn nguyên (verify qua tài khoản Bob trong tab khác); (c) Bob gửi reply tin Alice đã xoá → Alice vẫn thấy tin của Bob (kể cả quote tin đã xoá), nhưng tin gốc của Alice vẫn ẩn.

**Acceptance Scenarios**:

1. **Given** Alice đang xem DM có 10 tin, **When** Alice chọn "Xoá chỉ ở phía tôi" trên 1 tin, **Then** tin biến khỏi UI Alice ngay lập tức; reload → vẫn ẩn.
2. **Given** Alice đã xoá tin X ở phía mình, **When** Bob nhìn DM, **Then** tin X vẫn hiển thị bình thường ở phía Bob.
3. **Given** Alice xoá ở phía mình tin X, **When** Bob trả lời tin X (quote), **Then** Alice nhận tin reply của Bob nhưng quote không thể trỏ lại tin X (hiển thị "Tin nhắn đã bị ẩn ở phía bạn" hoặc tương đương).
4. **Given** Alice trong chế độ multi-select chọn 5 tin, **When** Alice chọn "Xoá ở phía bạn", **Then** cả 5 tin biến khỏi UI Alice (và chỉ Alice).

---

### User Story 4 — Chuyển tiếp tin tới nhiều người nhận (Forward, multi-recipient) (Priority: P2)

Người dùng muốn share một tin (hoặc nhiều tin chọn cùng) trong DM hiện tại sang nhiều DM khác cùng một lúc. Họ chọn "Chia sẻ" → màn chọn đích hiện danh sách hội thoại gần đây + ô search user, cho phép tick chọn **nhiều người nhận** → gửi. Mỗi người nhận thấy tin với nhãn "Đã chuyển tiếp".

**Why this priority**: Hữu ích nhưng không "thiếu thì gãy" như P1; có thể tạm dùng copy + paste. Tuy nhiên là chức năng cốt lõi của Zalo để tin tức lan ra; multi-recipient tăng giá trị mỗi lần forward gấp N.

**Independent Test**: Alice mở DM với Bob, giữ một tin → "Chia sẻ" → màn chọn đích → tick Carol + Dave + Eve → nhấn Gửi. Verify: (a) cả 3 người (Carol/Dave/Eve) nhận realtime một tin mới với text giống nguyên gốc và nhãn "Đã chuyển tiếp" phía trên; (b) DM Alice-Carol/Alice-Dave/Alice-Eve cùng nhảy lên đầu list hội thoại của Alice; (c) idempotent: gửi lại cùng `clientBatchId` không tạo tin trùng.

**Acceptance Scenarios**:

1. **Given** Alice đang ở DM với Bob và có một tin của Bob, **When** Alice forward tin tới Carol + Dave + Eve, **Then** mỗi người nhận thấy một tin mới với text giống nguyên + nhãn "Đã chuyển tiếp"; DM Alice-* tương ứng nhảy lên đầu list.
2. **Given** Alice chọn 3 tin trong multi-select, **When** Alice forward tới Carol + Dave, **Then** mỗi người nhận thấy 3 tin riêng theo đúng thứ tự thời gian gốc, mỗi tin có nhãn "Đã chuyển tiếp" — tổng 6 tin mới được tạo (3 tin × 2 người).
3. **Given** Alice forward batch với một recipient là chính Alice và một recipient là Carol, **When** server nhận yêu cầu, **Then** toàn batch bị từ chối với lỗi 400 SELF_FORWARD_NOT_ALLOWED (atomic — Carol cũng KHÔNG nhận tin).
4. **Given** Alice gửi forward request lần 2 với cùng `clientBatchId` (retry), **When** server xử lý, **Then** không tạo tin trùng ở bất kỳ recipient nào — trả về kết quả lần đầu.
5. **Given** Alice forward một tin đã bị Bob recall, **When** Alice nhấn gửi, **Then** server từ chối với 409 MESSAGE_RECALLED; không tin nào được tạo.

---

### User Story 5 — Đánh dấu (Bookmark) cá nhân (Priority: P2)

Người dùng muốn lưu nhanh các tin quan trọng (địa chỉ, mã OTP người khác gửi, ý hay) để xem lại sau. Họ bookmark tin; bookmark là cá nhân, không hiển thị cho peer; có thể xem danh sách bookmark trong screen riêng.

**Why this priority**: Tăng giá trị "trí nhớ thứ hai" nhưng không phải MVP hành vi chat. Phụ thuộc auth + history đã có sẵn.

**Independent Test**: Alice bookmark 3 tin từ 2 DM khác nhau. Mở màn "Tin nhắn đã đánh dấu" (entry điểm từ nav rail / menu) → thấy 3 tin với chỉ báo cuộc trò chuyện gốc → tap → mở DM tương ứng và cuộn tới tin. Bob mở app cùng lúc → không thấy gì khác lạ ở phía mình.

**Acceptance Scenarios**:

1. **Given** Alice đang xem DM, **When** Alice bookmark tin X, **Then** icon star trên bubble bật lên; reload → vẫn bật; Bob mở app → không thấy chỉ báo bookmark trên tin X.
2. **Given** Alice bookmark 3 tin từ DM với Bob + 2 tin từ DM với Carol, **When** Alice mở màn "Đã đánh dấu", **Then** thấy 5 tin sort theo thời gian bookmark giảm dần, mỗi tin kèm tên DM gốc.
3. **Given** Alice đã có 500 bookmark, **When** Alice thử bookmark tin thứ 501, **Then** server từ chối với lỗi rõ ràng và UI gợi ý bỏ bookmark cũ.
4. **Given** tin Alice bookmark bị recall, **When** Alice mở màn bookmark, **Then** entry hiển thị placeholder "Tin nhắn đã thu hồi" và vẫn tap được để mở DM gốc.

---

### User Story 6 — Multi-select batch (Priority: P2)

Người dùng cần thao tác nhiều tin cùng lúc — vd dọn dẹp DM cũ (xoá-ở-phía-tôi nhiều tin), forward một loạt tin liên quan, copy nguyên đoạn hội thoại.

**Why this priority**: Là phần mở rộng của P1 (delete-for-me) và P2 (forward). Có giá trị nhưng đa số người dùng không dùng thường — đủ để xếp P2.

**Independent Test**: Alice giữ tin → "Chọn nhiều tin nhắn" → tap thêm 4 tin → action bar hiện "Đã chọn 5 tin nhắn" → tap "Xoá ở phía bạn" → cả 5 biến mất. Reload → vẫn ẩn. Lặp với "Chia sẻ" và "Copy".

**Acceptance Scenarios**:

1. **Given** chế độ multi-select đang bật với 5 tin được chọn, **When** Alice tap "Xoá ở phía bạn", **Then** server nhận batch và xác nhận; cả 5 tin biến khỏi UI; thoát chế độ select.
2. **Given** chế độ multi-select với 3 tin được chọn, **When** Alice tap "Chia sẻ" và chọn Carol, **Then** Carol nhận 3 tin riêng đúng thứ tự gốc; batch idempotent với retry.
3. **Given** chế độ multi-select với tin của Bob, **When** Alice không thể recall tin của Bob, **Then** action "Thu hồi" không xuất hiện trong action bar batch.

---

### User Story 7 — Submenu "Tuỳ chọn khác" (Priority: P3)

Người dùng tap mục "Tuỳ chọn khác" → submenu thứ cấp hiện ra với các action ít dùng nhưng vẫn cần ngõ vào ổn định (sao chép link tin, báo cáo tin).

**Why this priority**: Chỉ là khung mở rộng — không có giá trị độc lập trong scope này; mục đích là tránh menu chính dài quá 8 mục.

**Independent Test**: Mở menu chính trên một tin → tap "Tuỳ chọn khác" → submenu hiện 2 stub item theo Zalo ("Lưu cloud của tôi", "Đọc thành tiếng"); tap mỗi item → hiển thị thông báo "đang phát triển" thay vì hành động thực.

**Acceptance Scenarios**:

1. **Given** menu chính mở trên tin của Bob, **When** Alice tap "Tuỳ chọn khác", **Then** submenu xuất hiện chứa "Lưu cloud của tôi" và "Đọc thành tiếng" (theo Zalo).
2. **Given** submenu đang mở, **When** Alice tap mục bất kỳ, **Then** UI feedback rõ là "đang phát triển" (không silent fail, không crash).

---

### Edge Cases

- **Reply tới tin đã bị recall**: Quote trong tin mới hiển thị placeholder "Tin nhắn đã thu hồi" (cả ngay khi compose nếu tin gốc recall trước khi gửi).
- **Reply tới tin đã bị delete-for-me ở phía mình**: Vẫn cho phép quote (vì server còn tin), nhưng UI người gửi sẽ thấy quote "Tin nhắn đã bị ẩn ở phía bạn" (không lộ text gốc); người nhận thấy quote bình thường.
- **Recall tin đã được forward**: Recall chỉ ảnh hưởng bản gốc; các bản copy ở DM khác giữ nguyên (forward tạo tin mới độc lập). Tài liệu rõ trong placeholder của tin gốc.
- **Recall tin đã có reactions**: Reactions bị **xoá cascade** (cả hai phía không còn thấy emoji nào) — theo Zalo (Round 2 Q2).
- **Recall tin đang được ghim**: Pin **tự bỏ** khỏi banner ghim của hội thoại — theo Zalo. Pin event log "unpin-by-recall" được phát realtime cho cả hai phía.
- **Recall tin đã được Alice bookmark**: Bookmark giữ pointer; UI bookmark hiển thị placeholder "Tin nhắn đã thu hồi".
- **Reply tới tin đã thu hồi**: Action "Trả lời" **không xuất hiện** trong context menu của tin có `isRecalled=true` (Round 2 Q5). Nếu user đang soạn reply và tin gốc bị recall mid-flight, composer tự huỷ reply ref và thông báo "Tin nhắn gốc đã thu hồi — đã huỷ trích dẫn".
- **Recall idempotent**: Sender bấm recall 2 lần → lần 2 trả về thành công với cùng `recalledAt`, không phát thêm event.
- **Forward một tin đã bị recall**: Server từ chối với 409 "MESSAGE_RECALLED" (không thể chuyển tiếp tin đã thu hồi).
- **Forward tới chính mình (peerId == myId)**: Server từ chối với 400 "SELF_FORWARD_NOT_ALLOWED".
- **Forward batch quá lớn**: Giới hạn 20 tin/lần; vượt → 400 "BATCH_TOO_LARGE".
- **Delete-for-me tin đang được reply** (replyToId = X, sau đó user xoá X ở phía mình): tin reply vẫn hiển thị nhưng quote hiển thị "Tin nhắn đã bị ẩn ở phía bạn"; ngược lại, delete-for-me tin chứa quote (Y reply X) không ảnh hưởng X.
- **Bookmark tin của chính mình**: Cho phép — bookmark độc lập với sender.
- **Hai user cùng recall trong race condition**: Chỉ sender mới recall được; nếu Bob (không phải sender) gọi API recall → 403 "RECALL_FORBIDDEN".
- **Multi-select khi đang reply**: Bật multi-select → tự huỷ reply pending (composer không thể vừa reply vừa chọn).
- **Mất kết nối khi thao tác batch**: Optimistic UI áp dụng, nếu server fail → rollback toàn bộ batch (không một phần).

## Requirements *(mandatory)*

### Functional Requirements

**Reply / Quote (US1):**

- **FR-001**: Hệ thống MUST cho phép người dùng tạo một tin nhắn mới có gắn tham chiếu tới một tin nhắn tồn tại trong cùng DM.
- **FR-002**: Tin nhắn reply MUST lưu các trường tối thiểu của tin gốc tại thời điểm gửi: id tin gốc, snippet text (cắt ≤ 80 ký tự), tên hiển thị người gửi gốc, dấu hiệu loại nội dung (text/đã thu hồi).
- **FR-003**: Tin nhắn reply MUST chỉ chấp nhận tin gốc thuộc cùng cuộc DM với caller; gửi reply tới tin nằm ở DM khác → từ chối.
- **FR-004**: Khi tin gốc bị thu hồi sau khi reply đã gửi, mọi client MUST hiển thị placeholder "Tin nhắn đã thu hồi" trong quote của reply (không lộ text gốc).
- **FR-005**: Trên thiết bị của người đã xoá-ở-phía-tôi tin gốc, quote MUST hiển thị placeholder "Tin nhắn đã bị ẩn ở phía bạn"; phía peer khác KHÔNG bị ảnh hưởng.
- **FR-006**: Người dùng MUST có khả năng cancel quote trước khi gửi (tin gửi đi không có reply ref).
- **FR-007**: Tap vào quote trong một tin MUST cuộn cuộc trò chuyện về tin gốc (nếu tin gốc còn tồn tại trong scope render).

**Recall (US2) — Zalo-aligned:**

- **FR-008**: Hệ thống MUST cho phép sender thu hồi tin nhắn của chính mình **không giới hạn thời gian** (theo Zalo Round 2 Q1). Không có chốt `now - createdAt` ở server.
- **FR-009**: Chỉ sender mới được thu hồi tin của chính mình; mọi user khác MUST nhận lỗi 403 RECALL_FORBIDDEN khi gọi API recall.
- **FR-010**: Sau khi thu hồi: tin gốc MUST không lộ text/clientMessageId/metadata nội dung qua bất kỳ endpoint nào; chỉ trả `recalledAt` + flag `isRecalled=true`.
- **FR-011**: Hệ thống MUST publish event realtime `message.recalled` tới mọi thành viên hội thoại ngay khi recall thành công, để client thay placeholder mà không cần reload. Kênh phát là `chat:dm:<dmKey>` với DM và `chat:room:<roomId>` với nhóm.
- **FR-012**: Recall MUST idempotent: gọi nhiều lần liên tiếp trên cùng tin → cùng kết quả `recalledAt` ban đầu, KHÔNG tạo event lặp.
- **FR-013**: Recall MUST **cascade xoá toàn bộ reactions** gắn với tin (theo Zalo Round 2 Q2). Sau recall, không endpoint nào trả reactions cho tin đó.
- **FR-013a**: Recall MUST **tự bỏ pin** nếu tin đang được ghim trong hội thoại. Hệ thống ghi log một event pin "auto-unpin-by-recall" vào `message_pin_events` để audit, và publish event pin `unpinned` trên kênh DM song song với event `message.recalled`.
- **FR-013b**: Bookmark cá nhân gắn với tin bị recall MUST được giữ (không xoá cascade) — UI bên bookmark sẽ hiển thị placeholder "Tin nhắn đã thu hồi" nhưng entry vẫn cho phép tap để mở DM gốc. Client MUST làm mới danh sách bookmark khi nhận `message.recalled` để placeholder xuất hiện ngay, không đợi mở lại màn.
- **FR-013c**: Dòng preview của hội thoại MUST đổi thành "Tin nhắn đã được thu hồi" ngay khi tin cuối bị thu hồi — cả ở response danh sách (cờ `lastMessage.recalled`) lẫn khi nhận event realtime. Không được dựng nhãn theo `contentType` cho tin đã thu hồi.
- **FR-013d**: Thông báo cục bộ đang hiển thị nội dung của tin vừa bị thu hồi MUST được gỡ khi ứng dụng còn nhận được realtime. Thông báo đẩy đã gửi tới thiết bị đang tắt ứng dụng nằm ngoài phạm vi (cần silent push riêng).
- **FR-014**: (Removed — replaced by FR-013) Theo Zalo, reactions bị cascade xoá toàn bộ, không có khái niệm "giữ count nhưng ẩn user list".
- **FR-015**: Action "Thu hồi" MUST không hiển thị trong UI khi: tin không phải của caller, hoặc tin đã bị recall trước đó. (Bỏ điều kiện thời gian theo FR-008.)
- **FR-015a**: Thu hồi áp dụng cho cả DM và nhóm. Trong nhóm, caller MUST vẫn là thành viên của nhóm chưa giải tán (ngược lại: 403 NOT_A_MEMBER / 404). Quyền không mở rộng cho quản trị viên — chỉ người gửi thu hồi tin của chính mình.
- **FR-015b**: Các loại tin sau MUST không thu hồi được (409 RECALL_NOT_ALLOWED), và UI cũng MUST ẩn action: `system`, `call` (server tự sinh, `sender_id` chỉ là người gây ra biến cố) và `poll`, `appointment` (còn dữ liệu con của người khác — phiếu bầu, lời nhắc — mà recall không dọn được).

**Delete-for-me (US3):**

- **FR-016**: Hệ thống MUST cho phép user ẩn một tin (của chính mình hoặc của peer) khỏi view cá nhân, persist xuyên session/thiết bị.
- **FR-017**: Tin bị delete-for-me MUST vẫn tồn tại ở phía peer và mọi tham chiếu khác (reply, pin, bookmark).
- **FR-018**: Endpoint history MUST filter ra tin user đã ẩn (không trả về tin đã ẩn cho chính user đó).
- **FR-019**: Delete-for-me KHÔNG được publish event realtime lên kênh hội thoại (peer không biết gì). Hệ thống MUST publish `message.hidden` / `message.unhidden` lên kênh cá nhân `system:<userId>` để các thiết bị khác của **chính user đó** ẩn/hiện theo mà không phải tải lại.
- **FR-019a**: Client MUST gỡ tin đã ẩn khỏi cache offline của hội thoại; giữ lại sẽ khiến tin hiện lại ở lần mở màn chat kế tiếp.
- **FR-020**: Hệ thống MUST hỗ trợ batch delete-for-me cho ≤ 50 tin/lần (giới hạn vừa phải tránh nghẽn).
- **FR-021**: Delete-for-me MUST hoàn tác được ngay sau thao tác (nút "Hoàn tác" trên toast) qua endpoint bỏ ẩn; hoàn tác trả tin về lịch sử và trả lại dấu đánh dấu cũ. Ngoài cửa sổ đó không có thùng rác — tin đã ẩn không hiện lại trong UI cho tới khi user chủ động bỏ ẩn.
- **FR-021a**: Tin đã ẩn MUST không được tính vào số tin chưa đọc của user đó (badge phải khớp với những gì thực sự mở ra đọc được). Tin đã thu hồi cũng vậy.

**Forward (US4) — Zalo-aligned:**

- **FR-022**: Hệ thống MUST cho phép forward một hoặc nhiều tin nhắn sang **một hoặc nhiều người nhận** cùng lúc (multi-recipient, theo Zalo Round 2 Q4). Một forward request gồm: `messageIds[] × recipientUserIds[]`.
- **FR-023**: Forward MUST tạo các tin mới ở từng DM đích có cùng text với tin gốc; tin mới KHÔNG có quote reply (không nhúng reference tin gốc vào UI dưới dạng quote).
- **FR-024**: Hệ thống MUST lưu `forwardedFromMessageId` ở metadata mỗi tin mới và MUST trả flag `isForwarded=true` qua tất cả endpoints history/send (Zalo Round 2 Q3); client luôn render nhãn nhỏ **"Đã chuyển tiếp"** phía trên text bubble khi flag bật. KHÔNG hiển thị tên người gửi gốc trong nhãn (vì có thể nằm ngoài DM hiện tại).
- **FR-025**: Forward MUST từ chối khi recipient đích trùng caller (self-forward không cho phép): trả 400 SELF_FORWARD_NOT_ALLOWED.
- **FR-026**: Forward MUST từ chối nếu **bất kỳ** tin gốc trong batch đã bị recall (không thể chuyển tiếp nội dung đã thu hồi): trả 409 MESSAGE_RECALLED kèm `messageId` vi phạm.
- **FR-027**: Hệ thống MUST hỗ trợ batch forward với giới hạn **≤ 20 tin × ≤ 10 người nhận** mỗi request (tối đa 200 tin mới được tạo trong 1 batch). Idempotent theo `clientBatchId`; gửi lại cùng id → trả kết quả lần đầu (không tạo tin trùng).
- **FR-027a**: Batch forward MUST atomic ở mức **server-side**: nếu một recipient hợp lệ và một recipient vi phạm (vd self, hoặc user không tồn tại), toàn batch fail (không tạo tin nào) và trả lỗi rõ ràng kèm danh sách vi phạm.
- **FR-028**: Khi caller chưa có DM với một recipient nào đó, server MUST tự khởi tạo DM mới khi forward (giống flow gửi tin lần đầu qua user search).

**Bookmark (US5) — Zalo-aligned:**

- **FR-029**: Người dùng MUST có khả năng bookmark/unbookmark một tin nhắn trong bất kỳ DM nào họ là thành viên.
- **FR-030**: Bookmark MUST là dữ liệu cá nhân: peer không thấy chỉ báo bookmark trên tin của mình.
- **FR-031**: Hệ thống MUST cung cấp endpoint list bookmark theo user (màn "Tin nhắn quan trọng"), sort theo `bookmarkedAt` giảm dần, có pagination (limit/cursor); mỗi entry kèm thông tin DM gốc.
- **FR-032**: Hệ thống MUST giới hạn **≤ 1000 bookmark/user** (nâng từ 500 theo Round 2 — gần với Zalo); vượt → trả 409 BOOKMARK_LIMIT_REACHED kèm thông điệp gợi ý dọn bookmark cũ.
- **FR-033**: Bookmark tin đã bị recall MUST giữ entry; client hiển thị placeholder "Tin nhắn đã thu hồi" trong list bookmark (theo Zalo Round 2 Q2).
- **FR-034**: Bookmark của tin mà user đã delete-for-me MUST không hiện trong danh sách và không tính vào hạn mức, nhưng MUST được giữ lại trong dữ liệu — nhờ vậy hoàn tác ẩn (FR-021) trả lại đúng dấu đánh dấu cũ thay vì mất vĩnh viễn vì một lần bấm nhầm.

**Multi-select batch (US6):**

- **FR-035**: Hệ thống MUST hỗ trợ batch endpoint cho hai action: delete-for-me và forward; copy là client-only nên không cần API.
- **FR-036**: Batch action MUST atomic theo nghĩa "all-or-nothing trong scope server" — nếu một item lỗi (vd tin không thuộc DM hợp lệ), toàn batch fail; UI rollback optimistic.
- **FR-037**: Action bar batch MUST hiển thị các action khả dụng dựa trên tập đã chọn (vd ẩn "Thu hồi" nếu có tin của peer).

**Submenu "Tuỳ chọn khác" (US7) — Zalo-aligned:**

- **FR-038**: Menu chính MUST có entry "Tuỳ chọn khác" mở submenu chứa các action mở rộng.
- **FR-039**: Submenu MUST chứa **2 stub action theo Zalo** — "Lưu cloud của tôi" và "Đọc thành tiếng" (Round 2 Q5). Tap mỗi item → hiển thị thông báo "đang phát triển" (UI feedback rõ, không silent fail, không crash). Lõi của 2 mục này nằm ngoài scope feature 003 này.

**Cross-cutting (áp dụng tất cả):**

- **FR-040**: Mọi endpoint mới MUST kế thừa pattern lỗi hiện hành (`ApiError` envelope, mã 4xx phù hợp: 400 validation, 401 thiếu auth, 403 không quyền, 404 không thấy, 409 conflict).
- **FR-041**: Mọi endpoint mutating mới MUST có ít nhất một integration test cho nhánh thành công và một test cho nhánh từ chối/validation/auth.
- **FR-042**: Mọi state đồng bộ realtime mới (recall, reply quote update khi tin gốc recall) MUST sử dụng kênh `chat:dm:<dmKey>` hiện hữu với type events chuẩn hoá: `message.recalled`, `message.forwarded` (peer đích nhận `message.created` như tin mới).
- **FR-043**: Frontend MUST chuyển bookmark/delete-for-me từ state local-only hiện tại sang sync với server với optimistic update + rollback (giống pattern Pin/Reaction đã có).
- **FR-044**: Tài liệu API (`docs-app-chat/api.md`) MUST được cập nhật với mọi endpoint mới (method/path/auth/request/response/error).
- **FR-045**: Roadmap (`docs-app-chat/roadmap.md`) MUST tick xong hạng mục tương ứng khi feature merge.

### Key Entities *(include if feature involves data)*

- **MessageReplyRef**: Tham chiếu tin nhắn được quote khi gửi reply. Gắn vào message khi tạo: `replyToMessageId` (id tin gốc), `replyToSnippet` (text cắt ≤ 80 ký tự), `replyToSenderDisplayName`, `replyToIsRecalled` (snapshot tại thời điểm tạo — re-evaluate khi render bằng cách join với trạng thái thực tế của tin gốc).
- **MessageRecall**: Metadata khi một message bị thu hồi: `recalledAt` (timestamp), `recalledBy` (= sender, để audit; phải khớp với original sender). Tin bị recall vẫn giữ row trong bảng messages với `deletedAt = recalledAt` và `text` được clear/null. **Cascade khi recall (Zalo-aligned)**: xoá toàn bộ rows trong `message_reactions`; xoá row trong `message_pins` (nếu có) + ghi event "auto-unpin-by-recall" vào `message_pin_events`. **KHÔNG cascade**: bookmark cá nhân (`message_bookmarks` giữ entry, UI hiển thị placeholder).
- **MessageForward**: Metadata khi một message được tạo qua forward: `forwardedFromMessageId` (id tin gốc), `forwardedAt`, `forwardBatchId` (cùng nhóm trong 1 batch — để group log). Tin có `forwardedFromMessageId != null` MUST được trả về client với flag `isForwarded=true` qua mọi endpoint; client luôn render nhãn nhỏ "Đã chuyển tiếp" phía trên text.
- **MessageBookmark**: Quan hệ N-N cá nhân giữa user và message — `userId`, `messageId`, `bookmarkedAt`. Unique theo (userId, messageId). Không hiển thị cho peer. Cascade khi user delete-for-me cùng tin.
- **UserMessageState** (hoặc tương đương `MessageHiddenForUser`): Bảng theo dõi tin nào user nào đã "xoá-ở-phía-tôi": `userId`, `messageId`, `hiddenAt`. Endpoint history dùng anti-join với bảng này để filter ra.
- **ForwardBatch**: Bảng nhẹ (`message_forward_batches`) lưu `clientBatchId` (idempotency key), `callerUserId`, `createdAt`, `messageIdsCount`, `recipientsCount`. Mỗi batch sinh `forwardBatchId` (server-side UUID) gắn vào mọi tin con để truy ngược nhóm. Retry với cùng `clientBatchId` → trả về kết quả cũ.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Người dùng có thể trả lời có ngữ cảnh (reply) một tin trong **dưới 5 giây** thao tác (mở menu → chọn Reply → soạn → gửi), và quote luôn render đúng tại cả hai phía sau reload (100% trong test E2E).
- **SC-002**: Trong điều kiện mạng bình thường, mọi recall MUST đồng bộ realtime tới peer **dưới 1 giây** sau khi sender xác nhận, ở 95% lần đo.
- **SC-003**: Sau khi user xoá-ở-phía-tôi N tin và reload (kể cả trên thiết bị khác), **100%** số tin đó không xuất hiện trở lại trong UI của user đó.
- **SC-004**: Forward một tin sang DM mới MUST hoàn thành (Carol nhận tin) trong **dưới 2 giây** kể từ khi Alice xác nhận đích, ở 95% lần đo điều kiện dev/test.
- **SC-005**: **0** trường hợp lộ nội dung tin đã recall qua bất kỳ endpoint nào (verify bằng test: gọi history/bookmark/pin sau recall không trả `text`); reactions trên tin recall **luôn bằng 0** ở mọi endpoint.
- **SC-006**: **0** trường hợp tin nhân đôi khi client retry forward/delete-for-me batch với cùng `clientBatchId`, kể cả với multi-recipient forward (N tin × M người nhận).
- **SC-007**: **100%** endpoint mới (reply support trong send, recall, delete-for-me single + batch, forward single + batch, bookmark set/unset/list) có integration test xanh, bao phủ ít nhất 1 happy path + 1 nhánh lỗi (401/403/404/409 phù hợp).
- **SC-008**: Bookmark giữ chính xác sau ít nhất 1 chu trình login-logout-login mới (verify bằng test E2E ngắn).
- **SC-009**: Trong phiên thử nghiệm có chủ đích với người không quen sản phẩm, **≥ 80%** người tham gia hoàn thành "thu hồi một tin vừa gửi" mà không cần hướng dẫn ngoài UI.
- **SC-010**: Tài liệu API và roadmap được cập nhật trước khi feature merge — verify bằng diff trong PR.

## Assumptions

- **Recall không giới hạn thời gian** (theo Zalo Round 2): sender có thể thu hồi tin của mình bất kỳ lúc nào. Không có config thời gian.
- **Recall cascade reactions + auto-unpin** (theo Zalo Round 2): tin bị thu hồi không còn reactions / không còn ở banner ghim; bookmark cá nhân giữ entry với placeholder.
- **Forward hiển thị nhãn "Đã chuyển tiếp"** (theo Zalo Round 2): client luôn render nhãn khi `isForwarded=true`. Không hiển thị tên người gửi gốc trong nhãn.
- **Forward multi-recipient** (theo Zalo Round 2): batch ≤ 20 tin × ≤ 10 người nhận = tối đa 200 tin/batch. Atomic theo recipient.
- **Reply tin đã recall bị cấm** (theo Zalo Round 2): action ẩn khỏi menu; composer tự cancel reply ref nếu tin gốc bị recall mid-flight.
- **Bookmark limit 1000/user** (Round 2): đủ rộng và gần Zalo; vượt → 409 BOOKMARK_LIMIT_REACHED.
- **Delete-for-me không reversible** trong scope này; tạm chấp nhận trade-off để giảm UI phức tạp (thùng rác, undo).
- **Multi-select không hỗ trợ pin batch / bookmark batch** trong scope này — chỉ delete-for-me và forward. Pin/bookmark vẫn từng tin một.
- **Submenu "Tuỳ chọn khác"** scaffold 2 stub item theo Zalo ("Lưu cloud của tôi", "Đọc thành tiếng") — không có giá trị nghiệp vụ độc lập trong feature này; lõi nằm ngoài scope.
- **Realtime event đặt dưới kênh hiện hữu** `chat:dm:<dmKey>`; không tạo namespace mới. Event types mới: `message.recalled`, `message.forwarded` (đối với recipient — peer đích nhận `message.created` như tin mới với flag `isForwarded`), `pin.auto-unpin-by-recall` (đi kèm với `message.recalled` khi tin đang được ghim).
- **Mọi entity mới** (replyRef columns trong messages, bảng message_bookmarks, message_user_state, message_forward_batches, columns recall + forward) đi qua Flyway migration — không sửa schema thủ công.
- **Test backend** kế thừa pattern Testcontainers Postgres + `@MockBean CentrifugoClient` hiện có (xem `PinControllerIT`, `ReactionControllerIT`).
- **Frontend** kế thừa pattern optimistic + rollback trong `ChatInteractionsNotifier` (đã áp dụng cho Pin/Reaction); reply quote nhúng vào model `ChatMessage` (extend field, không tạo collection riêng); flag `isForwarded` cũng nhúng vào model.

## Dependencies

- Phụ thuộc feature 001-user-auth (auth filter, JWT) — đã có.
- Phụ thuộc feature 002-dm-conversations-ux (history endpoint, list conversations, user search) — đã có; sẽ dùng user search cho "chọn người nhận khi forward".
- Phụ thuộc hạ tầng Centrifugo + bảng `messages`/`message_pin_events` hiện hữu — không cần thay đổi schema lõi, chỉ thêm cột/bảng phụ.

## Out of Scope

- Tin có file/ảnh đính kèm (giai đoạn 2+, feature riêng).
- Reply trong nhóm (group chat) — chưa có nhóm.
- Search trong cuộc trò chuyện (tìm chuỗi text trong history).
- Dịch tin nhắn ("Tuỳ chọn khác" chỉ scaffold).
- Báo cáo tin nhắn (cùng lý do trên).
- Encryption end-to-end.
- Reaction (đã có ở 002).
- Undo cho delete-for-me / bookmark / recall.
- Pin batch / Bookmark batch.
- Notification push cho recall/forward (giai đoạn notification riêng).
