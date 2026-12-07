# Báo cáo đo hiệu năng — Hệ thống Chat

> **Phạm vi:** Đọc lịch sử tin nhắn · **Dữ liệu:** 2.050.000 tin nhắn · **Ngày:** 10/07/2026
> **Môi trường:** Máy phát triển · PostgreSQL 15 (Docker) · HikariCP pool = 10
> Bản trình bày (HTML): [performance-report-2026-07-10.html](performance-report-2026-07-10.html) ·
> Script tái lập: [`chat-backend/scripts/perf/`](../chat-backend/scripts/perf/)

---

## Kết luận tổng quan — ĐẠT, sẵn sàng cho quy mô hiện tại

Hệ thống xử lý **tốt** khối dữ liệu 2,05 triệu tin nhắn. Thao tác đọc lịch sử hoàn tất
trong **1–2 mili-giây**, kể cả khi cuộn sâu về quá khứ. Ở mức tải đồng thời, hệ thống
phục vụ ổn định **~1.600 lượt đọc mỗi giây mà không phát sinh lỗi** — tương đương vài
nghìn người dùng hoạt động cùng lúc. Năng lực này **dư sức** cho nhu cầu hiện tại và
tăng trưởng trong tương lai gần. Có hai điểm cần theo dõi khi mở rộng tới quy mô hàng
chục nghìn người online đồng thời (xem mục 5).

| Chỉ số | Giá trị |
|---|---|
| Tin nhắn trong bộ dữ liệu thử nghiệm | **2,05 triệu** |
| Thời gian đọc lịch sử một hội thoại | **1–2 ms** |
| Lượt đọc tối đa, không phát sinh lỗi | **~1.600 / giây** |
| Người online đồng thời (chạy mượt) | **3.000 – 5.000** |

---

## 1. Phương pháp kiểm thử

1. **Tạo dữ liệu quy mô lớn** — bơm 2,05 triệu tin nhắn phân bố thực tế: một số hội
   thoại rất lớn (400.000 tin) xen lẫn nhiều hội thoại nhỏ, trải đều theo thời gian
   trong cả năm (phủ mọi phân vùng theo tháng).
2. **Đo tốc độ truy vấn** — phân tích thời gian thực thi (`EXPLAIN ANALYZE`) của từng
   loại truy vấn thật mà ứng dụng sử dụng: xem trang đầu, cuộn về quá khứ, tìm kiếm,
   tra cứu tin nhắn.
3. **Kiểm thử tải đồng thời** — mô phỏng số người dùng tăng dần (1 → 200) cùng lúc mở
   và cuộn một hội thoại 400.000 tin, đo thông lượng và độ trễ p50/p95/p99.

---

## 2. Tốc độ truy vấn đơn lẻ

| Thao tác | Thời gian | Đánh giá |
|---|--:|---|
| Xem trang đầu lịch sử (tin mới nhất khi mở hội thoại) | 1,0 ms | Rất nhanh |
| Cuộn sâu về quá khứ (bỏ qua ~100.000 tin gần nhất) | 2,5 ms | Rất nhanh |
| Tra cứu một tin theo mã (ví dụ khi mở tin được trả lời) | 0,06 ms | Rất nhanh |
| Tìm kiếm trong một hội thoại | 9,7 ms | Nhanh |
| Tìm kiếm toàn hệ thống | 24 – 476 ms | ⚠️ Cần giới hạn phạm vi |

Đọc lịch sử nhanh và **ổn định** dù dữ liệu lớn: cuộn về quá khứ xa gần như không chậm
hơn xem trang đầu (nhờ phân trang kiểu con trỏ + phân vùng theo tháng). Chỉ tìm kiếm
trên *toàn bộ* tin nhắn mới tốn thời gian đáng kể (tỉ lệ với số tin trùng khớp).

---

## 3. Tải đồng thời nhiều người dùng

| Số người đồng thời | Lượt/giây | Trung bình | 95% dưới | 99% dưới |
|---|--:|--:|--:|--:|
| 1 người | 301 | 3,1 ms | 4,1 ms | 6,7 ms |
| 10 người | 1.581 | 5,9 ms | 9,2 ms | 11,9 ms |
| 50 người | 1.628 | 29,2 ms | 50,0 ms | 61,8 ms |
| 100 người | 1.623 | 59,6 ms | 105,7 ms | 123,0 ms |
| 200 người | 1.588 | 122,9 ms | 185,2 ms | 252,4 ms |

Thông lượng đạt trần **~1.600 lượt/giây** và giữ ổn định. Khi có thêm người, hệ thống
không báo lỗi mà chỉ tăng nhẹ thời gian chờ — suy giảm "mềm", an toàn. Ngay ở 200 người
đồng thời liên tục, 99% yêu cầu vẫn hoàn tất dưới ~0,25 giây. **0 lỗi** trong toàn bộ
bài đo.

