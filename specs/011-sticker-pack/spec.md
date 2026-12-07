# Feature Specification: Sticker Pack

**Feature Branch**: `011-sticker-pack`

**Created**: 2026-05-18

**Status**: Draft

**Input**: User description: "011-sticker-pack — Sticker preset gửi qua DM, content-type \"sticker\", bottom-sheet picker theo pack, bubble 120×120 không khung. Seed 1-2 pack mặc định (CC0/tự vẽ). Backend: migration sticker_packs + stickers + cột messages.sticker_id; endpoint GET /api/stickers/packs + /packs/{id}; refactor DmService tách endpoint theo content-type (text/image/sticker/contact — chuẩn bị cho 012). MessageContentType.STICKER. Frontend: sticker_repository + sticker_picker_sheet + message_bubble_sticker + wire nút sticker trong composer. Out: user upload pack riêng, sticker store, Lottie animation. Reuse pipeline 008 (admin seed qua SQL + scripts)."

## Clarifications

### Session 2026-05-18

- Q: Shape endpoint gửi tin sticker — 1 endpoint với content-type field hay tách per content-type? → A: Option A — Giữ 1 endpoint `POST .../messages`, request thêm field optional `stickerId` (mutually exclusive với `text` rỗng + `attachment` null); content-type derive ở service tương tự pattern 008/009.
- Q: Sticker không vuông — bubble 120×120 render thế nào? → A: Option C — Giữ aspect ratio gốc, cap cạnh dài = 120 logical pixels (BoxFit.contain trong 120×120 box). Vd 200×100 → 120×60; 256×320 → 96×120. Lý do: trung thực với asset, không méo, không crop.
- Q: Admin disable pack/sticker — picker và tin cũ behavior? → A: Option A — Soft disable (active=false) ẩn pack/sticker khỏi picker mới, nhưng tin cũ vẫn render bình thường (URL còn sống). Hard delete (xoá row khỏi DB) mới trigger fallback placeholder ở tin cũ (FR-015).

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Gửi sticker từ pack mặc định (Priority: P1)

Trong khung chat 1-1, user mở picker sticker từ composer, chọn 1 sticker trong pack mặc định, và tin nhắn sticker được gửi tức thì sang người nhận. Người nhận thấy sticker xuất hiện ngay trong cuộc trò chuyện ở dạng hình lớn, không có nền bubble bao quanh.

**Why this priority**: Đây là toàn bộ giá trị cốt lõi của feature — nếu chỉ làm bước này, user đã có một cách diễn đạt mới (cảm xúc bằng sticker) ngoài text/emoji/ảnh. Bao phủ end-to-end: UI composer → backend persist → realtime → render ở 2 phía.

**Independent Test**: A đăng nhập trên trình duyệt 1, B trên trình duyệt 2, đang cùng trong DM. A bấm nút sticker → bottom sheet mở với pack mặc định → A chọn sticker thứ 3 → sticker xuất hiện ngay trong cửa sổ chat của A; trong vòng 1.5s sticker cũng xuất hiện ở cửa sổ B. Reload cả 2 trang vẫn thấy sticker trong lịch sử.

**Acceptance Scenarios**:

1. **Given** composer rỗng và DM đang mở, **When** user tap icon sticker trong hàng action, **Then** bottom sheet sticker mở với pack mặc định active, hiển thị grid sticker.
2. **Given** bottom sheet sticker đang mở, **When** user tap 1 sticker, **Then** tin nhắn được gửi ngay (không qua ô preview/confirm), bottom sheet đóng, bubble sticker xuất hiện ở phía user.
3. **Given** A vừa gửi sticker, **When** trang chat của B đang mở DM với A, **Then** sticker xuất hiện ở phía B trong vòng 1.5s, render đúng kích thước 120×120, không có khung bubble bao quanh.
4. **Given** A đã gửi nhiều sticker trước đó, **When** A reload trang và mở lại DM, **Then** lịch sử tin nhắn hiển thị các sticker đúng vị trí + thứ tự thời gian như trước.

---

### User Story 2 — Duyệt nhiều pack trong picker (Priority: P2)

Picker sticker hiển thị thanh tab các pack có sẵn (mặc định 1–2 pack hệ thống seed), user chuyển qua lại giữa các pack để tìm sticker phù hợp ngữ cảnh.

**Why this priority**: Tăng giá trị biểu cảm của feature — 1 pack thì cảm giác đơn điệu. Nhưng chưa cần nếu MVP chỉ có 1 pack ban đầu; ưu tiên P2 vì có thể giải quyết sau nếu thời gian gấp.

