# Quickstart — 039 Sticker cá nhân

Kịch bản kiểm thủ công end-to-end. Chạy sau khi test tự động đã xanh.

## Chuẩn bị

```bash
make up          # postgres + minio + centrifugo + redis
make backend     # Flyway chạy V80__personal_stickers.sql
make frontend    # hoặc flutter run -d macos / thiết bị Android
```

> **Tính năng bật mặc định** từ 2026-10-04 (trước đó tạm ẩn từ 2026-10-01).
> Cần tắt cho bản build trỏ tới máy chủ chưa có API 039 thì chạy/build kèm cờ, ví dụ:
> `flutter build windows --dart-define=PERSONAL_STICKERS=false`.
> Công tắc nằm ở `chat_frontend/lib/features/chat/sticker/personal/personal_sticker_feature.dart`.

- Hai tài khoản A (Lan), B (Minh) cùng một nhóm và có cuộc trò chuyện 1:1 với nhau.
- Kiểm `chat-attachments/sticker/` đang public-read (sticker hệ thống hiện được là đủ). Nếu sticker hệ thống báo 403 ở local, xem bẫy trong memory "Gói sticker Bé Hài Hước".

Lệnh xem kho và DB khi cần đối chiếu:

```bash
docker exec app_chat_minio mc ls --recursive local/chat-attachments/sticker/personal/ 2>/dev/null \
  || docker run --rm --network app-chat_default --entrypoint sh minio/mc -c \
     "mc alias set l http://minio:9000 minioadmin minioadmin >/dev/null && mc ls --recursive l/chat-attachments/sticker/personal/"
docker exec -it app_chat_postgres psql -U chat -d chat -c \
  "select id, owner_user_id, left(image_hash,8) h, hidden_at, first_sent_at from stickers where owner_user_id is not null order by collected_at desc;"
```

## US1 — Tạo và gửi (P1)

1. A mở bảng chọn → mục "Của tôi" hiện lời mời + nút "+".
2. Bấm "+" → chọn **ảnh chụp dọc từ điện thoại** (EXIF xoay, ≥ 12MP) → khung cắt mặc định ở giữa → kéo góc, kéo thân khung. Khung không vượt 4:1 và không ra ngoài ảnh.
3. Bấm "Tạo". Kỳ vọng:
   - Sticker hiện ở đầu "Của tôi" trong < 30 giây.
   - Ảnh đúng chiều (không nằm ngang).
   - Trong kho có đúng 1 object `.jpg`.
4. Lặp lại với **PNG nền trong suốt**. Kỳ vọng: object `.png`, nền trong suốt trong bong bóng chat (cả nền sáng lẫn tối).
5. A bấm sticker gửi cho B (1:1) và vào nhóm. B nhận realtime, sticker không viền, cùng cỡ sticker hệ thống. Sticker lên đầu "Gần đây" của A.
6. A mở app trên máy thứ hai → "Của tôi" có đủ sticker vừa tạo.
7. Tắt mạng giữa lúc tải lên → toast lỗi thân thiện; "Của tôi" không có ô hỏng; `quota.usedToday` không tăng.
8. Chọn file không hợp lệ, mỗi loại ra đúng một câu báo và **không** mở bước cắt:
   - ảnh GIF → "Sticker chỉ dùng ảnh tĩnh nên chưa nhận ảnh GIF…" (trên Android bộ chọn mã hoá lại ảnh nên nhận ra GIF qua đuôi file);
   - file không phải ảnh, hoặc TIFF/SVG → "Định dạng này chưa dùng được để làm sticker…";
   - ảnh JPG/PNG bị hỏng → "Ảnh bị lỗi nên không đọc được…".
9. Chọn WebP động hoặc PNG động → bước cắt mở, có dòng báo "Đây là ảnh động… sẽ không chuyển động"; sticker tạo ra đứng yên.

## US2 — Lưu thành sticker (P2)