---

## 4. Ước lượng năng lực phục vụ

| Kịch bản | Số người | Trải nghiệm |
|---|--:|---|
| Online & thao tác cùng lúc | 3.000 – 5.000 | Mượt, độ trễ thấp |
| Online cùng lúc — kịch trần | ~10.000 | Bắt đầu tăng độ trễ |
| Tổng tài khoản đăng ký | 50.000 – 100.000+ | Vì không phải ai cũng online cùng lúc |

Ước lượng dựa trên giả định mỗi người đang hoạt động tạo khoảng 1 yêu cầu mỗi 7 giây.
Đây là con số tham chiếu để hình dung quy mô, không phải cam kết chính xác.

---

## 5. Hai điểm cần theo dõi khi mở rộng

### ⚠️ Giới hạn kết nối tới cơ sở dữ liệu (pool = 10)
Backend hiện dùng 10 "kênh" kết nối tới database (giống 10 quầy phục vụ). Đây là lý do
thông lượng chạm trần ~1.600 lượt/giây — không phải database chậm, mà là số kênh có hạn.
Đây là **giới hạn khi rất đông**, chưa phải vấn đề ở quy mô hiện tại.

**Hướng xử lý:** nâng số kết nối (`spring.datasource.hikari.maximum-pool-size` 10 → 20,
kèm tăng `max_connections` của Postgres) để tăng gấp đôi năng lực, hoặc tối ưu để mỗi
yêu cầu chiếm kết nối ngắn hơn (giảm các truy vấn phụ như reactions / bookmarks / pin
trong luồng đọc lịch sử). Chỉ cần làm khi tiến tới hàng chục nghìn người online.

### ⚠️ Tìm kiếm trên toàn bộ tin nhắn
Đọc theo hội thoại rất nhanh, nhưng tìm một từ trên *toàn bộ* kho tin nhắn tốn nhiều
thời gian hơn (24–476 ms) và tăng theo số tin trùng khớp. Tìm trong phạm vi một hội
thoại thì nhanh trở lại (~10 ms).

**Hướng xử lý:** luôn giới hạn tìm kiếm trong một hội thoại hoặc một khoảng thời gian;
chặn từ khoá dưới 3 ký tự ở tầng ứng dụng. Nếu sau này cần tìm kiếm toàn cục quy mô lớn,
cân nhắc công cụ tìm kiếm chuyên dụng (Postgres full-text `tsvector`, hoặc Meilisearch /
Elasticsearch).

---

## 6. Khuyến nghị

| Ưu tiên | Nội dung |
|---|---|
| **Ngay** | Không cần thay đổi gì — hệ thống đáp ứng tốt nhu cầu hiện tại. Giữ nguyên và theo dõi. |
| **Sớm** | Bổ sung giới hạn phạm vi cho tính năng tìm kiếm (theo hội thoại / thời gian, chặn từ khoá quá ngắn) — chi phí thấp, phòng ngừa chủ động. |
| **Khi cần** | Khi lượng người online tăng mạnh: nâng số kết nối database và tối ưu các truy vấn phụ trong luồng đọc lịch sử. |
| **Kế tiếp** | Đo bổ sung phần **gửi tin nhắn** và **realtime (Centrifugo)** — nơi dễ nghẽn trước tiên khi đông người, chưa nằm trong đợt đo này. |

---

## 7. Phạm vi & giới hạn của phép đo

- Đo trên **máy phát triển**; máy chủ production thực tế thường mạnh hơn, con số có thể cao hơn.
- Chỉ đo **đọc lịch sử tin nhắn**. Chưa đo luồng **gửi tin nhắn** và **realtime** (báo tin
  mới cho nhiều người) — nút thắt khi đông người có thể nằm ở đó.
- Ước lượng số người dùng dựa trên giả định hành vi trung bình, mang tính tham chiếu.

---

## 8. Phụ lục — Sự cố hiệu năng hiển thị avatar (frontend)

> **Phạm vi:** Riêng phần này nói về **hiệu năng cảm nhận phía client (Flutter)**, không
> liên quan tới các phép đo database ở mục 1–7. Đưa vào đây vì cùng chủ đề "hiệu năng".
> **Ngày ghi nhận & xử lý:** 10–11/07/2026 · **Môi trường:** máy ảo Android (layout mobile).

### 8.1. Hiện tượng
Khi mở một cuộc trò chuyện (nhóm/DM có ảnh đại diện), nội dung tin nhắn hiện ngay nhưng
**avatar chỉ hiện chữ cái đầu, phải ~1–2 giây sau ảnh thật mới hiện lên**, kèm một cú
nháy. Trong khi ở màn danh sách, avatar của chính người đó lại hiển thị bình thường.

