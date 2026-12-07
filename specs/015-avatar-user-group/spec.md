# Feature Specification: Avatar cho User & Group

**Feature Branch**: `015-avatar-user-group`

**Created**: 2026-05-22

**Status**: Draft

**Input**: User description: "Tính năng avatar cho user và group (room chat) — cho phép upload + hiển thị ảnh đại diện thực sự (thay cho chữ cái đầu hiện tại) ở user profile và group, đồng bộ realtime."

## Clarifications

### Session 2026-05-22

Các điểm sau được áp dụng làm reasonable defaults (theo yêu cầu "không pause hỏi"). User có thể override ở bất kỳ điểm nào nếu chưa phù hợp.

- Q: Quyền truy cập URL avatar — public hay cần xác thực mỗi request? → A: **Public-read với path được sinh ngẫu nhiên (UUID/hash)**. Lý do: chuẩn của các chat app phổ biến (Zalo, Telegram, Slack-thumb), giảm tải auth mỗi request, browser cache tốt hơn. Path random đủ dài để không enumerate được.
- Q: Cache busting khi avatar đổi — URL cố định hay đổi theo version? → A: **Mỗi version avatar có path khác nhau** (object key bao gồm UUID/hash riêng cho lần upload đó). Client cache forever (`Cache-Control: public, max-age=31536000, immutable`). Realtime event đẩy URL mới → UI swap ngay, không có vấn đề stale cache.
- Q: Có cho user chỉnh khung crop trước khi upload trong MVP? → A: **Không — cắt giữa tự động (center-crop) trong v1**. Preview/crop UI có thể thêm ở version sau mà không phá API hay schema.
- Q: Khi đổi/xoá avatar, file cũ trong storage xử lý thế nào? → A: **Giữ 24h rồi GC job dọn**. Lý do: client có thể còn cache URL cũ vài giây sau khi đổi; xoá ngay có thể gây "ảnh vỡ" tạm thời cho client chậm nhận realtime event. Sau 24h chắc chắn không còn ref → xoá an toàn.
- Q: User chưa kết bạn / chưa cùng nhóm có thấy avatar của nhau qua URL không? → A: **Có, nếu họ có URL** (mặc định của public-read). Trên UI app sẽ không lộ URL ra ngoài context mà user kia có quyền nhìn user này (vd: search public profile, member list nhóm chung). URL bị "đoán" được là gần như không thể vì path ngẫu nhiên.

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Người dùng đặt ảnh đại diện cá nhân (Priority: P1)

User vào trang Hồ sơ của mình, chọn một ảnh từ máy, hệ thống cắt vuông tự động và lưu làm avatar. Sau đó avatar đó xuất hiện ở mọi nơi định danh user (danh sách hội thoại, header chat, bubble tin nhắn, thẻ liên hệ, danh sách thành viên nhóm), bao gồm cả phía người dùng khác trong vòng vài giây.

**Why this priority**: Đây là chức năng cốt lõi đầu tiên — không có nó thì tất cả hiển thị tiếp theo (chat list, member list, contact card) vẫn dùng chữ cái mặc định. Một mình story này đã giao một giá trị hoàn chỉnh: user "có mặt" trong ứng dụng bằng khuôn mặt/ảnh thật.

**Independent Test**: Mở app với 2 user A và B đang trong cùng một DM. A vào Hồ sơ → Đổi ảnh đại diện → Chọn ảnh JPG từ máy → Xác nhận. Kiểm tra:
1. Trên app của A: avatar mới xuất hiện ngay ở trang Hồ sơ, header DM (nếu mở), chat list.
2. Trên app của B (đang mở): avatar của A trong header DM với A và trong chat list được tự cập nhật mà không cần reload.

**Acceptance Scenarios**:

1. **Given** user A đăng nhập và đang ở trang Hồ sơ, chưa có avatar, **When** A bấm "Đổi ảnh đại diện" và chọn file PNG 2MB hợp lệ, **Then** hệ thống cắt vuông 1:1, lưu ảnh, và hiển thị avatar mới ở trang Hồ sơ trong vòng 3 giây kể từ khi xác nhận.
2. **Given** A vừa đổi avatar thành công, **When** A mở chat list, **Then** mọi mục mà avatar của A xuất hiện (mở DM/group có A, header chat A vừa chat) đều hiện avatar mới — không còn chữ cái đầu.
3. **Given** B đang mở một DM với A, **When** A đổi avatar, **Then** trong vòng 5 giây avatar trên header DM và bubble tin nhắn của A ở phía B được cập nhật mà không cần reload trang/app.
4. **Given** A chọn một file 8MB (vượt giới hạn), **When** A xác nhận upload, **Then** hệ thống từ chối với thông báo rõ "Ảnh tối đa 5 MB" và avatar cũ không thay đổi.
5. **Given** A chọn một file PDF, **When** A xác nhận upload, **Then** hệ thống từ chối với thông báo "Chỉ chấp nhận ảnh JPG/PNG/WebP" và avatar cũ không thay đổi.

