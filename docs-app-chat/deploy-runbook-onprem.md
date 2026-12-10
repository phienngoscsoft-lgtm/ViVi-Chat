# Runbook: đóng gói & triển khai on-premise (máy chủ 2GB)

Quy trình đầy đủ từ máy lập trình tới máy chủ khách hàng, viết cho kịch bản **VPS 2GB
RAM / 2 nhân CPU, dưới 20 người dùng, có gọi thoại/video**.

Tổng thời gian: **30–50 phút** đóng gói (phần lớn là chờ Docker build) + **10–20 phút**
cài trên VPS (phần lớn là chờ upload).

Tài liệu nền: [deployment.md](deployment.md) mục 7 và 10 (ngân sách tài nguyên),
[on-premise-license.md](on-premise-license.md) (cơ chế bản quyền).

---

## Giai đoạn A — Kiểm tra trước khi bắt đầu

### A1. Công cụ trên máy build

```bash
docker --version && flutter --version | head -1 && java -version 2>&1 | head -1 && mvn -v | head -1 && python3 --version
```

Cần: Docker (đang chạy), Flutter 3.11+, JDK 17, Maven 3.9+, python3. Máy build phải có
**Internet** (script `docker pull` 7 image nền) và **≥ 15GB đĩa trống**.

### A2. Kiến trúc CPU của máy chủ khách — kiểm tra TRƯỚC KHI BUILD

Script build image với `--platform linux/amd64`. Chạy trên VPS ARM là container không
khởi động nổi, và chỉ phát hiện được sau khi đã upload xong vài GB.

```bash
ssh user@ip-vps 'uname -m'
```

- `x86_64` → đúng, đi tiếp.
- `aarch64` → phải sửa `--platform linux/arm64` ở mọi lệnh `docker build`/`docker pull`
  trong [scripts/package-on-premise.sh](../scripts/package-on-premise.sh) trước khi đóng gói.

> **Máy build là Apple Silicon (arm64):** mọi `docker build --platform linux/amd64` chạy
> qua giả lập, chậm gấp 3–5 lần. Bước build backend một mình có thể mất 15–25 phút. Bật
> **Rosetta for x86/amd64 emulation** trong Docker Desktop → Settings → General để rút
> ngắn đáng kể.

### A3. DNS của khách

Domain phải trỏ về IP VPS **trước khi cài**, nếu không bước cấp chứng chỉ Let's Encrypt
sẽ thất bại (khách vẫn dùng được với chứng chỉ tự ký, nhưng trình duyệt báo đỏ).

```bash
dig +short chat.congtyabc.vn
```

---

## Giai đoạn B — Chuẩn bị nội dung bộ cài

### B1. Dọn license cũ

`license.key` ở thư mục gốc repo hiện là license **"Local Test", hết hạn 2026-09-07**.
Script tái sử dụng file này nếu thấy nó tồn tại — giao nhầm cho khách là hệ thống khoá
sau vài tuần với tên khách hàng sai.

```bash
mv license.key license.key.localtest.bak
```

### B2. Sinh license cho khách

```bash
python3 scripts/generate_license.py --customer "CongTyABC" --days 365 --max-users 20
```

- `--days 30` cho bản dùng thử, `--days 365` cho bản đã ký hợp đồng.
- `--max-users 20` — nhớ tài khoản `admin` **cũng chiếm một chỗ**, nên 20 nghĩa là admin
  + 19 nhân viên.
- **Không dùng `--hwid`** với triển khai Docker: MAC trong container là địa chỉ ảo, đổi
  mỗi lần tạo lại network, sẽ tự làm hỏng bản cài của khách.

Kiểm tra lại nội dung vừa sinh:

```bash
python3 -c "import base64,json;print(json.loads(base64.b64decode(open('license.key').read().split('.')[0]+'==')))"
```

### B3. Push notification (Firebase)

`firebase-service-account.json` ở thư mục gốc hiện là file rỗng `{}` → push chạy **Mock
Mode**: app vẫn nhắn tin bình thường nhưng **không có thông báo đẩy khi tắt app**, và
**không có chuông cuộc gọi đến khi máy khoá màn hình**.