**Independent Test**: Picker mở ra với 2 pack ("Cuteness" và "Mood"); A tap tab "Mood" → grid sticker đổi sang đúng nội dung pack đó; A chọn sticker → gửi đúng sticker thuộc pack "Mood".

**Acceptance Scenarios**:

1. **Given** hệ thống có ≥2 pack seed sẵn, **When** picker mở, **Then** thanh tab hiển thị tên/cover của tất cả pack, pack đầu được active mặc định.
2. **Given** picker đang mở pack A, **When** user tap tab pack B, **Then** grid sticker render đầy đủ sticker thuộc pack B trong dưới 300ms (vì pack đã được preload qua API).
3. **Given** user gửi sticker từ pack B, **When** picker mở lại lần sau, **Then** pack được nhớ là pack B (active gần nhất) hoặc giữ mặc định — quyết định tuỳ design (xem Assumptions).

---

### User Story 3 — Sticker dùng gần đây hiển thị nhanh (Priority: P3)

Khi user mở picker, có tab "Gần đây" (đầu thanh tab) hiển thị các sticker đã gửi gần đây nhất (≤20), giúp gửi lại nhanh sticker dùng nhiều mà không cần đào lại pack.

**Why this priority**: UX bonus, không phải core. Có thể bỏ nếu thời gian gấp; vẫn còn cách dùng được feature qua P1+P2.

**Independent Test**: A gửi sticker X từ pack "Cuteness". Đóng picker, mở lại — tab "Gần đây" hiển thị sticker X ở vị trí đầu tiên. Tap sticker X → gửi lại.

**Acceptance Scenarios**:

1. **Given** user chưa từng gửi sticker nào, **When** picker mở, **Then** tab "Gần đây" rỗng hoặc ẩn hoàn toàn (không hiển thị placeholder rườm rà).
2. **Given** user vừa gửi sticker X, **When** user mở picker lần sau, **Then** sticker X xuất hiện ở đầu tab "Gần đây".
3. **Given** user đã có ≥20 sticker trong tab "Gần đây", **When** gửi thêm 1 sticker mới, **Then** sticker mới được prepend, sticker cũ nhất bị đẩy ra (FIFO).

---

### Edge Cases