---

### User Story 2 — Quản trị viên đặt ảnh đại diện cho nhóm (Priority: P2)

Quản trị viên (admin) của một nhóm mở trang quản lý nhóm, đổi ảnh đại diện cho nhóm. Tất cả thành viên hiện tại của nhóm thấy avatar mới ở chat list, header nhóm, trang thông tin nhóm — realtime, không cần reload. Thành viên thường (không phải admin) không có nút thao tác này.

**Why this priority**: Nhóm cần một định danh hình ảnh riêng để dễ phân biệt trong danh sách hội thoại (đặc biệt khi user có nhiều nhóm). Story này phụ thuộc và mở rộng cơ chế upload đã có ở P1, nhưng ràng buộc quyền (chỉ admin) là một yêu cầu nghiệp vụ riêng cần verify độc lập.

**Independent Test**: Tạo nhóm "Demo" có A (admin), B, C. A vào trang Quản lý nhóm → Đổi ảnh nhóm → Chọn ảnh hợp lệ. Kiểm tra:
1. App của A: avatar nhóm cập nhật ở chat list + header.
2. App của B, C (đang online): avatar nhóm cập nhật trong ≤ 5 giây mà không reload.
3. B (không phải admin) vào trang Quản lý nhóm: nút "Đổi ảnh nhóm" KHÔNG hiển thị/bị disable với chỉ dẫn "Chỉ admin được đổi ảnh nhóm".

**Acceptance Scenarios**:

1. **Given** A là admin nhóm "Demo", **When** A vào Quản lý nhóm và chọn "Đổi ảnh nhóm" với ảnh hợp lệ, **Then** hệ thống lưu avatar nhóm và phát sự kiện cập nhật tới tất cả thành viên của nhóm; chat list của A hiển thị avatar mới trong 3 giây.
2. **Given** A vừa đổi avatar nhóm thành công, **When** thành viên B (đang online) ở màn chat list hoặc header nhóm, **Then** avatar nhóm trên màn của B cập nhật trong ≤ 5 giây mà không cần reload.
3. **Given** B là thành viên thường (không phải admin), **When** B vào trang Quản lý nhóm, **Then** không thấy hoặc thấy disabled hành động "Đổi ảnh nhóm" kèm thông tin "Chỉ admin được đổi ảnh nhóm".
4. **Given** B (member) bằng cách nào đó gửi yêu cầu đổi avatar nhóm, **When** server nhận yêu cầu, **Then** server từ chối với thông báo quyền hạn và avatar nhóm không bị thay đổi.

---

### User Story 3 — Xoá avatar và trở về ảnh mặc định (Priority: P3)

User (cho avatar cá nhân) hoặc admin (cho avatar nhóm) có thể xoá avatar đang dùng. Sau khi xoá, định danh đó (user/nhóm) tự động trở về avatar mặc định là chữ cái đầu của tên trên nền màu — như hành vi trước khi feature này tồn tại.

**Why this priority**: Hỗ trợ undo / quyền riêng tư (user muốn gỡ ảnh khỏi public view) và kiểm soát thương hiệu nhóm. Là chức năng phụ trợ; có thể release sau P1 và P2 mà không chặn launch.

**Independent Test**: A có avatar. A vào Hồ sơ → "Xoá ảnh đại diện" → xác nhận. Kiểm tra:
1. Avatar của A trên app A và trên app B (đang xem DM với A) trở về chữ cái đầu + màu nền cũ trong ≤ 5 giây.
2. Tương tự với nhóm: admin xoá ảnh nhóm → nhóm trở về biểu tượng mặc định (chữ cái đầu của tên nhóm) trên mọi client.

**Acceptance Scenarios**:

1. **Given** A có avatar đang hiển thị, **When** A bấm "Xoá ảnh đại diện" trên trang Hồ sơ và xác nhận, **Then** avatar được gỡ; trang Hồ sơ và mọi vị trí hiển thị avatar của A trở về fallback (chữ cái đầu + màu nền).
2. **Given** admin A đã đặt avatar cho nhóm "Demo", **When** A bấm "Xoá ảnh nhóm" và xác nhận, **Then** nhóm "Demo" trở về biểu tượng mặc định ở tất cả thành viên trong ≤ 5 giây.
3. **Given** A đã xoá avatar của mình, **When** A đổi tên (giả định feature đổi tên đã có), **Then** chữ cái đầu của fallback cập nhật theo tên mới.

---

### Edge Cases

