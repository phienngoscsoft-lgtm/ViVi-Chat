# Feature Specification: Lịch sử cuộc gọi (tab "Cuộc gọi" kiểu Viber)

**Feature Branch**: `046-call-history` | **Created**: 2026-12-07 | **Status**: Implemented (API + tầng dữ liệu app)

## Bối cảnh

Bản giao diện kiểu Viber có tab **Cuộc gọi**: danh sách mọi cuộc gọi gần đây gom từ mọi hội thoại
(ai, gọi đi/đến, nhỡ hay đã nghe, giờ, thời lượng), bấm để gọi lại. Hiện app chỉ hiện mỗi cuộc gọi
thành một bong bóng trong hội thoại tương ứng, chưa có chỗ xem chung.

## User Story 1 — Xem cuộc gọi gần đây (P1)

Người dùng mở tab Cuộc gọi và thấy các cuộc gọi đã kết thúc của mình, mới nhất trước.

**Acceptance**
1. Alice gọi Bob, Bob nghe 95 giây → Alice thấy "gọi đi · đã nghe · 1:35 · Bob"; Bob thấy "gọi đến · đã nghe · Alice".
2. Bob không nghe → Bob thấy cuộc gọi **nhỡ**; Alice thấy "gọi đi · không ai nghe".
3. Bob bấm từ chối → Bob thấy "đã từ chối". Alice tự huỷ khi đang đổ chuông → Alice thấy "đã huỷ".
4. Cuộc gọi nhóm hiện tên nhóm; mỗi người thấy kết cục của chính mình (người nghe: đã nghe, người không nghe: nhỡ).
5. Cuộc gọi đang đổ chuông/đang diễn ra chưa hiện; cuộc gọi mình không được mời không hiện.
6. Đã "xoá lịch sử" một hội thoại → các cuộc gọi trước mốc đó không hiện nữa.

## User Story 2 — Cuộn xem cuộc gọi cũ (P2)

Danh sách tải theo trang; cuộn xuống tải tiếp, không lặp không sót kể cả khi nhiều cuộc gọi trùng giờ.

## Functional Requirements

- **FR-001**: Liệt kê cuộc gọi đã kết thúc mà người xem có bản ghi tham gia (kể cả khách được mời ngoài hội thoại).
- **FR-002**: Kết cục tính theo góc nhìn người xem: ANSWERED / MISSED / DECLINED / NOT_ANSWERED / CANCELLED.
- **FR-003**: DM trả tên + id người kia; nhóm trả tên nhóm.
- **FR-004**: Thời lượng chỉ có khi đã nghe.
- **FR-005**: Ẩn cuộc gọi trước mốc xoá lịch sử của người xem.
- **FR-006**: Phân trang con trỏ, mặc định 30, tối đa 100; con trỏ hỏng → 400.

## Ngoài phạm vi

Màn tab Cuộc gọi (làm cùng đợt giao diện Viber); xoá từng dòng / xoá hết lịch sử gọi; lọc chỉ cuộc gọi nhỡ.
