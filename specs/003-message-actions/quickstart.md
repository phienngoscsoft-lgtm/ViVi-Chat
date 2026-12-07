# Quickstart: Message Actions on DM

**Feature**: 003-message-actions | **Plan**: [plan.md](./plan.md) | **Spec**: [spec.md](./spec.md)

Kịch bản kiểm thử thủ công cho từng user story. Chạy sau khi feature implement xong, **trước khi merge**, để tự verify spec đáp ứng.

## Chuẩn bị

```bash
# 1. Khởi động infra
make up
# 2. Backend
make backend       # http://localhost:8080
# 3. Frontend (tab khác)
make frontend      # http://localhost:<port> — chrome auto
```

Đăng ký 3 tài khoản test (mỗi cái 1 tab Chrome incognito):
- Alice (`u_alice` sau khi register)
- Bob (`u_bob`)
- Carol (`u_carol`)

---

## 1. US1 — Trả lời có ngữ cảnh (P1)

### 1a. Happy path

1. Alice mở DM với Bob, gửi 3 tin: "tin một", "tin hai", "tin ba".
2. Bob mở DM với Alice → giữ "tin một" → "Trả lời" → composer hiện reply preview "Alice • tin một" → gõ "đồng ý" → gửi.
3. **Verify**:
   - Bubble mới của Bob có quote panel xám phía trên với "Alice • tin một".
   - Alice (tab Alice) nhận tin realtime, bubble Bob hiển thị cùng quote.
   - Reload trang Bob → quote vẫn còn nguyên.
   - Tap vào quote → list cuộn về "tin một".

### 1b. Cancel quote

1. Bob giữ "tin hai" → "Trả lời" → composer hiện preview → nhấn X trên preview.
2. **Verify**: Preview biến mất; gửi "không quote nữa" → bubble Bob mới không có quote.

### 1c. Edge — reply tin đã recall

1. Alice gửi "sắp recall", chờ Bob nhận.
2. Bob giữ "sắp recall" → "Trả lời" → composer hiện preview.
3. Tab Alice: giữ "sắp recall" → "Thu hồi" → xác nhận.
4. **Verify Bob**: Preview tự cập nhật thành "Tin nhắn đã thu hồi" hoặc auto-cancel + toast "Tin nhắn gốc đã thu hồi". Bob không thể gửi reply nữa (composer disable hoặc send button blocked).

### 1d. Edge — reply tới tin đã recall qua API (defense in depth)

```bash
# Alice recall tin trước
curl -X POST http://localhost:8080/api/chat/messages/m_XX/recall -H "Authorization: Bearer $ALICE_JWT"
# Bob cố gửi reply
curl -X POST http://localhost:8080/api/chat/dm/u_alice/messages \
  -H "Authorization: Bearer $BOB_JWT" -H "Content-Type: application/json" \
  -d '{"text":"reply tin recall","replyToMessageId":"m_XX","clientMessageId":"c_test"}'
# Expected: 409 {"error":"REPLY_TO_RECALLED",...}
```

---

## 2. US2 — Thu hồi tin nhắn (P1)

### 2a. Happy path

1. Alice gửi "test 50tr lương" cho Bob.
2. Alice giữ tin → "Thu hồi" → xác nhận.
3. **Verify**:
   - Bubble Alice: italic xám "Tin nhắn đã thu hồi" + icon. Không còn text gốc.
   - Bob (tab Bob): cùng placeholder, realtime trong < 1s.
   - Reload cả 2 tab → vẫn placeholder.

### 2b. Cascade reactions

1. Alice gửi "ý hay". Bob react ❤️, Alice react 👍.
2. Alice thu hồi.
3. **Verify**: Trên bubble placeholder, không còn emoji nào hiển thị (cả 2 tab).

### 2c. Cascade pin

1. Alice gửi "ý hay quá". Bob ghim tin (banner ghim hiện lên).
2. Alice thu hồi tin.
3. **Verify**: Banner ghim biến mất khỏi đầu chat, cả 2 tab realtime. Pin event chip "Bạn đã bỏ ghim do thu hồi" (hoặc tương đương) chèn vào timeline.