- **User chọn ảnh có tỉ lệ rất khác 1:1 (vd 1000x200)**: Hệ thống cắt vuông tự động lấy trung tâm; nếu cho phép, hiện preview để user xác nhận khung crop trước khi lưu (preview optional, không bắt buộc cho MVP).
- **Mất mạng giữa lúc upload**: Hệ thống báo lỗi rõ "Tải lên thất bại, vui lòng thử lại", giữ avatar cũ; KHÔNG để trạng thái "trắng" tạm thời.
- **User đổi avatar liên tiếp rất nhanh (vd 3 lần trong 5 giây)**: Lần đổi cuối cùng phải thắng — không bị race condition; client cũ phải xử lý đúng khi 2 sự kiện cập nhật đến gần nhau.
- **Avatar URL không tải được trên client (file bị xoá ngoài luồng, lỗi mạng)**: Client phải hiển thị fallback chữ cái đầu, không hiện biểu tượng "ảnh vỡ" hoặc ô trống.
- **Group bị soft-delete (xem feature 014)**: Avatar nhóm vẫn còn ở storage cho mục đích lịch sử, nhưng không cần truy cập trực tiếp từ UI nữa.
- **User bị xoá tài khoản**: Avatar của user đó vẫn hiển thị trong các tin nhắn lịch sử user đã gửi (nếu tin nhắn vẫn còn) — tránh tin nhắn cũ bị "mất danh tính" đột ngột.
- **Hai client của cùng một user (web + mobile sau này) đổi avatar gần như đồng thời**: Lần cập nhật đến server cuối cùng thắng; cả hai client đều thấy kết quả cuối qua realtime.

## Requirements *(mandatory)*

### Functional Requirements

**Upload & validate**

- **FR-001**: User MUST upload được ảnh đại diện cho chính mình từ trang Hồ sơ.
- **FR-002**: Admin của nhóm MUST upload được ảnh đại diện cho nhóm từ trang Quản lý nhóm.
- **FR-003**: Hệ thống MUST chấp nhận các định dạng ảnh tĩnh: JPEG, PNG, WebP. Các định dạng khác (GIF, BMP, HEIC, PDF, …) bị từ chối với thông báo "Chỉ chấp nhận ảnh JPG/PNG/WebP".
- **FR-004**: Hệ thống MUST từ chối ảnh có dung lượng gốc > 5 MB với thông báo "Ảnh tối đa 5 MB".
- **FR-005**: Hệ thống MUST tự động cắt ảnh về tỉ lệ vuông 1:1 theo trung tâm (center-crop) trước khi lưu chính thức. UI cho user kéo/chỉnh khung crop KHÔNG nằm trong MVP — sẽ thêm ở version sau nếu cần.
- **FR-006**: Hệ thống MUST sinh ra nhiều kích thước render-ready (vd 64, 128, 256, 512 cạnh) cho mỗi avatar, để các vị trí UI khác nhau tải kích thước phù hợp, tiết kiệm băng thông.

**Hiển thị & fallback**

- **FR-007**: Khi user/group đã có avatar, hệ thống MUST hiển thị avatar đó ở tất cả các vị trí định danh tương ứng:
  - Avatar user: trang Hồ sơ, danh sách hội thoại (DM/nhóm có user đó), header chat (DM), bubble tin nhắn của user trong DM và nhóm, thẻ liên hệ, danh sách thành viên nhóm.
  - Avatar nhóm: danh sách hội thoại (mục nhóm), header nhóm, trang quản lý nhóm, trang thông tin nhóm.
- **FR-008**: Khi user/group chưa có avatar hoặc avatar không tải được, hệ thống MUST hiển thị ảnh mặc định: chữ cái đầu của tên trên nền màu (giữ nguyên hành vi hiện tại).
- **FR-009**: Avatar của DM MUST là avatar của user đối phương (DM không có avatar riêng).

**Xoá & rollback**

- **FR-010**: User MUST xoá được avatar của chính mình; sau khi xoá, hiển thị trở về fallback chữ cái.
- **FR-011**: Admin nhóm MUST xoá được avatar nhóm; sau khi xoá, hiển thị nhóm trở về fallback.

**Quyền**

- **FR-012**: Chỉ admin của nhóm được phép đặt/đổi/xoá avatar nhóm. Thành viên thường bị từ chối (cả ở UI lẫn server) với thông báo "Chỉ admin được đổi ảnh nhóm".
- **FR-013**: User chỉ được đặt/đổi/xoá avatar của chính mình; KHÔNG có cách nào để user A đổi avatar của user B.

**Realtime**