Khách cần push thì đặt file key thật của project Firebase vào đúng đường dẫn đó trước
khi đóng gói. Không cần thì bỏ qua — script tự tạo file rỗng.

### B4. Tab GIF (KLIPY) — tuỳ chọn

`KLIPY_API_KEY` để trống trong `.env` → backend trả `/api/gifs/config` `{"enabled":
false}` và client **ẩn hẳn tab GIF**. Bản cài mặc định là như vậy: người dùng sẽ báo
"không có tính năng gửi GIF" dù mã nguồn đã có.

Muốn bật, sau khi cài xong sửa `.env` trên VPS rồi khởi động lại backend:

```bash
cd /opt/app-chat && nano .env   # điền KLIPY_API_KEY=... (lấy ở https://partner.klipy.com)
docker compose up -d backend
```

Điều kiện: VPS phải ra được Internet tới `api.klipy.com` — backend gọi thay client vì
key nằm trong đường dẫn URL. Máy chủ đóng hoàn toàn với Internet thì không dùng được
tính năng này.

---

## Giai đoạn C — Đóng gói

```bash
./scripts/package-on-premise.sh --domain chat.congtyabc.vn --customer "CongTyABC" --target-ram 2 --target-cpu 2 --max-users 20
```

`--target-ram 2 --target-cpu 2` chốt sẵn ngân sách cho máy 2GB ngay trong bộ cài
(`RESOURCE_PROFILE_LOCKED=1`), thay vì để `install.sh` tự dò. Hai tham số này **phải đi
cùng nhau**.

> ⚠️ Chốt nhầm máy đích là lỗi im lặng nhất của bộ cài: hồ sơ 2GB trên máy 15GB vẫn cài
> trót lọt, chỉ biểu hiện thành "không gửi được file quá 25MB" và lịch sử chat chậm dần.
> Đóng gói sai thì không cần đóng lại — cài với `RECOMPUTE_RESOURCES=1 ./install.sh` để
> bỏ hồ sơ chốt và tính lại theo máy thật. Từ bản này `install.sh` cũng tự cảnh báo khi
> máy thật to gấp đôi trở lên so với hồ sơ đã chốt.

Script chạy 9 bước, theo dõi để bắt lỗi sớm:

| Bước | Việc | Thời gian |
|---|---|---|
| 1–2 | Build Flutter Web theo domain khách → `frontend-dist/` | 2–4 phút |
| 3 | `mvn package` backend | 2–3 phút |
| 4 | Build 2 Docker image (backend, sticker-seed) | **15–25 phút** trên Apple Silicon |
| 5 | `docker pull` + `docker save` 7 image nền | 5–10 phút |
| 6 | Chép cấu hình, thay domain vào 4 file, chốt ngân sách RAM/CPU | vài giây |
| 7–8 | Sinh `install.sh` và `README_DEPLOY.md` | vài giây |
| 9 | Gộp thành một file `.run` tự giải nén | 3–5 phút |

Ba chốt an toàn script tự kiểm — nếu dừng ở đây thì **đừng bỏ qua**:

- Còn sót domain mặc định trong bộ cài → dừng.
- Phát hiện `license_private.key` lọt vào bộ cài → dừng (khoá ký không bao giờ được giao đi).
- Không có `license.key` → cảnh báo đỏ.

Kết quả:

```
dist/app-chat-CongTyABC-<ngày>.run     ~1.5–2.5 GB
```

---

## Giai đoạn D — Thử tại chỗ trước khi giao (khuyến nghị mạnh)

Rẻ hơn nhiều so với phát hiện lỗi lúc đang ngồi ở văn phòng khách:

```bash
./scripts/local-test-onprem.sh          # dựng stack production ngay trên máy dev
./scripts/local-test-onprem.sh --down   # dọn sạch, gồm cả volume dữ liệu
```

Chạy trên project Docker riêng nên không đụng tới stack dev đang chạy.

---

## Giai đoạn E — Chuẩn bị máy chủ khách

### E1. Cài Docker (nếu chưa có)

```bash
curl -fsSL https://get.docker.com | sudo sh
```

Kiểm tra có Compose v2 — script yêu cầu `docker compose` (hai từ, không phải
`docker-compose`):

```bash
docker compose version
```