### 2d. Idempotent

```bash
curl -X POST http://localhost:8080/api/chat/messages/m_YY/recall -H "Authorization: Bearer $ALICE_JWT"
# Lần 2:
curl -X POST http://localhost:8080/api/chat/messages/m_YY/recall -H "Authorization: Bearer $ALICE_JWT"
# Expected: cùng response, cùng recalledAt. Backend chỉ publish event lần 1.
```

### 2e. Edge — Bob không phải sender thử recall

```bash
curl -X POST http://localhost:8080/api/chat/messages/m_YY/recall -H "Authorization: Bearer $BOB_JWT"
# Expected: 403 {"error":"RECALL_FORBIDDEN",...}
```

### 2f. Edge — không giới hạn thời gian (Zalo-aligned)

1. Manual: UPDATE messages SET created_at = now() - interval '6 months' WHERE id='m_old';
2. Alice mở chat → giữ tin cũ → action "Thu hồi" VẪN xuất hiện → bấm → thành công.

---

## 3. US3 — Xoá chỉ ở phía tôi bền vững (P1)

### 3a. Happy path

1. Alice xoá-ở-phía-tôi 2 tin trong DM với Bob.
2. **Verify Alice**: 2 tin biến khỏi UI. Reload → vẫn ẩn. Đăng nhập Alice ở tab incognito khác → vẫn ẩn.
3. **Verify Bob** (cùng DM): 2 tin còn nguyên.

### 3b. Reply qua tin Alice đã hide

1. Bob giữ một trong 2 tin Alice đã hide → "Trả lời" → gửi reply.
2. **Verify Alice**: Nhận tin reply của Bob nhưng quote hiển thị "Tin nhắn đã bị ẩn ở phía bạn"; **Verify Bob**: quote hiển thị bình thường (Bob vẫn thấy tin gốc).

### 3c. Batch hide

1. Alice vào DM → giữ 1 tin → "Chọn nhiều" → tick 5 tin → "Xoá ở phía bạn".
2. **Verify**: Cả 5 biến khỏi UI Alice. Bob không bị ảnh hưởng. Reload → vẫn ẩn.

---

## 4. US4 — Forward multi-recipient (P2)

### 4a. Single message → multi recipients

1. Alice trong DM với Bob, giữ tin của Bob "địa chỉ: 123 X" → "Chia sẻ" → màn forward picker.
2. Tick Carol + Dave + Eve → Gửi.
3. **Verify**:
   - 3 DM của Alice (Alice-Carol, Alice-Dave, Alice-Eve) nhận realtime một bubble mới với text "địa chỉ: 123 X" + nhãn nhỏ italic "Đã chuyển tiếp".
   - 3 DM tương ứng nhảy lên đầu danh sách hội thoại của Alice.

### 4b. Multi message × multi recipient

1. Alice tick 3 tin liên tiếp (multi-select) → "Chia sẻ" → tick Carol + Dave.
2. **Verify**: Carol nhận 3 bubble, Dave nhận 3 bubble, mỗi bubble có nhãn "Đã chuyển tiếp"; thứ tự thời gian như gốc.

### 4c. Idempotent

```bash
# Lần 1
curl -X POST http://localhost:8080/api/chat/messages/forward \
  -H "Authorization: Bearer $ALICE_JWT" -H "Content-Type: application/json" \
  -d '{"messageIds":["m_42"],"recipientUserIds":["u_carol"],"clientBatchId":"fwd-test-001"}'
# Lần 2 — cùng clientBatchId
curl -X POST http://localhost:8080/api/chat/messages/forward \
  -H "Authorization: Bearer $ALICE_JWT" -H "Content-Type: application/json" \
  -d '{"messageIds":["m_42"],"recipientUserIds":["u_carol"],"clientBatchId":"fwd-test-001"}'
# Expected: cùng response, cùng batchId. Carol chỉ nhận 1 tin.
```

### 4d. Edge — self forward

```bash
curl -X POST http://localhost:8080/api/chat/messages/forward \
  -d '{"messageIds":["m_42"],"recipientUserIds":["u_alice"],"clientBatchId":"fwd-self"}'
# Expected: 400 {"error":"SELF_FORWARD_NOT_ALLOWED",...}
```