- **FR-014**: Khi avatar user/nhóm thay đổi (đặt mới, đổi, hoặc xoá), hệ thống MUST phát sự kiện realtime tới các client liên quan:
  - Avatar user A: tới chính A (multi-device) và tới các user đang có quan hệ hiển thị với A (đang trong cùng DM, đang ở chat list có A, đang ở danh sách thành viên nhóm có A).
  - Avatar nhóm G: tới tất cả thành viên hiện tại của G.
- **FR-015**: Các client đang mở app MUST cập nhật hiển thị trong ≤ 5 giây sau khi nhận sự kiện, không cần reload trang/app.

**Bền vững & error**

- **FR-016**: Nếu upload thất bại (mạng, server, validate), hệ thống MUST giữ nguyên avatar cũ và hiển thị thông báo lỗi rõ ràng cho user.
- **FR-017**: Hệ thống MUST cung cấp URL avatar dạng public-read GET không yêu cầu xác thực; path/key trong storage được sinh ngẫu nhiên đủ dài (vd UUID hoặc hash 128-bit) để không thể enumerate.
- **FR-018**: Mỗi version avatar MUST có path/URL riêng (không reuse path khi user đổi avatar). Mục tiêu: client cache forever, realtime event đẩy URL mới → UI swap mượt không bị stale.
- **FR-019**: Khi avatar bị thay thế hoặc xoá, file ảnh cũ trong storage MUST được giữ ít nhất 24 giờ trước khi GC job xoá vật lý — tránh trường hợp client chậm cache URL cũ và gặp 404.

### Key Entities

- **Avatar (User Avatar)**: Đại diện ảnh đại diện cá nhân của một user. Thuộc tính chính: ID, user chủ sở hữu, URL các kích thước render-ready, thời điểm tạo/cập nhật, định dạng gốc. Một user có tối đa 1 avatar hiện hành tại mọi thời điểm.
- **Group Avatar (Room Avatar)**: Đại diện ảnh đại diện của một nhóm chat. Thuộc tính tương tự User Avatar nhưng gắn với group/room. Một group có tối đa 1 avatar hiện hành.
- **Avatar Fallback**: Quy ước hiển thị khi không có avatar — chữ cái đầu của tên + màu nền sinh tự động (deterministic theo định danh). Không phải dữ liệu lưu trữ, là quy ước UI.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 95% upload avatar hợp lệ (≤ 5 MB, định dạng được chấp nhận) hoàn tất và hiển thị trên thiết bị của chính user trong ≤ 3 giây kể từ lúc xác nhận, trên mạng băng thông trung bình.
- **SC-002**: 95% các thay đổi avatar (đặt mới, đổi, xoá) được các client liên quan đang online ghi nhận và hiển thị mới trong ≤ 5 giây, không cần thao tác reload thủ công.
- **SC-003**: Trong các vị trí hiển thị avatar (chat list, header chat, member list, bubble, contact card), khi avatar không có hoặc tải lỗi, 100% trường hợp hiển thị fallback chữ cái — không có ô trống hoặc icon "ảnh vỡ".
- **SC-004**: Tỉ lệ tải hiển thị avatar ở kích thước nhỏ (chat list, bubble) sử dụng phiên bản nhỏ hơn (vd 64/128 px), giảm dữ liệu băng thông trung bình mỗi lần load chat list ≥ 50% so với việc tải bản gốc.
- **SC-005**: 0 vụ thành viên thường (không phải admin) thay đổi được avatar nhóm trong test penetration / kiểm thử quyền hạn.

## Assumptions

- Người dùng đang truy cập từ trình duyệt web có hỗ trợ File API và CSS object-fit (mọi browser hiện đại). Hỗ trợ mobile native (chụp camera) là out of scope cho v1; có thể thêm sau mà không thay đổi spec backend.
- Cơ chế đặt/đổi tên nhóm và vai trò admin/member đã tồn tại từ feature 014; spec này KHÔNG redefine quy tắc về admin/member, chỉ tham chiếu.
- Storage object-store dùng cho avatar đã được chuẩn bị ở môi trường (đã có trong docker-compose của dự án), không cần thiết kế hạ tầng lưu trữ mới ở giai đoạn này.
- Hạ tầng realtime (Centrifugo) đã sẵn sàng để gánh thêm sự kiện cập nhật avatar; không cần thay đổi kiến trúc realtime tổng thể.
- Avatar fallback (chữ cái + màu) đã có deterministic generator ở frontend; spec này tái dùng, không định nghĩa lại thuật toán sinh màu.
- Avatar không cần versioning/history (xoá là xoá hẳn, đổi là ghi đè). Nếu sau này cần history, sẽ là feature riêng.
- Avatar không hỗ trợ ảnh động (GIF/video) ở phase này.
- Avatar emoji/sticker built-in (chọn từ thư viện) là feature khác; spec này chỉ xử lý ảnh do user upload.
