# Load test — đo năng lực VPS cho N người online (feature 016)

Đo xem VPS chịu được bao nhiêu người **online đồng thời** gửi tin + file, bằng
cách mô phỏng tải thật rồi quan sát độ trễ (client) **và** RAM/CPU (server).

## ⚠️ Đọc trước khi chạy

1. **KHÔNG bắn thẳng vào prod đang có người dùng thật.** Test sẽ ghi tin nhắn +
   file thật → làm bẩn DB và **ngốn đĩa** (máy chỉ 40GB). Chạy trên:
   - một **bản staging** cùng cấu hình (khuyến nghị), hoặc
   - prod **ngoài giờ**, rồi **dọn** user/tin test sau (xem phần Dọn dẹp).
2. **Tắt rate limit khi chạy test** — nếu không, login/gửi tin bị chặn 5–60 lần/phút
   và ta đo nhầm rate-limiter thay vì năng lực thật. Chạy backend với:
   ```
   APP_RATELIMIT_ENABLED=false
   ```
3. **File test cố tình nhỏ (~100KB)** để không làm đầy đĩa và để cô lập năng lực
   *xử lý* (metadata + verify) khỏi *băng thông* (băng thông 408 Mbps của bạn là dư).

## Cài k6

```bash
# macOS
brew install k6
# Ubuntu/Debian
sudo gpg -k && sudo apt-get install k6   # hoặc xem https://k6.io/docs/get-started/installation
```

## Ba chế độ (biến `MODE`)

| `MODE` | Mô hình | Trả lời câu hỏi |
|--------|---------|-----------------|
| `steady` (mặc định) | `constant-vus` + think time | "Ở mức N người online, trải nghiệm mượt không?" |
| `stress` | `ramping-arrival-rate` (open-loop) | "**Ngưỡng gãy thật** ở đâu?" |
| `heavy` | vài VU gửi file nặng | "Gửi file 50–200MB đồng thời thì I/O/đĩa chịu nổi không?" |

> **Vì sao cần `stress` riêng?** `steady` là *closed-loop*: mỗi người ảo chờ phản
> hồi xong mới bắn tiếp. Khi server chậm đi, tải **tự giảm** → có thể **giấu điểm
> bão hoà** (đó là lý do 30 và 50 người cho p95 gần như nhau). `stress` ép server
> nhận X request/giây **bất kể** nó có kịp hay không → độ trễ/lỗi bộc lộ trung thực.

## Chạy

**Trên VPS** (cửa sổ 1) — bật giám sát trước (BẮT BUỘC với máy 2GB):
```bash
./scripts/loadtest/monitor-vps.sh 2
```

**Trên máy bạn** (cửa sổ 2) — bắn tải.

### 1) steady — N người online ổn định
```bash
k6 run \
  -e BASE_URL=https://chat.sync.greentomatoes.online \
  -e ADMIN_SECRET=<APP_AUTH_REGISTRATION_SECRET của bạn> \
  -e USERS=40 -e VUS=40 -e DURATION=3m -e THINK=2 \
  scripts/loadtest/load-test.js
```
`USERS=40 THINK=2` ≈ **40 người online**, mỗi người thao tác mỗi ~2–4 giây (giống
người thật, không phải bot spam liên tục).

### 2) stress — tìm ngưỡng gãy thật
```bash
k6 run -e MODE=stress \
  -e BASE_URL=https://chat.sync.greentomatoes.online \
  -e ADMIN_SECRET=<secret> \
  -e START_RATE=10 -e PEAK_RATE=120 -e RAMP=2m -e MAX_VUS=200 \
  scripts/loadtest/load-test.js
```
Ép rate tăng dần 10 → 120 request/giây. Xem `http_req_duration` bắt đầu vọt lên ở
mức bao nhiêu req/s → đó là trần. Nếu tới đỉnh vẫn phẳng, tăng `PEAK_RATE` chạy lại.

