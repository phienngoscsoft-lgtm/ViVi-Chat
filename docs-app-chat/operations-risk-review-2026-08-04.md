# Rà soát rủi ro VẬN HÀNH — app-chat

- **Ngày rà soát:** 2026-08-04
- **Phạm vi:** những gì có thể hỏng **sau khi hệ thống đã chạy thật** — hạ tầng, triển khai,
  sao lưu, chứng chỉ, đóng gói on-premise, quan sát, phụ thuộc ngoài.
- **Phân biệt với 2 báo cáo trước:** [architecture-review-2026-07-07](architecture-review-2026-07-07.md)
  và [system-health-review-2026-07-31](system-health-review-2026-07-31.md) soi **code và hiệu năng**.
  Báo cáo này soi **vận hành** — đúng phần mục 9 của báo cáo 07-31 tự nhận là chưa đánh giá.
- **Phương pháp:** đọc `docker-compose.prod.yml`, `nginx.conf`, `application.yml`, script đóng gói
  và sao lưu, workflow CI, đối chiếu với code. **Chưa có quyền truy cập production** nên không có
  số liệu vận hành thật (dung lượng đĩa, uptime, log).

---

## 0. Tóm tắt điều hành

Hệ thống có nhiều thứ **làm rất đúng** ở tầng ứng dụng: outbox có retry + dead-letter, circuit
breaker cho Centrifugo, license có ân hạn và cảnh báo trước 7 ngày, dọn attachment theo tham chiếu,
frontend xử lý được trường hợp Centrifugo mất recovery. Đó là những chỗ khó, và chúng đã được làm.

Rủi ro tập trung ở **tầng ngoài code** — thứ chưa ai sở hữu:

1. **Chứng chỉ TLS sẽ hết hạn và không ai được báo trước.** Cách cấp chứng chỉ trong tài liệu
   xung đột trực tiếp với cách nginx chạy, và nginx không bao giờ nạp lại chứng chỉ mới. Đây là
   sự cố **sẽ xảy ra theo lịch**, không phải "nếu".
2. **Khoá riêng Firebase đang được đóng gói vào bản giao khách on-premise.** Không phải rò rỉ qua
   git (chỗ đó đã chặn) mà qua đường build.
3. **Không ai thu thập metric và không có cảnh báo nào.** Actuator đã bật nhưng không có scraper —
   nghĩa là mọi rủi ro còn lại trong danh sách này đều **im lặng** cho tới khi người dùng phàn nàn.

### Bảng tổng hợp

| Mã | Mức | Vấn đề | Khi nào phát tác |
|----|-----|--------|------------------|
| OPS-01 | 🔴 | Chứng chỉ TLS hết hạn — cách renew xung đột với nginx, không có reload | ~90 ngày/lần, theo lịch |
| OPS-02 | 🔴 | Khoá riêng Firebase nướng vào JAR → giao cho mọi khách on-premise | Đã phát tán rồi |
| OPS-03 | 🟠 | CI chỉ chạy khi bấm tay (`workflow_dispatch`) — CI-01 chưa thực sự đóng | Ngay bây giờ |
| OPS-04 | 🟠 | Log Docker không giới hạn → đầy đĩa VPS → Postgres dừng ghi | Vài tháng |
| OPS-05 | 🟠 | Sao lưu: chưa thử khôi phục, để cùng đĩa, 14 bản full MinIO | Khi có sự cố |
| OPS-06 | 🟠 | Metric có nhưng không ai thu thập, không cảnh báo | Ngay bây giờ |
| OPS-07 | 🟠 | Không giới hạn tài nguyên container; JVM xin tới 75% RAM toàn máy | Lúc tải cao |
| OPS-08 | 🟠 | SPOF một VPS; mỗi lần deploy là downtime + build Maven trên prod | Mỗi lần deploy |
| OPS-09 | 🟡 | `baseline-on-migrate: true` + image tag `latest` — bẫy khi cài lại/khôi phục | Khi restore |
| OPS-10 | 🟡 | Lệch phiên bản client ↔ server, không có cơ chế buộc nâng cấp | Mỗi lần đổi API |
| OPS-11 | 🟡 | Tăng trưởng dữ liệu không có chiến lược lưu trữ dài hạn | 1–2 năm |
| OPS-12 | 🟡 | 18 job `@Scheduled` + rate limiter in-memory giả định đúng 1 instance | Khi scale/HA |
| OPS-13 | 🟡 | Chưa kiểm thử hành vi khi MinIO/LiveKit/Firebase chết | Khi phụ thuộc chết |
| OPS-14 | 🟡 | Xoay secret là sự kiện gây gián đoạn, chưa có quy trình | Khi cần xoay |
| OPS-15 | ⚪ | Service worker / cache web có thể ghim người dùng ở bản cũ | Mỗi lần deploy web |
| OPS-16 | ⚪ | Postgres chạy cấu hình mặc định, chưa tuning cho ~300 user | Khi tải tăng |