- **Pack rỗng** (admin seed sai sót): picker hiển thị state rỗng "Chưa có sticker trong pack này" thay vì grid trống, không crash.
- **Network lỗi khi load packs**: picker hiển thị thông báo lỗi + nút "Thử lại"; user vẫn có thể đóng picker và tiếp tục dùng các tính năng khác của composer.
- **Sticker đã bị admin xoá** (sticker_id còn trong message cũ nhưng asset bị remove): bubble hiển thị placeholder "Sticker không khả dụng" (icon mờ + caption), không crash; tin vẫn lưu trong DB.
- **Sticker bị recall** (sau khi gửi user thu hồi): bubble đổi thành "Tin nhắn đã thu hồi" như mọi loại tin khác.
- **Gửi sticker khi đang ở chế độ chọn nhiều tin** (multi-select): không thao tác — nút sticker trong composer disable cùng với cả composer.
- **Spam tap nhiều sticker liên tiếp** (vd tap 5 lần trong 1 giây): mỗi tap là 1 message riêng (giống tin text), không throttle ở client; phía server idempotency vẫn áp dụng qua `clientMessageId` để tránh duplicate khi mạng retry.
- **Sticker là animated GIF** (frame thay đổi): bubble hiển thị animation chạy bình thường (không pause/loop chỉ định); fullscreen viewer không cần (chỉ ảnh đầy đủ chứ không phải preview thu nhỏ).
- **Recent sticker chứa sticker đã bị admin xoá**: ẩn sticker đó khỏi "Gần đây" lần load tiếp theo (đối chiếu với danh sách hiện tại trả từ API).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Composer DM MUST có 1 icon "sticker" trong hàng action rail; tap mở bottom sheet picker.
- **FR-002**: Bottom sheet picker MUST hiển thị thanh tab các pack có sẵn (tên/icon) + grid sticker của pack active.
- **FR-003**: Picker MUST tải danh sách pack (metadata) qua API khi mở lần đầu trong session; cache trong bộ nhớ ứng dụng cho các lần mở tiếp theo trong cùng session.
- **FR-004**: Picker MUST tải sticker trong pack khi user chuyển sang tab pack đó (lazy nếu chưa load); cache trong session.
- **FR-005**: Tap 1 sticker trong picker MUST gửi tin nhắn ngay (không có ô confirm), đóng picker, và bubble sticker xuất hiện ở phía sender (optimistic UI giống tin text).
- **FR-006**: Tin nhắn sticker MUST có content type "sticker" và lưu reference đến sticker (id) chứ KHÔNG copy URL — khi sticker được admin update URL, mọi tin cũ vẫn render asset mới (acceptable cho v1).
- **FR-007**: Bubble sticker MUST render trong khung tối đa 120×120 logical pixels, giữ aspect ratio gốc theo metadata width/height (cap cạnh dài tại 120 — vd 200×100 → 120×60, 256×320 → 96×120, 240×240 → 120×120). Không có nền bubble (transparent), không padding inner, không shadow — giống ảnh inline 008.
- **FR-008**: Bubble sticker khi recalled MUST hiển thị placeholder "Tin nhắn đã thu hồi" giống mọi loại tin khác; reactions của sticker đã recall không lộ.
- **FR-009**: Hệ thống MUST seed sẵn 1–2 sticker pack mặc định khi cài đặt (qua migration + script seed asset); mỗi pack có 8–16 sticker.
- **FR-010**: API MUST cung cấp endpoint trả danh sách pack hiện hành (id, name, slug, cover URL, sticker count, version, sort order).
- **FR-011**: API MUST cung cấp endpoint trả danh sách sticker thuộc 1 pack (id, sort, url, mime, width, height).
- **FR-012**: Tab "Gần đây" trong picker MUST hiển thị ≤20 sticker đã gửi mới nhất của user hiện tại, lưu local trên thiết bị (không sync giữa các thiết bị trong v1).
- **FR-013**: Khi user gửi sticker, sticker_id MUST được prepend vào danh sách "Gần đây" local; đẩy bớt sticker cũ nhất nếu vượt 20.
- **FR-014**: Lịch sử DM MUST trả về tin nhắn sticker với đầy đủ metadata để client render mà không cần round trip thêm — bao gồm url + width/height của sticker.
- **FR-015**: Khi sticker trong message bị thiếu HARD (sticker_id còn nhưng row đã bị xoá khỏi DB hoặc asset 404), bubble MUST hiển thị placeholder fallback (icon + caption tiếng Việt "Sticker không khả dụng") thay vì crash. Trường hợp admin disable mềm (active=false) KHÔNG trigger fallback — tin cũ vẫn render asset bình thường vì URL còn sống.
- **FR-016**: Sticker MUST hỗ trợ định dạng raster phổ biến cho web (PNG, WebP, GIF); animated GIF chạy auto-play khi render trong bubble.
- **FR-017**: Backend MUST mở rộng endpoint hiện tại `POST /api/chat/dm/{peerId}/messages` để chấp nhận thêm field optional `stickerId` (mutually exclusive với `text` không rỗng và `attachment` không null). Content-type derive ở service từ field non-null (text → "text", attachment image/video/file → tương ứng, stickerId → "sticker"). KHÔNG tách endpoint mới. Cơ chế idempotency `clientMessageId` reuse y nguyên như tin text/ảnh.
- **FR-018**: Khi 1 user gửi sticker, peer trong DM MUST nhận realtime trong thời gian tương đương tin text (dùng cùng kênh `chat:dm:*`).
- **FR-019**: Sticker MUST có thể được reply, forward, react, bookmark, recall, hide-for-me — y hệt mọi loại tin khác (FR cross-cutting từ feature 003).
- **FR-020**: Nếu pack rỗng hoặc lỗi tải, picker MUST hiển thị state rỗng/lỗi rõ ràng + nút thử lại; không impose lỗi vào composer.
- **FR-021**: API `GET /api/stickers/packs` MUST chỉ trả pack có `active = true`; tương tự endpoint chi tiết MUST chỉ trả sticker thuộc pack active. Tin nhắn cũ đã tham chiếu sticker thuộc pack disable MUST vẫn render được (qua URL trực tiếp), không bị impacted bởi catalog filter.

### Key Entities *(include if feature involves data)*