### E2. Mở firewall

```bash
sudo ufw allow 80/tcp && sudo ufw allow 443/tcp && sudo ufw allow 7881/tcp && sudo ufw allow 7882/udp && sudo ufw allow 3478/udp
```

Ba cổng sau là media của LiveKit. Thiếu chúng thì cuộc gọi kết nối được nhưng **không
ai nghe thấy ai** — lỗi khó đoán nhất trong toàn bộ quy trình này.

Nhà cung cấp VPS thường có thêm một lớp firewall riêng ở trang quản trị (Security
Group). Mở cả ở đó.

### E3. Kiểm tra dung lượng

```bash
df -h /
```

Dưới 25GB trống thì `install.sh` dừng hẳn. Với 20 người dùng, 50GB đủ dùng khoảng 2 năm.

---

## Giai đoạn F — Copy file lên VPS

Dùng `rsync` chứ không phải `scp`: file 2GB qua mạng Việt Nam đứt giữa chừng là chuyện
thường, `rsync` chạy lại là tiếp tục từ chỗ dở.

```bash
rsync -avz --progress --partial dist/app-chat-CongTyABC-*.run user@ip-vps:~/
```

Mạng chập chờn thì bọc trong vòng lặp cho nó tự thử lại:

```bash
until rsync -avz --progress --partial dist/app-chat-CongTyABC-*.run user@ip-vps:~/; do echo "đứt, thử lại sau 10s..."; sleep 10; done
```

Kiểm tra file sang tới nơi còn nguyên vẹn (hai số phải giống nhau):

```bash
shasum -a 256 dist/app-chat-CongTyABC-*.run
ssh user@ip-vps 'sha256sum ~/app-chat-CongTyABC-*.run'
```

---

## Giai đoạn G — Cài đặt

```bash
ssh user@ip-vps
chmod +x app-chat-CongTyABC-*.run
sudo ./app-chat-CongTyABC-*.run
```

Mặc định cài vào `/opt/app-chat`. Muốn chỗ khác: truyền đường dẫn làm tham số. Muốn xem
trước nội dung mà chưa cài: thêm `--extract-only`.

`install.sh` chạy tự động và làm 8 việc:

1. Kiểm tra Docker + Compose v2.
2. Kiểm tra có `license.key` (thiếu là dừng — nếu để Docker tự tạo thư mục trùng tên thì
   backend crash-loop với lỗi rất khó hiểu).
3. Kiểm tra dung lượng đĩa.
4. **Tạo swap 2GB** tại `/swapfile` + `vm.swappiness=10` (máy dưới 3GB RAM). Bỏ qua bằng
   `sudo SKIP_SWAP_SETUP=1 ./app-chat-*.run` nếu bạn tự lo swap.
5. Sinh `.env` với secret ngẫu nhiên cho 10 khoá + mật khẩu `admin`.
6. Áp ngân sách RAM/CPU (đã chốt sẵn hồ sơ 2GB lúc đóng gói).
7. Tạo chứng chỉ **tự ký** để nginx không chết ngay.
8. `docker load` 9 image offline rồi khởi chạy — **chia hai đợt** trên máy nhỏ: hạ tầng
   trước, chờ healthy, rồi tới ứng dụng.

### ⚠️ Ghi lại mật khẩu admin ngay

Dòng cuối màn hình in ra tài khoản `admin` kèm mật khẩu ngẫu nhiên. **Chỉ hiện một lần.**
Nếu lỡ mất, nó vẫn nằm trong `/opt/app-chat/.env` ở biến `APP_ADMIN_PASSWORD`.

---

## Giai đoạn H — Sau khi cài

### H1. Chứng chỉ HTTPS thật

Nginx đang chiếm cổng 80, mà `certbot --standalone` cũng cần cổng 80 → **phải dừng nginx
trước**, nếu không certbot báo "Address already in use":

```bash
cd /opt/app-chat
docker compose stop nginx
sudo certbot certonly --standalone -d chat.congtyabc.vn
docker compose start nginx
```

Chứng chỉ nằm ở `/etc/letsencrypt/live/<domain>/`, đúng chỗ nginx đang mount sẵn.