### 8.2. Nguyên nhân gốc
**Phân mảnh cache ảnh theo kích thước render.** Backend cấp 4 kích thước avatar
(64/128/256/512 px); hàm `Avatar.urlForSize()` ở frontend map mỗi size render sang một URL
khác nhau:

| Vị trí hiển thị | Size render | Ảnh tải về (trước khi sửa) |
|---|--:|---|
| Danh sách hội thoại | 48 px | `128.png` (medium) |
| Bong bóng tin nhắn / avatar thành viên | 28 px | `64.png` (small) |

Cùng một người nhưng hai chỗ tải **hai file ảnh khác nhau**. Dù danh sách đã cache
`128.png`, khi mở vào chat thì bong bóng lại yêu cầu `64.png` — **ảnh chưa từng được
cache** → phải tải lại từ mạng (~1–2 s) → trong lúc chờ hiển thị chữ cái.

Hai yếu tố phụ làm chậm/gây nhầm chẩn đoán:
- Trên mobile, **header ẩn avatar** → avatar bị chậm mà người dùng thấy thực chất nằm
  trong **bong bóng tin nhắn**, không phải header.
- Đối tượng avatar của peer đôi khi chỉ có sau một lần gọi API async
  (`/api/chat/dm/{peerId}/info`), không sẵn ở frame đầu.

> **Lưu ý — không phải bug:** nhiều tài khoản test chưa upload ảnh (`avatar == null`) nên
> hiển thị vòng tròn chữ cái. Đây là hành vi đúng.

### 8.3. Cách xử lý (đã áp dụng)

| # | Thay đổi | Tệp |
|---|---|---|
| 1 | Gộp mọi size nhỏ (≤ 96 px: bubble/list/header) dùng chung **`mediumUrl` (128px)** → mỗi người chỉ tải & cache một ảnh, tái dùng khắp nơi | `data/models/avatar.dart` |
| 2 | Đổi `Image.network` → **`CachedNetworkImageProvider`** (cache đĩa dùng chung); chữ cái làm nền dưới + ảnh fade đè lên (hết nháy trắng) | `features/chat/widgets/avatar_with_presence.dart` |
| 3 | Truyền sẵn **`initialAvatar`** qua điều hướng → chat có avatar ngay frame đầu, không chờ API | `chat_open_args.dart`, `core/router.dart`, `chat_screen.dart` |
| 4 | **Precache** avatar cỡ bong bóng khi danh sách hiển thị | `features/chat/conversations_screen.dart` |
| 5 | *(Quét bổ sung 11/07)* Popup gợi ý `@mention` tái dùng `AvatarWithPresence` thay vì `Image.network` riêng — tránh phân mảnh cache lần hai theo *backend cache* (ảnh đã nằm trong cache đĩa nhưng `Image.network` dùng cache RAM riêng nên vẫn tải lại) | `features/chat/widgets/mention_suggestions.dart` |
| 6 | *(Quét bổ sung 11/07)* Ảnh "Avatar hiện tại" ở màn sửa hồ sơ đổi sang `CachedNetworkImageProvider` — dùng chung cache đĩa, mở hồ sơ không tải lại | `features/profile/avatar_edit_flow.dart` |

### 8.4. Bằng chứng đã khắc phục
Log runtime sau khi sửa: mọi avatar đều dùng `128.png` và đều `sync=true` (lấy từ cache
tức thì), không còn `sync=false` (tải mạng):

```
[AVATARDBG] name="Ngô Văn Phiên" size=28.0 url=.../128.png → frame=CÓ sync=true
[AVATARDBG] name="phiennv _97"   size=14.0 url=.../128.png → frame=CÓ sync=true
```

**Độ trễ còn lại (không tránh được):** lần đầu tiên tuyệt đối tải avatar của một người
chưa từng thấy trong phiên vẫn tốn một lượt tải mạng; sau đó luôn tức thì nhờ cache.

### 8.5. Nguyên nhân gốc thứ hai (phát hiện 11/07) — dữ liệu thành viên nhóm đến muộn

Sau đợt sửa trên, hiện tượng "chữ cái → 1–2 s → ảnh" **vẫn còn trong chat NHÓM** dù ảnh
đã nằm sẵn trong cache. Lý do: đây là **độ trễ dữ liệu, không phải độ trễ ảnh**.

- Bubble nhóm lấy avatar người gửi từ `_roomMembers[m.from]?.avatar`.
- `roomMembersProvider` (và `roomInfoProvider`) là `FutureProvider.autoDispose` —
  **rời phòng là dữ liệu thành viên bị vứt bỏ, vào lại là gọi API từ đầu**.