---

## 1. 🔴 OPS-01 · Chứng chỉ TLS sẽ hết hạn — và cách renew hiện tại không chạy được

**Đây là rủi ro nghiêm trọng nhất vì nó có ngày phát tác xác định.**

### Bằng chứng

1. [`deployment.md:154`](deployment.md#L154) hướng dẫn cấp chứng chỉ bằng
   `sudo certbot certonly --standalone -d chat.yourdomain.com`. Chế độ `--standalone` **tự dựng
   web server riêng bind cổng 80**.
2. [`docker-compose.prod.yml:227-229`](../docker-compose.prod.yml#L227-L229) — container nginx bind
   `80:80` và `443:443` trên mọi interface, `restart: always`.
3. → Lần cấp **đầu tiên** chạy được (nginx chưa lên). Nhưng mọi lần **gia hạn** sau đó
   `certbot renew` sẽ thất bại: cổng 80 đã bị nginx chiếm.
4. Toàn repo **không có** cron `certbot renew`, không có deploy-hook, không có cảnh báo hạn cert —
   `grep -rn "certbot\|renew"` chỉ ra đúng một dòng ở `deployment.md:154`.
5. Kể cả khi renew thành công bằng cách khác, nginx **đọc chứng chỉ một lần lúc khởi động**.
   Volume `/etc/letsencrypt:/etc/nginx/ssl:ro` chỉ là mount đọc — file mới trên host **không** làm
   nginx nạp lại. Không có `nginx -s reload` ở bất kỳ đâu.

### Tác động

Chứng chỉ Let's Encrypt sống 90 ngày. Khi hết hạn, **mọi đường vào hệ thống chết cùng lúc**:
web, REST API, WebSocket Centrifugo, signal LiveKit, tải file đính kèm — tất cả đều đi qua
`https://chat.sync.greentomatoes.online`. App mobile và desktop đã cài cũng chết theo, và
người dùng chỉ thấy lỗi kết nối chứ không hiểu vì sao.

Không có gì báo trước. Không có health check nào kiểm tra hạn chứng chỉ.

### Khắc phục

```bash
# 1. Đổi sang webroot — không cần chiếm cổng 80
sudo certbot certonly --webroot -w /path/to/frontend-dist -d chat.sync.greentomatoes.online

# 2. Deploy-hook để nginx nạp chứng chỉ mới (thiếu bước này thì renew xong vẫn phục vụ cert cũ)
sudo tee /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh <<'EOF'
#!/bin/sh
docker exec app_chat_nginx_prod nginx -s reload
EOF
sudo chmod +x /etc/letsencrypt/renewal-hooks/deploy/reload-nginx.sh

# 3. Kiểm tra thử (không đổi cert thật)
sudo certbot renew --dry-run
```

Kèm theo: thêm giám sát hạn chứng chỉ (`openssl s_client ... -dates`) vào cùng chỗ với OPS-06,
cảnh báo khi còn dưới 21 ngày.

---

## 2. 🔴 OPS-02 · Khoá riêng Firebase được đóng gói vào bản giao khách

### Bằng chứng — chuỗi đầy đủ

| Bước | Bằng chứng |
|---|---|
| 1. File khoá nằm trong thư mục resource | `chat-backend/src/main/resources/firebase-service-account.json` — 2.385 byte, chứa `"type": "service_account"`, `"project_id": "chat-sync-c3713"`, `"private_key_id"`, `"private_key"` |
| 2. Maven chép vào build | `chat-backend/target/classes/firebase-service-account.json` — **đã có sẵn**, xác nhận nó vào JAR |
| 3. Dockerfile chép cả `src` rồi `mvn package` | [`chat-backend/Dockerfile:7-8`](../chat-backend/Dockerfile#L7-L8) — `COPY src ./src` + `mvn -q -DskipTests package`; **không có `.dockerignore`** |
| 4. Image được `docker save` thành file giao khách | [`scripts/package-on-premise.sh:44`](../scripts/package-on-premise.sh#L44) — `docker save -o images/backend.tar app-chat-backend:latest` |

### Vì sao báo cáo trước không bắt được

SEC-01 kiểm bằng `git ls-files` và kết luận "không còn file key nào được track" — **đúng**.
`.gitignore` cũng chặn commit. Nhưng cả hai chỉ chặn đường **git**, không chặn đường **build**.
`FirebaseConfig.java:24-31` ưu tiên đọc từ env `FIREBASE_CREDENTIALS` (và prod có mount file riêng),
nên về vận hành nó chạy đúng — bản copy trong JAR chỉ nằm im ở đó, không ai để ý.

### Tác động

Mỗi khách hàng on-premise nhận `backend.tar`, giải nén JAR bằng `unzip` là lấy được khoá riêng
của service account Firebase. Với khoá đó họ có thể:

- gửi push notification tới **toàn bộ thiết bị của mọi khách hàng khác** dùng chung project
  `chat-sync-c3713`;
- truy cập các tài nguyên khác mà service account này được cấp quyền trong project.

### Khắc phục

1. **Xoá `firebase-service-account.json` khỏi `src/main/resources/`** — chỉ nạp qua
   `FIREBASE_CREDENTIALS`. `FirebaseConfig` đã hỗ trợ sẵn; nhánh classpath fallback nên bỏ luôn để
   không tái diễn.
2. Thêm `chat-backend/.dockerignore` chặn `**/firebase-service-account.json`, `**/*.key`, `**/*.pem`.
3. **Xoay khoá service account** — coi như đã lộ, vì các bản đã giao không thu hồi được.
4. Thêm chốt an toàn vào `package-on-premise.sh` giống chốt đã có cho `license_private.key`
   (dòng 96-98): quét file `.tar` sinh ra, dừng đóng gói nếu tìm thấy khoá.
5. Cân nhắc dài hạn: mỗi khách một project Firebase riêng, hoặc backend trung gian nhận push.

---

## 3. 🟠 OPS-03 · CI thực tế không chạy tự động

- [`.github/workflows/test.yml:6-7`](../.github/workflows/test.yml#L6-L7) — trigger **chỉ có**
  `workflow_dispatch`. Không có `push`, không có `pull_request`.
- [`remediation-plan-2026-07-31.md:122`](remediation-plan-2026-07-31.md#L122) ghi kế hoạch là
  "chạy trên `pull_request` và `push` vào `main`", và bảng theo dõi đánh CI-01 ✅.
  **File thực tế không khớp kế hoạch** — CI-01 chỉ đóng một nửa: workflow tồn tại nhưng phải bấm tay.
- Hệ quả giống hệt lý do CI-01 được mở lúc đầu: không có gì bắt test phải xanh trước khi merge.
- **Khắc phục:** thêm `on: push: branches: [main]` + `on: pull_request`. Đây là sửa 3 dòng.

---

## 4. 🟠 OPS-04 · Log Docker không giới hạn → đầy đĩa VPS

- `docker-compose.prod.yml` có **9 service**, không service nào khai báo `logging:`.
  Driver mặc định `json-file` **không có giới hạn dung lượng** — log tích luỹ tới khi đầy đĩa.
- Các nguồn ghi liên tục:
  - nginx access log của **mọi** request, kể cả tải file đính kèm và poll (`nginx.conf:10-11`);
  - backend `INFO` — ví dụ `OutboxEventScheduler` log mỗi lần quét thấy event;
  - LiveKit `logging.level: info` — cuộc gọi sinh log dày;
  - Centrifugo, MinIO, Postgres.
- **Tác động khi đĩa đầy:** Postgres dừng ghi (và có thể không khởi động lại được), MinIO từ chối
  upload, Docker không tạo được container. Đây là loại sự cố **khó khôi phục dưới áp lực** vì lúc
  đó cả log lẫn công cụ chẩn đoán đều hỏng.
- **Khắc phục:** thêm vào từng service (hoặc `/etc/docker/daemon.json` để áp toàn cục):

```yaml
logging:
  driver: json-file
  options:
    max-size: "10m"
    max-file: "3"
```

---

## 5. 🟠 OPS-05 · Sao lưu chưa đủ tin cậy để dựa vào

`scripts/backup-prod.sh` viết tốt (nạp `.env`, nén, có retention, có ghi chú cách restore). Vấn đề
nằm ở **chính sách**, không phải script:

| Vấn đề | Bằng chứng | Hệ quả |
|---|---|---|
| **Chưa từng thử khôi phục** | Không có tài liệu/log nào của một lần restore | Backup chưa được chứng minh là dùng được. Báo cáo 07-31 mục 9 cũng đã nêu. |
| **Backup nằm cùng đĩa với dữ liệu gốc** | `BACKUP_DIR="${1:-./backups}"` — mặc định trong chính thư mục deploy | Hỏng đĩa / mất VPS / ransomware = mất cả dữ liệu lẫn backup |
| **14 bản sao FULL của MinIO** | Mỗi lần chạy tạo thư mục mới `minio_${TS}` và mirror toàn bộ; `RETENTION_DAYS=14` | Đĩa dùng = 14 × tổng dung lượng file đính kèm. Chính backup có thể là thứ làm đầy đĩa (nối vào OPS-04). |
| **Không có cron cài sẵn** | Chỉ là gợi ý trong comment đầu file | Nếu chưa ai đặt cron thì hiện **không có backup nào** |
| **Không có kiểm tra thành công** | Script `set -euo pipefail` nhưng không ai đọc kết quả | Backup hỏng âm thầm |

**Khắc phục theo thứ tự giá trị:**
1. Xác nhận cron đã đặt và **chạy thử một lần khôi phục đầy đủ** trên máy khác — đây là việc duy
   nhất chứng minh được backup có giá trị.
2. Đẩy bản sao ra ngoài VPS (rclone/S3/`mc mirror` tới bucket ở nhà cung cấp khác).
3. Đổi MinIO sang backup tăng dần (hard-link kiểu `rsync --link-dest`, hoặc `restic`/`borg`) để
   14 bản không tốn 14 lần dung lượng.
4. Cảnh báo khi job backup thất bại hoặc quá 36 giờ chưa có bản mới.

---

## 6. 🟠 OPS-06 · Có đo nhưng không có ai quan sát

Đợt OBS-01 đã làm phần khó: thêm Actuator + Micrometer, metric `outbox.events{status}`, pool,
HTTP, Hikari, healthcheck cho container backend. Nhưng:

- `docker-compose.prod.yml` **không có** Prometheus, Grafana, hay Alertmanager
  (`grep -rin "prometheus\|grafana\|alertmanager"` trong file compose chỉ ra đúng một dòng comment).
- Cổng quản trị bind `127.0.0.1:8081` — đúng về bảo mật, nhưng **không có tiến trình nào scrape**.
- `roadmap.md:139` vẫn để ngỏ mục "Prometheus metrics + Dashboard Grafana".

**Nghĩa là:** metric được sinh ra rồi vứt đi. Không ai biết khi nào outbox có event `DEAD_LETTER`
(`OutboxEventScheduler:63` chỉ `log.error`), khi nào hàng đợi dispatch đầy, khi nào pool DB cạn,
khi nào đĩa sắp đầy, khi nào chứng chỉ sắp hết hạn.

**Khắc phục tối thiểu (không cần cả stack Grafana):** thêm Prometheus + Alertmanager vào compose
(bind localhost), hoặc đơn giản hơn — một script cron gọi `/actuator/health` + `/actuator/prometheus`
và gửi cảnh báo qua Telegram/email khi vượt ngưỡng. Năm cảnh báo đủ dùng:

1. `/actuator/health` không trả `UP` quá 2 phút
2. `outbox.events{status="DEAD_LETTER"}` > 0
3. Đĩa VPS còn dưới 20%
4. Chứng chỉ TLS còn dưới 21 ngày (OPS-01)
5. Backup gần nhất cũ hơn 36 giờ (OPS-05)

---

## 7. 🟠 OPS-07 · Không giới hạn tài nguyên container

- `docker-compose.prod.yml` không có `mem_limit`, `cpus`, hay `deploy.resources` ở bất kỳ service nào.
- [`chat-backend/Dockerfile:13`](../chat-backend/Dockerfile#L13) — `JAVA_OPTS="-XX:+UseG1GC -XX:MaxRAMPercentage=75"`.
  Không có container limit thì JVM đọc **RAM của cả máy** → heap tối đa = 75% RAM VPS.
- Trên cùng một VPS còn có Postgres, MinIO, Redis, Centrifugo, LiveKit, nginx.

**Tác động:** khi tải tăng (cuộc gọi nhóm + upload file 200MB + fan-out push), JVM có quyền phình
tới 75% RAM và OOM killer của kernel sẽ giết **một tiến trình bất kỳ** — thường là tiến trình đang
xin thêm bộ nhớ, không nhất thiết là thủ phạm. Postgres bị giết giữa lúc ghi là kịch bản tệ nhất.

**Khắc phục:** đặt `mem_limit` cho từng service theo ngân sách RAM của VPS, để `MaxRAMPercentage`
tính theo cgroup limit thay vì RAM máy. Ví dụ VPS 8GB: backend 3g, postgres 2g, livekit 1g,
minio 512m, centrifugo 512m, redis 256m, nginx 128m.

---

## 8. 🟠 OPS-08 · Điểm chết đơn và downtime mỗi lần deploy

| Điểm | Bằng chứng | Hệ quả |
|---|---|---|
| Một VPS, một instance mỗi service | Toàn bộ `docker-compose.prod.yml` | Mất VPS = mất dịch vụ; không có failover |
| Build Maven **trên máy production** | `deployment.md:458` — `up -d --build`; Dockerfile chạy `mvn dependency:go-offline` + `mvn package` | Deploy cần internet tới Maven Central, tốn RAM/CPU của chính máy đang phục vụ, mất vài phút. Maven Central lỗi = không deploy được. |
| Không rolling update | Compose thường | Backend tắt → bật; toàn bộ thời gian đó không có API |
| nginx `depends_on: backend` không chờ healthy | `docker-compose.prod.yml:230-234` | nginx phục vụ 502 trong lúc Flyway chạy migration (`start_period: 90s`) |
| `restart: always` + migration lỗi | Flyway chạy lúc khởi động | Vòng lặp khởi động lại vô hạn, mỗi vòng lại thử migration |

**Khắc phục thực dụng (không cần Kubernetes):**
- Build image ở nơi khác (CI) rồi `docker save`/registry → prod chỉ `pull` + `up -d`. Tận dụng luôn
  hạ tầng đóng gói on-premise đã có.
- Thêm `healthcheck` cho centrifugo và livekit (hiện chỉ postgres, minio, backend có).
- Chuẩn bị sẵn quy trình rollback: giữ image tag của bản trước, biết cách `docker tag` quay lại.

---

## 9. 🟡 OPS-09 · Bẫy khi cài lại hoặc khôi phục

### `baseline-on-migrate: true`

[`application.yml:63`](../chat-backend/src/main/resources/application.yml#L63). Cờ này bảo Flyway:
"nếu gặp database đã có bảng nhưng **không có** `flyway_schema_history` thì tạo baseline và coi mọi
migration cũ hơn là đã áp dụng".

Kịch bản gặp thật: khôi phục Postgres từ `pg_dump` mà bản dump thiếu bảng lịch sử, hoặc cài lại lên
volume cũ. Flyway sẽ **âm thầm bỏ qua** các migration và ứng dụng khởi động bình thường với schema
thiếu cột — lỗi chỉ lộ ra sau đó ở một endpoint ngẫu nhiên. `ddl-auto: validate` bắt được một phần
(entity JPA), nhưng không bắt được index, constraint, hay bảng chỉ dùng qua JDBC thuần.

**Khắc phục:** đặt `baseline-on-migrate: false` ở prod (baseline thủ công đúng một lần khi cần), và
thêm bước "kiểm tra `flyway_schema_history` đủ số bản ghi" vào quy trình restore.

### Image tag không ghim

```
minio/minio:latest      ← không ghim
minio/mc:latest         ← không ghim
nginx:alpine            ← không ghim
postgres:15-alpine      ← chỉ ghim major
```

Hai lần cài cùng một bộ hướng dẫn có thể cho ra hai phiên bản MinIO khác nhau. MinIO đã có thay đổi
lớn về console/giấy phép — một lần `docker compose pull` có thể làm hỏng bucket policy hoặc mất
console mà không ai chủ ý nâng cấp. Bản on-premise dùng `docker save` nên miễn nhiễm; bản VPS thì không.

**Khắc phục:** ghim digest hoặc version cụ thể cho cả 4 image.

---

## 10. 🟡 OPS-10 · Lệch phiên bản client ↔ server

- App Android/iOS/desktop **đã cài trên máy người dùng** không ép cập nhật được.
- Đã có ít nhất một thay đổi API phá vỡ tương thích: feature 028 đổi tham số `tag` → `tagId`, kèm
  ghi chú "phải deploy đồng thời". "Đồng thời" chỉ đúng với web (nginx phục vụ bundle mới ngay);
  mobile thì không.
- Không có versioning API (`/api/v1/`), không có trường "phiên bản client tối thiểu" để backend
  bảo client cũ rằng cần nâng cấp.

**Tác động:** sau một lần deploy có breaking change, người dùng chưa cập nhật app gặp lỗi câm
(400/500 không giải thích được), và không có kênh nào nói cho họ biết phải làm gì.

**Khắc phục:** thêm header `X-Client-Version` từ app + endpoint trả `minSupportedVersion`; khi client
thấp hơn thì hiện màn "cần cập nhật" thay vì để lỗi rơi vào từng màn hình. Trước mắt rẻ hơn: giữ
tương thích ngược ít nhất một chu kỳ phát hành cho mọi thay đổi API.

---

## 11. 🟡 OPS-11 · Tăng trưởng dữ liệu không có chiến lược dài hạn

| Nguồn | Cơ chế dọn hiện có | Còn thiếu |
|---|---|---|
| `messages` | Chỉ purge tin **đã soft-delete** quá 30 ngày (`app.message.gc`) | Tin bình thường giữ vĩnh viễn; partition tạo mới mãi (+1/tháng, 12 index mỗi cái — hiện 312 đối tượng), không detach/archive |
| MinIO attachments | `AttachmentReferenceCleaner` xoá khi không còn tin tham chiếu; GC file mồ côi 24h | File sống cùng tin nhắn → cũng vĩnh viễn |
| Avatar, outbox, background task, device token, refresh token | Đều có job GC (18 job `@Scheduled`) | ✅ phần này làm đủ |

Vấn đề **không phải** là thiếu GC — GC làm tốt. Vấn đề là **chưa có quyết định nghiệp vụ về lưu trữ
lịch sử**, nên đĩa chỉ có một chiều: tăng. Kèm theo là PERF-06 đã đo được (planning time tăng theo số
partition, 1,9–32 ms) — đó chính là biểu hiện kỹ thuật của cùng một vấn đề vận hành.

**Khắc phục:** trước hết là **giám sát dung lượng** (nối vào OPS-06) để biết tốc độ tăng thật. Sau đó
mới quyết định chính sách: giữ bao lâu, có archive partition cũ ra cold storage không. Đây là quyết
định nghiệp vụ, không phải kỹ thuật thuần.

---

## 12. 🟡 OPS-12 · Mọi thứ giả định đúng một instance backend

- **18 job `@Scheduled`** trong backend, không có shared lock (không dùng ShedLock hay tương đương).
  Chạy 2 instance → GC chạy trùng, `MessagePartitionScheduler` chạy trùng (an toàn nhờ
  `CREATE TABLE IF NOT EXISTS`), outbox dispatch chạy trùng (an toàn nhờ `claim()` — nhưng **phá vỡ
  RT-02**: đảm bảo thứ tự publish dựa trên "một làn FIFO duy nhất", điều đó chỉ đúng trong một JVM).
- **Rate limiter là in-memory**: [`RateLimiterRegistry.java:14`](../chat-backend/src/main/java/com/example/chat/common/ratelimit/RateLimiterRegistry.java#L14)
  — `ConcurrentHashMap` trong tiến trình. 2 instance = người dùng được gấp đôi hạn mức.
- **Ghi chú trong compose sai lệch:** `docker-compose.prod.yml:23` viết "Redis làm Engine cho
  Centrifugo & Rate Limiter". Kiểm tra `pom.xml` và toàn bộ `src/main/java`: backend **không có bất
  kỳ phụ thuộc Redis nào**. Redis chỉ phục vụ Centrifugo. `REDIS_URL` trong `.env.example` là biến chết.

Đây **chưa phải vấn đề hôm nay** (đang chạy 1 instance). Ghi lại vì nó là **cái bẫy chờ sẵn** cho
lần đầu tiên có người thử chạy 2 backend để có HA hoặc deploy không downtime (OPS-08) — hướng khắc
phục tự nhiên nhất cho OPS-08 lại vướng đúng chỗ này.

**Khắc phục khi cần scale:** ShedLock cho `@Scheduled`, rate limit chuyển sang Redis, và giữ outbox
dispatch ở đúng một instance (leader election) để không vỡ RT-02. Trước mắt: sửa comment sai trong
compose để người sau không hiểu nhầm là đã có rate limit phân tán.

---

## 13. 🟡 OPS-13 · Chưa kiểm thử hành vi khi phụ thuộc chết

**Đã làm tốt (có bằng chứng):**

| Phụ thuộc chết | Hành vi | Bằng chứng |
|---|---|---|
| Centrifugo | Circuit breaker + outbox giữ event, retry 5 lần rồi `DEAD_LETTER` | `CentrifugoClient.java:49-55`, `OutboxEventScheduler.java:36` |
| Redis mất dữ liệu → Centrifugo mất history | Client nhận `recovered=false` và **tự nạp lại lịch sử** | `global_chat_listener.dart:895`, `chat_screen.dart:1586` |
| License hết hạn | Không `System.exit` nữa; khoá API và trả lý do để app hiển thị đúng, ân hạn 7 ngày, cảnh báo trước 7 ngày | `LicenseCheckerService.java:44-50` |
| Firebase thiếu credential | Chạy MOCK mode, không chặn khởi động | `FirebaseConfig.java:33-36` |

**Chưa có bằng chứng đã kiểm thử:**
- **MinIO chết** — upload/tải file/avatar hỏng thế nào? Presigned URL đã cấp có còn dùng được không?
  App hiện lỗi gì cho người dùng?
- **LiveKit chết giữa cuộc gọi** — client có thoát sạch không, hay treo ở màn hình gọi?
- **Firebase hết quota / trả lỗi hàng loạt** — `sendEachForMulticastAsync` lỗi có làm nghẽn pool push
  (4-8 luồng) không?
- **Postgres cạn kết nối** (pool 30, `max_connections` mặc định 100) — 18 job scheduled + request
  người dùng cùng lúc.

**Khắc phục:** một buổi "game day" — tắt lần lượt từng phụ thuộc trên môi trường staging, ghi lại
triệu chứng và thời gian phục hồi vào một runbook. Rẻ, và là thứ duy nhất biến giả định thành sự thật.

---

## 14. 🟡 OPS-14 · Xoay secret là sự kiện gây gián đoạn

| Secret | Khi đổi thì sao |
|---|---|
| `APP_JWT_SECRET` | **Mọi phiên đăng nhập chết ngay lập tức** — không có key-id/rolling key, token cũ không verify được. Toàn bộ người dùng phải đăng nhập lại. |
| `CENTRIFUGO_HMAC_SECRET` | Phải đổi **đồng thời** ở backend và Centrifugo; lệch một nhịp là toàn bộ realtime chết (đúng triệu chứng đã ghi ở `deployment.md:497`) |
| `LIVEKIT_API_SECRET` | Mọi cuộc gọi đang diễn ra đứt; token cũ bị 401 |
| `MINIO_ROOT_PASSWORD` | Presigned URL đã phát hết hiệu lực ngay |
| `license.key` hết hạn | Xử lý tốt: ân hạn 7 ngày + cảnh báo UI trước 7 ngày |

`SecretsGuard` chặn khởi động khi secret còn là placeholder — rất tốt, giữ nguyên. Cái thiếu là
**quy trình**: chưa có tài liệu nào nói cách xoay từng secret mà giảm thiểu gián đoạn, và chưa có
lịch xoay định kỳ.

**Khắc phục:** viết một mục "Xoay secret" trong `deployment.md`, ghi rõ thứ tự thao tác cho từng loại
và tác động dự kiến. Với JWT, nếu muốn xoay không gián đoạn thì cần hỗ trợ 2 khoá (khoá cũ chỉ để
verify trong thời gian chuyển tiếp) — thay đổi nhỏ, làm khi nào có nhu cầu thật.

---

## 15. ⚪ Mức thấp

### OPS-15 · Service worker / cache web ghim bản cũ
`nginx.conf` không đặt `Cache-Control` cho SPA. Flutter web sinh service worker — người dùng có thể
mắc kẹt ở bản cũ sau khi deploy web mới, và triệu chứng ("chức năng mới không có") rất khó chẩn đoán
từ xa. **Khắc phục:** `Cache-Control: no-cache` cho `index.html`, `flutter_service_worker.js`,
`version.json`; cache dài cho asset có hash trong tên.

### OPS-16 · Postgres chạy cấu hình mặc định
Không có `command:` hay file `postgresql.conf` tuỳ chỉnh → `shared_buffers` 128MB, `work_mem` 4MB,
autovacuum mặc định, cho hệ thống nhắm ~300 người dùng với bảng phân vùng hàng triệu dòng. Chưa gây
vấn đề đo được (báo cáo 07-31 đo history head 0,69 ms), nhưng là chỗ để dành khi tải tăng.
**Khắc phục:** tuning cơ bản theo RAM sau khi đã có OPS-07 (giới hạn container) — hai việc này phải
đi cùng nhau, không thì cấp phát chồng lấn.

> **Đã xử lý 2026-08-11.** Bộ nhớ (`shared_buffers`, `work_mem`, `maintenance_work_mem`) đã tuning
> theo hồ sơ máy từ trước; phần autovacuum bổ sung sau: `PG_AUTOVACUUM_COST_LIMIT` /
> `PG_AUTOVACUUM_MAX_WORKERS` / `PG_GIN_PENDING_LIST_LIMIT` trong compose + `resource-profile.sh`,
> ngưỡng riêng cho bảng ghi nóng ở `V60__autovacuum_tuning_hot_tables.sql`, và `scripts/pg-health.sh`
> chạy cron để việc này không lại rơi vào im lặng. Còn để ngỏ: chưa có cơ chế gỡ phân vùng cũ, và
> truy vấn lịch sử chưa chặn khoảng thời gian nên không cắt bớt được phân vùng nào.

---

## 16. Thứ tự đề xuất xử lý

| Ưu tiên | Hạng mục | Lý do |
|---|---|---|
| **Làm ngay hôm nay** | OPS-01 (cert), OPS-03 (bật CI) | OPS-01 có ngày phát tác xác định và làm chết toàn bộ; OPS-03 sửa 3 dòng |
| **Tuần này** | OPS-02 (khoá Firebase), OPS-04 (log), OPS-05 (backup) | OPS-02 mỗi ngày trôi qua là thêm rủi ro đã phát tán; OPS-04/05 là hai đường dẫn tới "đầy đĩa" |
| **Trước khi thêm khách on-premise** | OPS-02 (đóng gói), OPS-09 (ghim image, baseline) | Mỗi bản giao thêm là một bản sao vấn đề |
| **Tháng này** | OPS-06 (cảnh báo), OPS-07 (giới hạn RAM) | Không có OPS-06 thì mọi mục còn lại đều im lặng |
| **Khi có kế hoạch scale** | OPS-08, OPS-12 | Hai mục này ràng buộc nhau |
| **Cần quyết định nghiệp vụ** | OPS-11 (lưu trữ), OPS-10 (chính sách phiên bản client) | Không phải quyết định kỹ thuật thuần |

---

## 17. Khoảng trống của chính báo cáo này

Nêu rõ để không hiểu nhầm là đã phủ hết:

- **Không có quyền truy cập production** — mọi kết luận là từ file cấu hình và code, không có số liệu
  thật về dung lượng đĩa, RAM, số người dùng đồng thời, hay log sự cố đã xảy ra.
- **Chưa kiểm chứng OPS-01 trên máy thật** — kết luận "certbot renew sẽ fail" suy ra từ việc nginx
  bind cổng 80; nếu VPS đang dùng cách renew khác với tài liệu thì kết luận đổi. **Đây là việc cần
  kiểm tra đầu tiên:** `sudo certbot certificates` và `sudo certbot renew --dry-run` trả lời ngay.
- **Chưa đánh giá bảo mật tầng mạng của VPS** (firewall, SSH, fail2ban, cập nhật OS) — nằm ngoài repo.
- **Chưa đánh giá quyền của service account Firebase** trong project — mức độ nghiêm trọng của OPS-02
  phụ thuộc vào việc khoá đó được cấp những quyền gì.
- **Chưa rà bảo mật sâu cho LiveKit/call** — vẫn là khoảng trống từ báo cáo 07-31.