- **StickerPack**: Một bộ sticker do admin định nghĩa. Thuộc tính chính: id, slug (định danh ngắn, vd "cuteness"), name (hiển thị), cover image URL (icon hiện trên tab), sort order, active flag (để ẩn pack mà không xoá), created timestamp.
- **Sticker**: Một mục trong pack. Thuộc tính chính: id, pack reference, sort order trong pack, image URL, mime type, width, height. Là asset bitmap, không phải vector. Quan hệ: nhiều sticker thuộc 1 pack; 1 sticker được nhiều message tham chiếu.
- **Message (mở rộng)**: Trường mới `stickerId` (nullable). Khi tin có sticker → contentType = "sticker", stickerId không rỗng, các trường attachment_* null. Mutually exclusive với attachment.
- **Recent Stickers (local)**: Danh sách id sticker đã dùng gần nhất, lưu trên thiết bị, ≤20 entries, ordered theo thời gian giảm dần. Không sync server.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 95% lượt gửi sticker hiển thị ở phía peer trong dưới 1.5 giây kể từ lúc sender tap chọn (đo p95 trên môi trường local lab cùng máy).
- **SC-002**: Picker sticker mở (từ lúc tap → grid đầu tiên hiển thị) trong dưới 300ms ở lần thứ 2 trở đi (nhờ cache); dưới 800ms ở lần đầu trong session.
- **SC-003**: Mỗi pack default có ≥8 sticker khả dụng, đảm bảo user có đủ lựa chọn cảm xúc thông dụng.
- **SC-004**: 100% sticker render với tỷ lệ khung hình đúng theo metadata width/height (cap cạnh dài = 120 logical pixels), không méo, không cắt.
- **SC-005**: 0 crash khi sticker bị admin xoá hậu kỳ hoặc khi pack rỗng (fallback graceful).
- **SC-006**: Sau khi gửi sticker, sticker đó có mặt ở vị trí đầu tiên của tab "Gần đây" 100% lần mở picker tiếp theo (trong cùng thiết bị, cùng user).
- **SC-007**: Toàn bộ thao tác cross-cutting (reply / forward / react / bookmark / recall / hide-for-me) chạy đúng trên tin sticker, bằng kết quả với tin ảnh hiện có (không có regression).

## Assumptions

- **License sticker**: Asset sticker được seed dùng giấy phép CC0 (Creative Commons Zero — public domain) hoặc tự vẽ; KHÔNG copy từ Zalo / Telegram / Line để tránh rủi ro pháp lý. Việc tìm/tạo asset là task riêng của người chuẩn bị seed, không trong scope code.
- **Admin tooling**: KHÔNG có UI quản lý sticker/pack trong v1. Admin seed qua SQL script + copy file asset thủ công lên storage (reuse bucket của feature 008, prefix `sticker/`). Endpoint upload sticker (admin-only) là feature riêng nếu cần.
- **Recent stickers (per device, per user)**: Lưu local qua cơ chế persistence của client; KHÔNG sync giữa các thiết bị. User chấp nhận "Gần đây" reset khi đổi máy / xoá cache. (Sync sang cloud là feature tách sau.)
- **Pack active gần nhất**: Picker mở lại không nhớ pack active của lần trước — luôn mở pack đầu (theo sort order) hoặc tab "Gần đây" nếu có dữ liệu. Đơn giản hoá UX.
- **Animated GIF**: Hỗ trợ trong v1 nhưng KHÔNG hỗ trợ Lottie/JSON animation (giảm phụ thuộc).
- **Reuse pipeline upload 008**: Sticker file dùng cùng infrastructure storage của 008 (bucket attachments, prefix `sticker/`). Public URL pattern giống ảnh.
- **Endpoint shape — single, không tách**: Đã chốt giữ 1 endpoint `POST /api/chat/dm/{peerId}/messages` cho mọi content-type (text/image/video/file/sticker; và sau này 012 thêm contact). Service derive content-type từ field non-null trong request body. Lý do: pattern hiện tại của 008/009 đã đi hướng này; tách endpoint không thêm benefit thực sự, tăng surface area + boilerplate.
- **Reaction / Reply / Forward / Bookmark / Recall / Hide trên sticker**: Đã được hỗ trợ kiến trúc từ feature 003 ở mức message-id; không cần thay đổi business logic riêng cho sticker.
- **Cross-platform**: Web là target chính trong dev (Flutter Web Chrome). Mobile Flutter (iOS/Android) hoạt động nhưng không cần tối ưu animation hiệu năng riêng trong v1.

## Out of Scope

- Cho phép user upload pack sticker riêng (custom pack per user).
- Marketplace / sticker store (browse + download pack từ catalog cộng đồng).
- Lottie / JSON animation sticker (vector animation).
- Admin web UI để CRUD pack/sticker (thay vì SQL + script seed).
- Sticker premium / paid pack.
- Sticker phản ứng cảm xúc (sticker chỉ dùng để react vào tin khác — hiện sticker là 1 dạng message độc lập).
- Suggest sticker theo nội dung (auto-suggest sticker dựa AI hoặc keyword).
- Sticker với metadata cảm xúc (tag theo emotion để search).