**Gia hạn thì không phải làm gì** — `install.sh` đã đặt sẵn hai hook và ghim lịch kiểm
về đêm:

| Thứ | Chỗ | Việc |
|---|---|---|
| `app-chat-stop-nginx.sh` | `/etc/letsencrypt/renewal-hooks/pre/` | nhường cổng 80 cho certbot |
| `app-chat-start-nginx.sh` | `/etc/letsencrypt/renewal-hooks/post/` | bật lại nginx, đồng thời nạp cert mới |
| `app-chat-schedule.conf` | `/etc/systemd/system/certbot.timer.d/` | ghim `certbot.timer` về ~03:00 |

Hook chỉ chạy khi chứng chỉ còn dưới 30 ngày, nên khoảng 60 ngày mới có một lần nginx
dừng ~15 giây lúc rạng sáng. Cuộc gọi đang diễn ra không rớt (media LiveKit đi thẳng qua
`7881/7882/3478`).

> **Đừng đặt thêm cron `certbot renew`.** Timer đã lo việc này; cron chồng lên chỉ làm
> nginx dừng/bật thừa và khó lần khi có sự cố.

Xác nhận cơ chế đang sống:

```bash
sudo certbot certificates
```

```bash
systemctl list-timers certbot.timer
```

Diễn tập không cấp cert thật (lưu ý: **cũng chạy hook**, nginx dừng vài giây — làm ngoài
giờ):

```bash
sudo certbot renew --dry-run
```

Máy không dùng systemd (không có `certbot.timer`) thì `install.sh` sẽ báo ở cuối màn hình
và bạn tự đặt cron — hook vẫn tự lo phần dừng/bật nginx:

```
0 3 * * * certbot renew --quiet
```

### H2. Kiểm tra hệ thống

```bash
cd /opt/app-chat
docker compose ps                        # 7 service Up, 2 job Exited (0) là đúng
docker compose logs backend | grep -i license   # xem hạn dùng
curl -sk https://chat.congtyabc.vn/api/health   # "status":"UP"
docker stats --no-stream                 # RAM thực tế so với trần
```

`minio-init` và `sticker-seed` hiện `Exited (0)` là **bình thường** — chúng chạy một lần
rồi thoát.

Về sau, mỗi khi cần biết hệ thống có ổn không thì chỉ cần một lệnh — một màn hình, mỗi
dòng một câu hỏi (✓ ổn, ! nên để ý, ✗ phải xử lý), kết luận ở dòng cuối:

```bash
cd /opt/app-chat && sudo ./scripts/health-summary.sh
```

### H3. Tạo tài khoản người dùng

Mở `https://chat.congtyabc.vn`, đăng nhập bằng `admin` + mật khẩu vừa ghi, vào **Quản lý
nhân viên** để tạo tài khoản cho từng người.

### H4. Sao lưu — một lệnh, chạy một lần

```bash
cd /opt/app-chat && sudo ./scripts/setup-backup.sh
```

Lệnh này làm hết mọi thứ trước đây phải gõ tay: cài `rsync` và `age`, dò tên container
và mạng Docker rồi ghi vào `.env`, đặt sáu dòng cron, chạy thử một lần sao lưu, diễn tập
khôi phục ngay để chứng minh bản vừa tạo dùng được, và in bảng **kiểm tra bảo vệ dữ liệu**.
Chạy lại lúc nào cũng an toàn — nó không ghi đè giá trị bạn đã tự đặt.

**Bản sao lưu được mã hoá** (từ feature 048). Ở bản cài mới, lệnh trên dừng lại để tạo
**khoá sao lưu** — cần **người giữ khoá** có mặt đặt mật khẩu, rồi chép file
`backup-key-<key-id>.age` ra ít nhất hai nơi ngoài máy chủ. Máy chủ chỉ giữ phần khoá dùng để
mã hoá: kẻ lấy được thư mục sao lưu, NAS, thậm chí chiếm được máy chủ, cũng không đọc được
bản cũ. Bản cài nâng cấp được nhắc chạy `sudo ./scripts/backup-key.sh init`. Quy trình giữ
khoá, thay khoá, khi người giữ khoá nghỉ việc, mã hoá ổ đĩa và kho tệp:
[data-protection-ops.md](data-protection-ops.md).