- Trong lúc chờ API (`/rooms/{id}/members`), `senderAvatar == null` → bubble hiện
  chữ cái; API về mới nhảy sang ảnh. Cache ảnh không cứu được vì thiếu chính URL.

Fix trước đó (`initialAvatar` truyền qua điều hướng) chỉ giải quyết DM và header nhóm,
chưa chạm tới avatar **từng thành viên** trong bubble.

**Cách xử lý:** giữ `autoDispose` nhưng gọi `ref.keepAlive()` **sau khi fetch thành
công** (`room/room_state.dart`) — thành công thì cache suốt phiên (vào lại phòng, avatar
có ngay frame đầu), fetch lỗi thì không cache (lần vào sau tự retry). An toàn về stale
vì mọi thay đổi thành viên (thêm/xoá, sự kiện Centrifugo) đã `ref.invalidate(...)` sẵn.

**Độ trễ còn lại (chấp nhận được):** lần ĐẦU TIÊN mở một phòng trong phiên vẫn phải chờ
một lượt API thành viên; các lần sau tức thì.

## 9. Phụ lục — JIT của Postgres làm `/api/conversations` khựng 1,5–2s (20/09/2026)

### 9.1. Hiện tượng

Ngay sau khi mở app, danh sách hội thoại thỉnh thoảng đứng 1,5–2 giây rồi mới hiện;
chờ một lúc rồi thao tác lại thì nhanh bình thường. Đo 15 lần gọi liên tiếp trên máy
dev (3,05 triệu tin, `messages` đã chia 26 partition):

```
 1: 0,039s    3: 2,066s ←    8: 1,560s ←
 2: 0,011s    4–7: ~0,01s    9–15: ~0,01s
```

### 9.2. Nguyên nhân gốc

Không phải câu SQL, mà là **JIT của Postgres**. Plan của `listForUser` phải gộp toàn
bộ partition của `messages` nên cost ước tính lên **891.143** — vượt cả `jit_above_cost`
(100k) lẫn `jit_optimize_above_cost` / `jit_inline_above_cost` (500k). Postgres kết
luận "query này đắt, compile bằng LLVM cho bõ":

```
JIT: Functions: 542
  Timing: Optimization 779ms, Emission 661ms, Total 1489ms
Execution Time: 1498,890 ms     ← phần query thật chỉ ~9ms
```

Vì sao chỉ thấy lúc mới mở app: Postgres dùng **custom plan cho 5 lần chạy đầu** của
một prepared statement rồi mới chuyển sang generic plan (cost thấp hơn, không JIT).
Đo bằng `PREPARE`/`EXECUTE`:

| Lần chạy | Kiểu plan | Thời gian |
|---|---|---|
| 1–5 | custom | ~1.450ms mỗi lần |
| 6 trở đi | generic | 0,5ms |

Prepared statement thuộc về **từng connection**, nên mỗi connection mới lại trả lại
cái giá đó 5 lần. Lúc app vừa mở, `_runPreFetchTopConversations` bắn ~28 request cùng
lúc khiến Hikari phải mở thêm connection vật lý — đúng thời điểm dính nặng nhất.

### 9.3. Cách xử lý (đã áp dụng)

Thêm `-c jit=off` vào service postgres của `docker-compose.dev.yml` và
`docker-compose.prod.yml`. JIT chỉ có lãi với query phân tích chạy hàng giây; chat toàn
query ngắn chạy rất nhiều nên luôn lỗ.

Đo lại sau khi tắt:

| Truy vấn | JIT bật | JIT tắt |
|---|---|---|
| Danh sách DM | 1.499ms | 9ms |
| Danh sách nhóm | 287ms | 7,8ms |
| `EXECUTE` lần 1–5 | ~1.450ms | 0,5–6,8ms |

`GET /api/conversations` qua HTTP: hết sạch spike, 15/15 lần dưới 31ms.

**Đừng trông vào việc image thiếu module:** `postgres:15-alpine` (bản dùng ở production)
**có** kèm `llvmjit.so`, nên prod cũng dính y hệt chứ không được miễn.

### 9.4. Độ trễ còn lại (chưa xử lý)

Mọi truy vấn chạm `messages` vẫn tốn **13–27ms planning time** chỉ vì số partition.
Nhân với ~28 request lúc khởi động là ~0,5s — nhỏ hơn JIT một bậc. Hướng duy nhất còn
lại là giảm số request trong đợt prefetch; bản thân các câu SQL đã tối ưu.

---

*Bộ script tái lập kết quả: [`chat-backend/scripts/perf/`](../chat-backend/scripts/perf/)
— gồm `01_seed_messages.sql`, `02_explain_queries.sql`, `03_load_test.mjs`, `README.md`.*
