# Quickstart — Feature 014 Group Chat

Test thủ công end-to-end 4 user stories sau khi implement xong.

## 0. Setup

```bash
# Start backend + centrifugo + postgres
make up
make backend

# Start frontend (Chrome)
make frontend
```

Mở 3 tab Chrome trỏ tới Flutter Web. Đăng nhập 3 tài khoản khác nhau:
- Alice (creator)
- Bob (member)
- Carol (member)

## 1. US1 — Tạo nhóm và chat cơ bản (MVP)

**Alice (tab 1)**:
1. Trong info panel của DM với Bob: click nút "Tạo nhóm" → push route `/rooms/new` với seedPeerId=Bob.id.
2. Trong screen tạo nhóm: thấy Bob đã được pre-select. Tap thêm Carol từ search.
3. Nhập tên "Test nhóm 014". Bấm "Tạo".

**Expected**:
- Alice được redirect vào `/chat/<roomId>`.
- Bob (tab 2) thấy nhóm "Test nhóm 014" xuất hiện ở đầu danh sách hội thoại trong < 3 giây (qua kênh `system:<bobId>` event `room.joined`).
- Carol (tab 3) cũng vậy.

4. Alice gửi tin "xin chào cả nhà".

**Expected**:
- Bob và Carol nhận tin realtime trong < 2 giây (SC-002).
- Tin của Alice ở 2 tab kia hiển thị kèm avatar + tên "Alice" phía trên bubble.
- Tin tiếp theo Alice gửi liên tiếp (trong 5 phút) ẩn avatar/tên (cluster).

5. Bob trả lời "Chào bạn".

**Expected**:
- Alice và Carol nhận tin với avatar + tên "Bob".
- Trong tab Alice: dòng "Bob" + avatar hiển thị trước bubble; tab Bob: tin của Bob hiển thị bên phải (mình), không avatar/tên.

## 2. US1 — Edge cases

6. Alice tạo nhóm chỉ chọn 1 người (Bob).

**Expected**: Nút "Tạo" disabled hoặc click → toast "Cần tối thiểu 3 thành viên".

7. Alice mở `/rooms/new`, để trống name, chọn Bob+Carol+Dave, bấm Tạo.

**Expected**: Tên nhóm tự sinh "Bob, Carol, Dave…" (hoặc tương tự).

8. Alice bấm "Tạo" hai lần nhanh liên tiếp (mô phỏng network slow + double click).

**Expected**: Chỉ 1 nhóm được tạo (idempotency theo `clientRoomId`).

## 3. US2 — Quản lý thành viên

**Alice (admin)**:
1. Mở info panel của nhóm → tap "Xem tất cả" trên section Thành viên → screen `/rooms/<id>/members`.
2. Bấm nút "+ Thêm" → search user Dave → tick → confirm.

**Expected**:
- Dave (đăng nhập tab 4) thấy nhóm xuất hiện ở danh sách hội thoại.
- Danh sách thành viên ở screen của Alice/Bob/Carol cập nhật realtime — Dave xuất hiện ở cuối với role MEMBER.

3. Alice tap Bob trong danh sách → bottom sheet → "Thăng cấp lên admin" → confirm.

**Expected**: Bob đổi role thành ADMIN. Badge "Quản trị" xuất hiện cạnh tên Bob ở mọi tab.

4. Bob (tab 2) giờ là admin: thử thêm thành viên hoặc đổi tên nhóm — phải thành công.

5. Alice tap Carol → bottom sheet → "Xoá khỏi nhóm" → confirm.

**Expected**:
- Carol (tab 3) thấy nhóm biến mất khỏi danh sách hội thoại, toast "Bạn đã bị xoá khỏi nhóm" (qua `system:<carolId>` event `room.kicked`).
- Carol cố gửi tin (nếu vẫn còn UI chat open): server từ chối 403.

6. Bob (admin) cố kick chính mình → server từ chối với 400 SELF_KICK_FORBIDDEN.

7. Alice bấm "Đổi tên nhóm" → "Nhóm mới" → save.

**Expected**: Tên nhóm cập nhật cho tất cả member realtime (event `room.updated`).

8. Test auto-promote: Bob (admin) rời nhóm khi Alice là admin còn lại. Sau đó Alice rời nhóm.

**Expected**:
- Alice rời → còn Dave là MEMBER. Hệ thống auto-promote Dave thành ADMIN trong cùng giao dịch.
- Dave (tab 4) mở info panel thấy mình là admin.

9. Alice (đã rời) re-login và Bob (đã rời) cũng re-login: kiểm tra cả hai KHÔNG còn thấy nhóm.

10. Dave rời nhóm cuối cùng:

**Expected**: Nhóm soft-delete, ẩn khỏi danh sách hội thoại của Dave. Backend `conversations.deleted_at` set timestamp.

## 4. US3 — Info panel & media reuse

1. Tạo nhóm mới Alice/Bob/Carol. Gửi vài tin nhắn, vài ảnh, 1 file, 1 link.

2. Alice mở info panel của nhóm.

**Expected**:
- Header: avatar nhóm + tên + "3 thành viên" + icon edit (admin tap → dialog đổi tên).
- 4 quick action: Tắt thông báo / Ghim hội thoại / Thêm thành viên / Rời nhóm (đỏ).
- Section "Thành viên" hiện top 5 (ở đây 3) + chevron "Xem tất cả".
- 3 section "Ảnh/Video", "File", "Link" hiển thị nội dung như feature 013 (reuse endpoints).

3. Carol (member thường) mở info panel.

**Expected**:
- Nút "Thêm thành viên" disabled hoặc ẩn.
- Nút "Rời nhóm" (đỏ) visible.
- Header KHÔNG có icon edit (chỉ admin).

4. Carol bấm "Rời nhóm" → dialog xác nhận → confirm.

**Expected**: Carol rời, nhóm biến mất khỏi danh sách hội thoại của Carol.

## 5. US4 — Conversation list

1. Sau khi tạo nhóm và gửi tin, mở danh sách hội thoại bên trái.

**Expected**:
- Nhóm hiện với avatar nhóm (placeholder generated từ id/name) + tên nhóm + dòng preview "<sender>: <preview>".
- Nếu tin cuối là của caller → prefix "Bạn: …".

2. Pin nhóm → kiểm tra nhóm lên đầu, sort cùng các DM được pin.

3. Mute nhóm 1 giờ → kiểm tra badge unread bị xám + icon chuông gạch xuất hiện.

## 6. Smoke regression cho DM

Sau khi merge feature 014, kiểm tra DM 1-1 (feature đã có) vẫn hoạt động đầy đủ:
- Gửi tin text/ảnh/file/sticker/contact.
- Reply, recall, forward, bookmark, hide-for-me.
- Pin/Mute DM.
- Info panel DM hiển thị đúng (không bị refactor làm vỡ branch DM).
- Link preview vẫn fetch async.

## 7. Performance check

1. Tạo nhóm 100 thành viên (script seed nếu cần).

**Expected**:
- POST `/api/rooms` thành công trong < 5 giây.
- Gửi tin trong nhóm 100 thành viên: 95% các thành viên khác nhận trong < 2 giây.

2. Conversation list khi user là member của 50 nhóm: load trong < 1 giây.

---

Khi tất cả bước trên pass, đánh dấu T078 (manual smoke test) DONE trong tasks.md.