Nên khai báo luôn nơi cất bản sao và nơi nhận cảnh báo:

```bash
sudo ./scripts/setup-backup.sh --retention 3 --rsync-dest user@nas:/volume1/app-chat/ --webhook https://...
```

| Cờ | Ý nghĩa |
|---|---|
| `--retention N` | Giữ backup N ngày. Ổ dưới 100GB nên đặt 3. |
| `--rsync-dest` | Đẩy sang máy/NAS khác. **Không đặt là backup nằm cùng ổ với dữ liệu gốc.** |
| `--webhook` | Webhook nhận mọi cảnh báo (đĩa đầy, Postgres xuống sức, dịch vụ sập). Muốn nhận qua **email** thì điền `.env` — xem ngay dưới bảng. Không đặt kênh nào thì cảnh báo chỉ nằm trong file log, nghĩa là không ai nhận được. |
| `--bundle` | Mỗi lần sao lưu gói thêm một file `full_<ts>.tar` mang đi được. |

**Nhận cảnh báo qua email:** điền bốn dòng trong `.env` rồi chạy lại `setup-backup.sh` (nó
tự gửi một tin thử), hoặc gửi thử bằng tay với `./scripts/send-alert.sh "Thử cảnh báo"`:

```
ALERT_EMAIL_TO=quantri@congty.vn,kythuat@congty.vn
ALERT_SMTP_URL=smtps://smtp.gmail.com:465
ALERT_SMTP_USER=canhbao@gmail.com
ALERT_SMTP_PASSWORD=<mật khẩu ứng dụng>
```

Với Gmail, `ALERT_SMTP_PASSWORD` là **mật khẩu ứng dụng** (16 ký tự viết liền, tạo tại
myaccount.google.com/apppasswords sau khi bật xác minh 2 bước), không phải mật khẩu đăng
nhập. Mọi script cảnh báo gửi qua `scripts/send-alert.sh`, nên email và webhook luôn nhận
cùng một bộ tin.

Lịch được đặt: sao lưu 03:00 hằng ngày, cảnh báo đĩa 07:00, sức khoẻ Postgres 07:30,
bản tóm tắt tình trạng 07:45, diễn tập khôi phục 04:00 mùng 1 hằng tháng, và cảnh báo
dịch vụ sập **mỗi phút**. Giờ là giờ của khách theo `BACKUP_SCHEDULE_TZ` trong `.env`
(mặc định `Asia/Ho_Chi_Minh`), script tự đổi sang giờ máy chủ — VPS để UTC thì
`crontab -l` hiện `0 20 * * *` cho bản sao lưu 03:00. Mỗi lịch ghi vào một file
`/var/log/chat-*.log` riêng (backup, disk, pg-health, uptime, health-summary,
restore-drill) — cảnh báo gửi lỗi thì lý do nằm ở đó.

Bản tóm tắt 07:45 (`health-summary.sh --send`) gửi qua email / webhook đúng nội dung của
lệnh ở mục H2, kết luận nằm ngay ở tiêu đề thư. Nó gửi **cả khi mọi thứ ổn**: tin "Hệ thống ổn" đều
đặn là bằng chứng máy còn sống, nên sáng nào không thấy tin thì chính cái máy hoặc mạng
của nó đã có chuyện.

Cảnh báo sập (`check-uptime.sh`) thử backend qua cổng quản trị, thử đúng đường người
dùng đi qua nginx, và xem có container nào vừa tự khởi động lại (kèm lý do nếu là hết bộ
nhớ). Nó đếm theo **đợt hỏng**: đợt mở ở lần hỏng đầu và chỉ khép khi đã ổn 5 phút liền,
nên dịch vụ chập chờn — chết, Docker dựng lại, chết tiếp — vẫn bị báo chứ không được "tha"
mỗi lần kịp sống lại. Nó chỉ lên tiếng ba lần: khi đợt hỏng tích đủ 3 lần hỏng, nhắc lại
mỗi 30 phút chừng nào đợt còn mở, và khi đã khôi phục — nên `/var/log/chat-uptime.log`
chính là nhật ký sự cố. Thư báo ghi rõ "hỏng liên tục" hay "chập chờn". Thử ngay sau khi
cài để chắc các phép thử đều qua:

```bash
sudo ./scripts/check-uptime.sh -v
```

Đĩa đầy là kiểu hỏng tệ nhất của stack này — Postgres ngừng ghi và có thể không khởi
động lại được — nên biết trước ở mức 70% đáng giá hơn mọi thứ khác trong mục này.

**Backup MinIO là snapshot tăng dần**: `backups/minioenc_live/` (bản mã hoá; bản dạng rõ cũ
là `minio_live/`) là bản mirror hiện hành, mỗi `backups/minioenc_<timestamp>/` là một điểm
khôi phục dựng bằng hard-link nên file không đổi **không tốn thêm byte nào** — mỗi tệp được
mã hoá riêng nên lợi ích này giữ nguyên. Ở chế độ mã hoá chỉ thành phần đã mã hoá được đồng
bộ ra ngoài. Nếu tự đồng bộ ra máy khác bằng rsync thì bắt buộc có cờ `-H`.

#### Canh từ bên ngoài

Mọi cảnh báo ở trên chạy **trên chính máy nó canh**: máy mất nguồn, mất mạng, cron ngừng,
hay hộp thư gửi cảnh báo bị khoá thì không còn ai báo — chỉ còn dấu hiệu là sáng hôm sau
không thấy bản tóm tắt. Hai dịch vụ miễn phí đặt ở ngoài phủ chỗ đó; mất chừng 10 phút.