1. B chuột phải (desktop) / nhấn giữ (mobile) vào tin sticker cá nhân của A → "Lưu thành sticker". Kỳ vọng:
   - Sticker hiện ngay trong "Của tôi" của B, không qua bước cắt.
   - Số object trong kho **không đổi**.
2. B lưu lại lần nữa → toast "Sticker đã có trong bộ sưu tập", `usedToday` không đổi.
3. A gửi 3 ảnh liền nhau (thành cụm ảnh). B chuột phải đúng ảnh thứ 2 → "Lưu thành sticker" → bước cắt mở với đúng ảnh đó.
4. Menu của tin sticker hệ thống, video, tệp, GIF, tin đã thu hồi **không** có "Lưu thành sticker".

## US3 — Xoá (P2)

1. A xoá sticker S đã gửi ở US1 (có bước xác nhận). Kỳ vọng:
   - S biến mất khỏi "Của tôi" và "Gần đây".
   - Tin cũ chứa S vẫn hiện ở A và B.
   - Mở trên máy chưa từng cache ảnh (web ẩn danh), S vẫn hiện.
   - DB: `hidden_at` có giá trị.
2. A tạo sticker T rồi xoá ngay, chưa gửi. Kỳ vọng: dòng của T biến mất trong DB, object của T biến mất khỏi kho.
3. B đã lưu S (US2). A xoá S → sticker của B vẫn hiện và vẫn gửi được.
4. Máy thứ hai của A còn S trong "Gần đây": mở lại bảng chọn → S không còn. Gọi thẳng API gửi S → 400 `STICKER_DELETED`.

## US4 — Giới hạn và bảo vệ máy chủ (P3)

Đặt tạm giới hạn nhỏ cho dễ thử:

```bash
APP_PERSONAL_STICKER_MAX_ACTIVE=3 APP_PERSONAL_STICKER_DAILY_LIMIT=4 make backend
```

1. Tạo tới sticker thứ 3 → bấm "+" lần nữa → thông báo "đã đủ" **trước** khi mở bộ chọn ảnh.
2. Xoá 1 cái, tạo lại → lượt thứ 4 thành công; lượt thứ 5 → thông báo hết lượt hôm nay.
3. Gọi thẳng API:

```bash
TOKEN=...  # JWT của A
# ảnh bom: PNG nhỏ khai 16000×16000
python3 -c "import zlib,struct;w=h=16000;raw=zlib.compress(b'\x00'*(w*4+1)*64);
c=lambda t,d:struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff);
open('/tmp/bomb.png','wb').write(b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',w,h,8,6,0,0,0))+c(b'IDAT',raw)+c(b'IEND',b''))"
curl -s -H "Authorization: Bearer $TOKEN" -F file=@/tmp/bomb.png http://localhost:8080/api/stickers/mine
# → 400 STICKER_IMAGE_TOO_LARGE, heap backend không nhảy
head -c 6000000 /dev/urandom > /tmp/big.bin
curl -s -H "Authorization: Bearer $TOKEN" -F file=@/tmp/big.bin http://localhost:8080/api/stickers/mine
# → 413 STICKER_FILE_TOO_LARGE
printf '%%PDF-1.4 fake' > /tmp/fake.jpg
curl -s -H "Authorization: Bearer $TOKEN" -F file=@/tmp/fake.jpg http://localhost:8080/api/stickers/mine
# → 400 STICKER_UNSUPPORTED_FORMAT
```

4. Gửi sticker cá nhân của A bằng token của B qua API gửi tin → 403 `PERSONAL_STICKER_NOT_OWNED`. Chuyển tiếp tin chứa sticker đó bằng B → thành công.

## Sao lưu (FR-039)

Sau khi có sticker cá nhân, trên máy có backup:

```bash
./scripts/backup-prod.sh ./backups && ls backups/minio_live/chat-attachments/sticker/personal/ | head
./scripts/restore-prod.sh   # diễn tập: kết luận DÙNG ĐƯỢC
```
