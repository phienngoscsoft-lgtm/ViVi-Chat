# Quickstart: Ghim tin nhắn trong nhóm

**Feature**: 025-room-message-pin | **Ngày**: 2026-07-29

Hướng dẫn chạy và kiểm thử tay feature này.

## Chuẩn bị

```bash
make up            # centrifugo + redis + postgres
make backend       # :8080
make frontend      # flutter run -d chrome
```

Cần **2 tài khoản** và **1 nhóm có cả hai làm thành viên**. Tài khoản thứ 3 (không ở trong nhóm) để kiểm phần từ chối quyền.

## Kiểm nhanh backend bằng curl

```bash
TOKEN_A="<JWT của thành viên A>"
TOKEN_C="<JWT của người KHÔNG ở trong nhóm>"
ROOM_ID="c_..."          # id nhóm
MSG_ID="<id một tin trong nhóm>"

# 1. Ghim — trước feature này trả 400 UNSUPPORTED, giờ phải 200
curl -s -X PUT "localhost:8080/api/chat/messages/$MSG_ID/pin" \
  -H "Authorization: Bearer $TOKEN_A" -H 'Content-Type: application/json' \
  -d '{"pinned":true}'

# 2. Danh sách ghim của nhóm — items sắp xếp ghim mới nhất trước
curl -s "localhost:8080/api/rooms/$ROOM_ID/pins" \
  -H "Authorization: Bearer $TOKEN_A"

# 3. Ghim lại đúng tin đó — idempotent: items KHÔNG tăng, events KHÔNG thêm dòng
curl -s -X PUT "localhost:8080/api/chat/messages/$MSG_ID/pin" \
  -H "Authorization: Bearer $TOKEN_A" -H 'Content-Type: application/json' \
  -d '{"pinned":true}'

# 4. Người ngoài nhóm → 403
curl -s -o /dev/null -w '%{http_code}\n' "localhost:8080/api/rooms/$ROOM_ID/pins" \
  -H "Authorization: Bearer $TOKEN_C"

# 5. Dấu vết ghim theo cửa sổ thời gian (dùng khi cuộn lên trang cũ)
curl -s "localhost:8080/api/rooms/$ROOM_ID/pins?from=1750000000000&before=1760000000000" \
  -H "Authorization: Bearer $TOKEN_A"

# 6. Chống spam — bắn 35 lần trong 1 phút, các lần cuối phải bị từ chối (429)
for i in $(seq 1 35); do
  curl -s -o /dev/null -w '%{http_code} ' -X PUT \
    "localhost:8080/api/chat/messages/$MSG_ID/pin" \
    -H "Authorization: Bearer $TOKEN_A" -H 'Content-Type: application/json' \
    -d '{"pinned":true}'
done; echo
```

## Kịch bản smoke test tay

Cần 2 thiết bị / 2 cửa sổ trình duyệt, đăng nhập A và B, cùng mở một nhóm.

### Nhóm 1 — Ghim và bỏ ghim (US1)

| # | Thao tác | Kỳ vọng |
|---|---|---|
| 1.1 | A giữ/chuột phải một tin → "Ghim tin nhắn" | Không báo lỗi; banner ghim hiện ở đầu khung chat |
| 1.2 | A mở lại menu của chính tin đó | Nhãn đổi thành "Bỏ ghim" (FR-021) |
| 1.3 | **B** (không phải người ghim) chọn "Bỏ ghim" tin đó | Thành công — ghim là tài sản chung của nhóm (FR-002) |
| 1.4 | A ghim 3 tin khác nhau | Banner thu gọn hiện tin ghim mới nhất + chỉ báo số tin còn lại |
| 1.5 | Bấm mở rộng banner | Liệt kê đủ 3 tin, thứ tự ghim mới → cũ |

### Nhóm 2 — Realtime và dấu vết (US2)