**1. Người dùng có vào được app không** — [UptimeRobot](https://uptimerobot.com):

- Tạo monitor loại **Keyword**, URL `https://<domain>/api/health`, từ khoá `"status":"UP"`,
  báo khi từ khoá **không** xuất hiện, kiểm 5 phút một lần.
- Phải là loại Keyword chứ không phải HTTP thường: `/api/health` trả mã 200 cả khi cơ sở
  dữ liệu hay máy chủ realtime hỏng (trạng thái `DEGRADED`), chỉ xem mã thì không bao giờ báo.
- Phép thử này đi qua DNS, firewall và chứng chỉ thật — những thứ các phép thử qua
  `127.0.0.1` trên máy không thấy được.
- Nơi nhận: cài app UptimeRobot trên điện thoại để có thông báo đẩy; email lúc 2 giờ sáng
  thường không ai đọc.

**2. Người canh còn sống không** — heartbeat, ví dụ [healthchecks.io](https://healthchecks.io):

- Tạo một check với chu kỳ **1 phút**, thời gian ân hạn **5 phút**, rồi chép địa chỉ ping
  (`https://hc-ping.com/<mã>`) vào `.env`:
  ```
  UPTIME_HEARTBEAT_URL=https://hc-ping.com/<mã>
  ```
- Không cần khởi động lại gì — `check-uptime.sh` đọc `.env` ở mỗi lần chạy và gọi địa chỉ
  này **mỗi phút, kể cả khi dịch vụ đang hỏng** (báo dịch vụ hỏng là việc của mục 1).
  Quá 5 phút không thấy gọi thì healthchecks.io báo: máy chết, cron bị xoá hay chính script
  dừng vì cấu hình sai đều ra cùng một dấu hiệu.
- Chạy `sudo ./scripts/check-uptime.sh -v` một lần rồi xem healthchecks.io chuyển sang "up".
- Địa chỉ ping là bí mật — ai có nó cũng giả được tín hiệu "còn sống". Chỉ để trong `.env`.

### H4b. Khôi phục

Cùng một script lo cả kiểm tra lẫn khôi phục thật:

```bash
cd /opt/app-chat && sudo ./scripts/restore-prod.sh
```

Chạy không cờ là **diễn tập**: nạp dump vào database tạm, khôi phục kho tệp vào bucket
tạm, đối chiếu số liệu với bản đang chạy, kiểm gói cấu hình có đủ `.env` + `license.key`,
rồi tự dọn sạch. Không chạm dữ liệu thật, an toàn để chạy trên máy đang phục vụ. Kết
luận cuối là `DÙNG ĐƯỢC` hoặc `CÓ VẤN ĐỀ`.

Xem có những bản nào: `sudo ./scripts/restore-prod.sh --list` (cột mã hoá + key-id).

**Bản mã hoá**: máy chủ không có khoá giải mã, nên chạy không cờ chỉ **kiểm toàn vẹn** (băm
lại mọi file theo manifest — cũng là việc cron làm mỗi tháng). Diễn tập đầy đủ cần người giữ
khoá mang file khoá tới:

```bash
sudo ./scripts/restore-prod.sh --key /media/usb/backup-key-3f9a1c0b7d2e.age
```

Mã thoát `2` = khoá không mở được bản này, `3` = bản bị sửa/hỏng — cả hai đều dừng trước khi
đụng vào dữ liệu nào.

Khi có sự cố thật, chỉ vào bản muốn về và thêm `--apply`:

```bash
sudo ./scripts/restore-prod.sh backups/full_20260823-020000.tar --apply --key <file khoá>
```

(`--key` chỉ cần cho bản mã hoá; bản dạng rõ cũ khôi phục như trước.)

Script bắt gõ đúng chữ `KHOI PHUC`, tự chụp `pre-restore_<ts>.sql.gz` của dữ liệu hiện
tại trước khi xoá, dừng backend trong lúc ghi rồi bật lại.

**Dựng lại trên máy mới hoàn toàn.** Đây là lý do tồn tại của cờ `--bundle`: file
`full_<ts>.tar` chứa cả dump, kho tệp lẫn cấu hình, nên script đọc được `POSTGRES_DB`,
`MINIO_BUCKET`… từ bên trong chính nó — máy đích chưa có `.env` vẫn chạy được. Cài
Docker, bung bộ cài, `docker compose up -d` rồi:

```bash
sudo ./scripts/restore-prod.sh /duong/dan/full_20260823-020000.tar --apply --with-config --key <file khoá>
```

`--with-config` ghi luôn `.env` và `license.key` từ backup ra thư mục hiện tại. **Chỉ
dùng khi dựng máy mới** — trên máy đang chạy, ghi đè cấu hình là cách biến một sự cố dữ
liệu thành sự cố toàn hệ thống.

### H5. Kiểm tra lại sau 2–3 ngày chạy thật

Đây là bước hay bị bỏ qua, và là bước duy nhất cho biết ngân sách 2GB có thật sự đủ:

```bash
for c in backend postgres livekit minio centrifugo redis nginx; do docker inspect app_chat_${c}_prod --format "$c OOMKilled={{.State.OOMKilled}} restarts={{.RestartCount}}"; done
free -h
```

`OOMKilled=true` hoặc `restarts` tăng dần → container đó thiếu RAM. Nâng `MEM_*` của nó
trong `.env` và hạ của service khác cho tổng không đổi, rồi `docker compose up -d`.

---

## Giai đoạn I — Về sau

### Gia hạn license

```bash
# Trên máy build:
python3 scripts/generate_license.py --customer "CongTyABC" --days 365 --max-users 20
scp license.key user@ip-vps:/tmp/

# Trên VPS:
sudo cp /tmp/license.key /opt/app-chat/license.key
cd /opt/app-chat && docker compose restart backend
```

Khách có **7 ngày cảnh báo** trước hạn và **7 ngày ân hạn** sau hạn, nên không cần canh
đúng ngày.

### Cập nhật phiên bản mới

Đóng gói lại (giai đoạn C) rồi chạy `.run` mới trên VPS. `install.sh` **không ghi đè
`.env` đang dùng**, nên secret và mật khẩu admin giữ nguyên; dữ liệu nằm trong Docker
volume nên cũng an toàn.

Biến môi trường của tính năng mới được **bổ sung tự động** vào `.env` với giá trị mặc
định, và `install.sh` in ra danh sách vừa thêm — đọc danh sách đó, biến để trống nghĩa
là tính năng tương ứng đang tắt. Hai ngoại lệ không tự điền: ngân sách RAM/CPU (tính
theo máy thật, không chép từ mẫu) và secret (chỉ báo tên biến còn thiếu để bạn tự sinh).

> ⚠️ **Không bao giờ chạy `docker compose down -v`** — cờ `-v` xoá sạch mọi volume, tức
> toàn bộ tin nhắn và tệp đính kèm.

---

## Sự cố thường gặp

| Triệu chứng | Nguyên nhân & cách xử lý |
|---|---|
| Cuộc gọi kết nối nhưng không nghe thấy gì | Chưa mở 7881/tcp, 7882/udp, 3478/udp — kiểm tra cả firewall của nhà cung cấp VPS |
| `certbot` báo "Address already in use" | Nginx đang giữ cổng 80 → `docker compose stop nginx` trước (xem H1) |
| Backend restart liên tục | `docker compose logs backend`. Hay gặp: thiếu `license.key`, hoặc OOM (xem H5) |
| Trình duyệt báo chứng chỉ không an toàn | Vẫn đang dùng chứng chỉ tự ký → làm bước H1 |
| Container `Exited (0)` | Nếu là `minio-init` / `sticker-seed` thì đúng, chúng chạy một lần rồi thoát |
| Không gửi được file lớn | Hồ sơ 2GB giới hạn 25MB. Đây là ràng buộc heap, không nâng bằng `.env` được — xem [deployment.md](deployment.md) mục 7 |
| Hệ thống chậm dần theo thời gian | `df -h /` — đĩa đầy. Hạ `APP_STORAGE_MAX_*` trong `.env` |
| Log backend có `messages_default đang giữ … tin`, hoặc `pg-health.sh` báo NGUY CẤP cùng nội dung | Một tháng không được tạo phân vùng kịp. Xử lý theo mục ngay dưới |
| Backend không khởi động, log Flyway có `V70:`, `V75:` hoặc `V77:` | Migration cố ý dừng vì dữ liệu cũ không hợp lệ, **chưa đổi gì**. Thông báo nêu đích danh giá trị. V70: username trùng khi bỏ qua hoa thường → đổi tên một tài khoản. V75: còn dữ liệu tính năng "tin nhắn người lạ" → xem rồi tự xoá. V77: cột có giá trị ngoài danh sách cho phép → sửa về giá trị hợp lệ. Sửa xong khởi động lại backend |

### Tin nhắn rơi vào `messages_default`

Bảng tin nhắn chia theo tháng. Backend tạo trước phân vùng cho tháng hiện tại và 3 tháng tới, mỗi lần khởi động và lúc 01:00 hằng ngày. Nếu backend không chạy suốt khoảng đó, tin của tháng thiếu phân vùng rơi vào `messages_default`. Người dùng không thấy gì bất thường, nhưng từ lúc đó Postgres **từ chối** tạo phân vùng cho tháng ấy, và tin cứ tiếp tục dồn vào default.

Cách dời tin ra. Làm lúc vắng người dùng, vì các lệnh dưới khoá bảng tin nhắn trong lúc chạy. Lặp lại cho từng tháng nằm trong khoảng `created_at` mà log báo; ví dụ dưới là tháng 01/2028:

```sql
-- docker exec -it app_chat_postgres_prod psql -U <POSTGRES_USER> -d <POSTGRES_DB>
BEGIN;
ALTER TABLE messages DETACH PARTITION messages_default;
CREATE TABLE messages_y2028m01 PARTITION OF messages
    FOR VALUES FROM ('2028-01-01 00:00:00+00') TO ('2028-02-01 00:00:00+00');
INSERT INTO messages SELECT * FROM messages_default
    WHERE created_at >= '2028-01-01 00:00:00+00' AND created_at < '2028-02-01 00:00:00+00';
DELETE FROM messages_default
    WHERE created_at >= '2028-01-01 00:00:00+00' AND created_at < '2028-02-01 00:00:00+00';
ALTER TABLE messages ATTACH PARTITION messages_default DEFAULT;
-- Cùng ngưỡng autovacuum mà backend đặt cho phân vùng nó tự tạo (MessagePartitionScheduler)
ALTER TABLE messages_y2028m01 SET (autovacuum_analyze_scale_factor = 0.02, autovacuum_analyze_threshold = 1000,
    autovacuum_vacuum_insert_scale_factor = 0.05, autovacuum_vacuum_insert_threshold = 1000);
COMMIT;
ANALYZE messages_y2028m01;
```

Xong thì `SELECT count(*) FROM messages_default;` phải ra 0. Sau đó khởi động lại backend để nó tạo nốt các tháng tới.