### 4e. Edge — forward tin đã recall

```bash
# Alice recall m_99 trước, rồi forward
curl -X POST http://localhost:8080/api/chat/messages/forward \
  -d '{"messageIds":["m_99"],"recipientUserIds":["u_carol"],"clientBatchId":"fwd-bad"}'
# Expected: 409 {"error":"MESSAGE_RECALLED","details":{"messageId":"m_99"}}
```

### 4f. Edge — batch quá lớn

```bash
# Tạo body với 21 messageIds → 400 BATCH_TOO_LARGE
```

---

## 5. US5 — Bookmark cá nhân (P2)

### 5a. Happy path

1. Alice giữ tin "địa chỉ shop X" → "Đánh dấu tin nhắn" → icon star vàng bật trên bubble.
2. Alice click nav "Tin nhắn quan trọng" → màn bookmarks hiển thị tin vừa đánh dấu + DM gốc (peer Bob, snippet).
3. Tap entry → mở DM Alice-Bob và cuộn về tin.
4. **Verify Bob**: KHÔNG thấy star vàng trên cùng tin (private).

### 5b. Unbookmark

1. Alice giữ tin đã bookmark → "Bỏ đánh dấu" → star tắt.
2. Reload bookmarks screen → tin biến mất.

### 5c. Limit

1. Seed 1000 bookmark cho Alice qua SQL.
2. Alice bookmark tin thứ 1001 → toast/error "Đã đạt giới hạn 1000 tin quan trọng, vui lòng bỏ bớt".

### 5d. Bookmark giữ khi tin gốc recall

1. Alice bookmark tin của Bob.
2. Bob recall tin đó.
3. Alice mở bookmarks → entry vẫn còn, hiển thị placeholder "Tin nhắn đã thu hồi". Tap → mở DM bình thường.

### 5e. Cascade khi hide cùng tin

1. Alice bookmark tin Y trong DM Alice-Bob.
2. Alice xoá-ở-phía-tôi tin Y.
3. Alice mở bookmarks → entry tin Y đã biến mất (FR-034).

---

## 6. US6 — Multi-select batch (P2)

### 6a. Batch forward

1. Alice giữ 1 tin → "Chọn nhiều" → tick 5 tin → action bar batch hiện "Đã chọn 5".
2. Tap icon "Chia sẻ" → màn forward picker → tick Carol + Dave → gửi.
3. **Verify**: Carol/Dave mỗi người nhận 5 tin với nhãn "Đã chuyển tiếp". Alice thoát chế độ select.

### 6b. Batch hide

1. Alice tick 5 tin → "Xoá ở phía bạn".
2. **Verify**: 5 tin biến khỏi UI Alice. Bob không bị ảnh hưởng. Reload → vẫn ẩn.

### 6c. Edge — multi-select với tin của Bob

1. Alice multi-select gồm tin của Bob + tin của mình.
2. **Verify**: Action "Thu hồi" KHÔNG xuất hiện trong action bar (vì có tin của peer); chỉ Copy + Forward + Hide xuất hiện.

---

## 7. US7 — Submenu "Tuỳ chọn khác" (P3)

1. Mở context menu trên một tin → "Tuỳ chọn khác" → submenu hiện 2 mục: "Lưu cloud của tôi" và "Đọc thành tiếng".
2. Tap mỗi mục → toast "Tính năng đang phát triển" hoặc tương đương rõ ràng.

---

## Definition of Done

- [ ] Mục 1a..1d, 2a..2f, 3a..3c, 4a..4f, 5a..5e, 6a..6c, 7 đều pass.
- [ ] `mvn -o test` xanh (≥ 5 IT class mới + regression).
- [ ] `flutter test` xanh (≥ 3 widget test mới + regression).
- [ ] `docs-app-chat/api.md` đã cập nhật 5 endpoint mới + extension shape.
- [ ] `docs-app-chat/roadmap.md` đã tick mục liên quan.
- [ ] Không có log lộ text tin đã recall (grep `recalled_at` rows trong logs/test output không thấy nội dung).