| # | Thao tác | Kỳ vọng |
|---|---|---|
| 2.1 | A ghim một tin, **không** chạm vào máy B | Banner trên máy B cập nhật trong ~1-2s, không cần tải lại |
| 2.2 | Nhìn dòng thời gian trên cả hai máy | Có chip "A đã ghim một tin nhắn" đúng vị trí thời gian |
| 2.3 | **Kiểm tên hiển thị trên chip** | Phải là **tên thành viên A**, KHÔNG phải tên nhóm (R6 — lỗi dễ gặp nhất) |
| 2.4 | **Kiểm tên người gửi trong banner** | Phải là tên người đã gửi tin đó, KHÔNG phải tên nhóm (R6) |
| 2.5 | A bỏ ghim | Tin biến mất khỏi banner ở cả hai máy; chip "A đã bỏ ghim…" xuất hiện |
| 2.6 | Tắt mạng máy B ~15s rồi bật lại (A ghim thêm 1 tin lúc B offline) | Sau khi nối lại, banner của B đồng bộ đúng (FR-023); chip không bị nhân đôi (SC-008) |

### Nhóm 3 — Bền qua phiên và nhảy tới tin (US3)

| # | Thao tác | Kỳ vọng |
|---|---|---|
| 3.1 | Ghim một tin, thoát hẳn app, mở lại nhóm | Banner vẫn hiện tin đó |
| 3.2 | Cuộn nhóm cho tin ghim trôi rất xa, rồi bấm vào tin trong banner | Khung chat nhảy tới đúng tin và làm nổi bật (FR-020) |
| 3.3 | Ghim một tin đính kèm ảnh/file | Banner hiển thị mô tả nhận biết được, không để trống (US3-4) |
| 3.4 | Ghim một sticker / poll / lịch hẹn | Banner hiển thị đúng loại nội dung — đây là thứ cách dựng payload cũ bỏ sót (R3) |
| 3.5 | Cuộn lên tải trang lịch sử cũ có chứa lần ghim trước đây | Chip dấu vết của khoảng thời gian đó xuất hiện (FR-014) |
| 3.6 | Xoá lịch sử trò chuyện của nhóm ở phía mình (trong khi nhóm đang có tin ghim), rồi bấm vào tin đó trong banner | Banner **vẫn hiện** tin ghim (FR-010a); bấm vào hiện toast báo không tới được tin, không im lặng và không báo lỗi đỏ (FR-010b) |

### Nhóm 4 — Quyền và giới hạn

| # | Thao tác | Kỳ vọng |
|---|---|---|
| 4.1 | Tài khoản C (ngoài nhóm) gọi API ghim | 403 (FR-004) |
| 4.2 | Tài khoản C gọi API danh sách ghim | 403 (FR-009) |
| 4.3 | Bấm ghim/bỏ ghim liên tục > 30 lần trong 1 phút | Các lần vượt ngưỡng bị từ chối kèm thông báo rõ ràng (FR-006a) |
| 4.4 | Ngắt backend rồi bấm ghim | Giao diện hoàn tác trạng thái + hiện toast lỗi (FR-022) |

### Nhóm 5 — Hồi quy DM (bắt buộc — FR-024, SC-007)

| # | Thao tác | Kỳ vọng |
|---|---|---|
| 5.1 | Mở một hội thoại 1-1, ghim/bỏ ghim | Hoạt động y như trước |
| 5.2 | Kiểm banner + chip dấu vết trong DM | Hiển thị đúng như trước thay đổi |
| 5.3 | Thu hồi một tin đang ghim trong DM | Tin tự bị bỏ ghim, banner cập nhật (hành vi cũ phải còn nguyên) |
| 5.4 | Ghim một sticker trong DM | Nay hiển thị đầy đủ hơn trước (hệ quả tích cực của R3) |

## Chạy test tự động

```bash
cd chat-backend && ./mvnw test -Dtest=PinControllerIT   # gồm cả nested DM cũ và nhóm mới
cd chat_frontend && flutter test
```

## Bẫy đã biết

- **Tên nhóm lọt vào chỗ tên người**: `_displayName` trong màn hình chat là tên đối phương với DM nhưng là **tên nhóm** với nhóm. Kiểm kỹ mục 2.3 và 2.4.
- **Thu hồi tin trong nhóm chưa hoạt động** — không có gì để kiểm ở nhóm cho kịch bản 5.3; chỉ kiểm trong DM.
- **Trần 50 tin ghim** chỉ áp cho danh sách trả về; ghim thứ 51 vẫn thành công và vẫn nằm trong DB.