### 3) heavy — file nặng
```bash
k6 run -e MODE=heavy \
  -e BASE_URL=https://chat.sync.greentomatoes.online \
  -e ADMIN_SECRET=<secret> \
  -e FILE_MB=50 -e HEAVY_VUS=4 -e USERS=8 -e DURATION=1m \
  scripts/loadtest/load-test.js
```
4 luồng gửi file 50MB liên tục 1 phút. Nhìn `biz_file_flow_ms` (thời gian trọn
luồng) + `mem_avail`/đĩa trên monitor. **Cảnh báo đĩa:** mỗi file nặng gắn vào tin
sẽ **không bị GC tự dọn** — nhớ chạy phần dọn ở cuối (script tự in nhắc).

## Tìm ngưỡng gãy (quan trọng nhất cho câu hỏi "được bao nhiêu người")

Cách A — **stress mode** (khuyến nghị, trung thực nhất): xem mục 2 ở trên.

Cách B — steady, **tăng dần** USERS tới khi hỏng: `30 → 40 → 50 → 60 …`

Ngưỡng gãy = mức mà **một trong các dấu hiệu sau** xuất hiện:
- k6: `http_req_duration p(95)` vọt lên (vd > 1.5–2s) hoặc `http_req_failed` tăng.
- monitor-vps: `mem_avail` tụt gần 0 / `swap_used` tăng dần.
- Container bị OOM-kill: sau test chạy `docker ps -a | grep -i exit` và
  `dmesg | grep -i 'killed process'`.

Số người ngay **trước** khi hỏng chính là sức chứa an toàn của VPS này.

## Đọc kết quả k6

Cuối phần chạy k6 in bảng. Nhìn:
- `http_req_duration ... p(95)` — độ trễ 95%; < 1.5s là mượt.
- `http_req_failed` — tỉ lệ lỗi; muốn < 2%.
- `biz_file_flow_ms` — thời gian trọn luồng gửi file (presign+PUT+gửi tin).
- `biz_send_text / biz_send_file / ...` — số lượt từng loại (kiểm tra tải có thật đa dạng).

Với máy 2GB: **ưu tiên nhìn monitor-vps hơn k6** — máy này gãy vì RAM, biểu hiện là
sập container/độ trễ tăng đột ngột chứ không phải CPU cao.

## Dọn dẹp sau test (nếu chạy trên prod)

Cuối mỗi lần chạy, `teardown()` của k6 **tự in ra đúng lệnh dọn** (kèm nhánh riêng
cho `heavy`) — cứ copy chạy trên VPS. Nội dung tương đương:

```bash
# Xoá user test + tin nhắn + file test. Chạy trên VPS:
cd ~/app-chat && set -a; . ./.env; set +a
docker exec -i app_chat_postgres_prod psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" <<'SQL'
DELETE FROM messages    WHERE sender_id   IN (SELECT id FROM users WHERE username LIKE 'loadtest_u%');
DELETE FROM attachments WHERE uploader_id IN (SELECT id FROM users WHERE username LIKE 'loadtest_u%');
DELETE FROM users       WHERE username LIKE 'loadtest_u%';
SQL
```

- File **nhẹ** (steady/stress) mồ côi → `AttachmentGcJob` tự dọn.
- File **nặng** (heavy) đã gắn vào tin → **không** bị GC dọn, phải xoá tay qua `mc`
  (lệnh cụ thể `teardown()` in ra khi chạy `MODE=heavy`).

> **Vì sao teardown không tự xoá user?** Backend không có API xoá cứng user theo
> username (chỉ soft-deactivate — gọi vào sẽ đổi mật khẩu và **làm hỏng lần chạy
> sau**). k6 cũng không nối thẳng Postgres/MinIO được. Nên teardown chỉ **in nhắc**,
> việc dọn thật chạy bằng lệnh trên VPS.

## Lưu ý diễn giải

- Kết quả **chỉ đúng cho đúng VPS + đúng thời điểm** đo. Đổi phần cứng → đo lại.
- Test này đo đường REST + storage (nơi tốn tài nguyên). **WebSocket giữ kết nối
  (Centrifugo) CHƯA được mô phỏng** — script chỉ xin token 1 lần, không mở kết nối
  sống. Ở 30–50 người, keep-alive rất nhẹ nên không phải nút thắt. Nếu cần đo quy
  mô lớn (500–1000 người), hàng nghìn TCP sống mới ngốn RAM đáng kể → khi đó bổ
  sung một scenario dùng `k6/ws` để mỗi VU giữ một kết nối mở suốt bài test.
