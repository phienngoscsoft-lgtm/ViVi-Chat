# Research — 048 Bảo vệ dữ liệu lưu trữ

Khảo sát hiện trạng ngày 2026-12-10: `scripts/backup-prod.sh`, `scripts/restore-prod.sh`,
`scripts/setup-backup.sh`, `scripts/package-on-premise.sh` (sinh `install.sh`),
`docker-compose.prod.yml`, package `audit/`, `user/AdminAccessGuard`, `appupdate/`.

## R1 — Công cụ mã hoá bản sao lưu: `age` với khoá tách đôi

- **Decision**: Dùng `age` (X25519, định dạng age-v1). Máy chủ chỉ giữ **recipient**
  (khoá công khai `age1…`) trong `.env` (`BACKUP_AGE_RECIPIENT`). **Identity** (khoá bí mật
  `AGE-SECRET-KEY-…`) được sinh bằng `age-keygen`, khoá ngay bằng mật khẩu của người giữ
  khoá (`age -p`) thành file `backup-key-<KEYID>.age`, rồi bản dạng rõ bị xoá. Người giữ khoá
  mang file `.age` + mật khẩu ra ngoài máy chủ.
- **Rationale**: Đúng mô hình FR-003 — máy chủ mã hoá được nhưng không giải mã được. `age` nhỏ,
  một file nhị phân tĩnh, có trong apt (Ubuntu 22.04+), định dạng AEAD từng khối 64 KiB nên
  phát hiện được sửa đổi khi giải mã. Không tự thiết kế thuật toán.
- **Alternatives**:
  - GnuPG: làm được cặp khoá, nhưng keyring/trust model/agent rườm rà cho người vận hành, dễ sai.
  - restic / borg / kopia: tăng dần + dedup rất tốt, nhưng dùng **một mật khẩu đối xứng** mà máy
    chủ phải giữ để sao lưu ⇒ ai chiếm máy chủ cũng giải mã được mọi bản cũ — vi phạm FR-003.
  - `openssl smime/cms`: được, nhưng tham số dài, dễ chọn sai chế độ, không có stream AEAD.
- **Key ID**: 12 ký tự hex đầu của `sha256(recipient)`. Ghi vào manifest của mỗi bản sao lưu
  để biết bản nào cần khoá nào (FR-013) mà không lộ khoá.

## R2 — Giữ sao lưu tăng dần cho kho tệp khi đã mã hoá (FR-007)

- **Decision**: Thay bản mirror dạng rõ `minio_live/` bằng bản mirror **đã mã hoá từng object**
  `minioenc_live/<bucket>/<objectKey>.age`, kèm chỉ mục `minioenc_live/.index/<bucket>.tsv`
  (`objectKey \t etag \t sha256(ciphertext) \t size(ciphertext)`). Mỗi lần chạy:
  liệt kê bucket (`mc ls --recursive --json`), so etag với chỉ mục → chỉ mã hoá object mới/đổi
  (`mc cat … | age -r RECIPIENT`), xoá file của object đã mất. Snapshot `minioenc_<TS>/` vẫn
  dựng bằng `rsync --link-dest` như cũ nên file không đổi chỉ là hard-link.
- **Thực thi** (đã đổi khi triển khai): `age` chạy **trên máy chủ**, không chạy trong container.
  Một container `minio/mc` sống suốt lần sao lưu/khôi phục (`docker run -d … sleep infinity`,
  `scripts/lib/mc-helper.sh`); từng object đi qua `docker exec helper mc cat … | age -r …` (khôi
  phục: `age -d … | docker exec -i helper mc pipe …`). Lý do bỏ phương án mount nhị phân: image mc
  không có `age` lẫn `grep/sed/awk/find`, và nhị phân `age` của máy chủ có thể khác kiến trúc/hệ
  điều hành với image (máy dev macOS) — chạy `age` trên máy chủ thì chỉ cần `apt install age`.
  `docker exec` nhanh hơn `docker run` cho từng object nhiều lần.
- **Ghi nhận khi kiểm thử**: `age` ≥ 1.3 mặc định sinh khoá lai hậu lượng tử (`age1pq1…`, khoá bí
  mật `AGE-SECRET-KEY-PQ-1…`) ⇒ không kiểm recipient bằng regex mà để chính `age` phán xử.
- **Rationale**: object key của app là `<prefix>/<yyyy>/<mm>/<uuid><ext>` (AttachmentService),
  avatar `<scope>/<baseKey>/<size>.<ext>` ⇒ tên file mã hoá không lộ tên tệp gốc. Mã hoá theo
  từng object giữ nguyên lợi ích hard-link của 14 snapshot (SC-003 ≤ +10% dung lượng: mỗi object
  chỉ thêm ~200 byte header age).
- **Alternatives**: mirror dạng rõ rồi mã hoá cả cây mỗi đêm (mất tăng dần, vi phạm FR-001 vì
  có bản rõ trên đĩa); mirror vào thư mục tạm rồi mã hoá (vẫn để lại bản rõ trên đĩa);
  `docker run` cho từng object (chậm vài trăm ms/object).

## R3 — Toàn vẹn bản sao lưu (FR-006, FR-010, FR-012)

- **Decision**: Mỗi bản sao lưu mã hoá có `manifest_<TS>.txt`:
  dòng đầu `# vivichat-backup v1 encrypted key-id=<KEYID> created=<TS>`, sau đó mỗi thành phần
  một dòng `sha256  size  đường-dẫn-tương-đối` (sha256 của **ciphertext**). Hash object kho tệp lấy
  từ chỉ mục R2 (tính một lần lúc mã hoá), không băm lại mỗi đêm.
  - **Kiểm nhanh sau mỗi lần sao lưu** (tự động, không cần khoá): pg/config băm lại đầy đủ; object
    kho tệp kiểm tồn tại + kích thước.
  - **Kiểm đầy đủ** (`restore-prod.sh --verify`, hoặc diễn tập không có `--key` theo lịch hằng
    tháng; luôn chạy đầu `--apply`/`--drill`): băm lại toàn bộ.
  - Khi giải mã, AEAD của age bắt mọi byte bị sửa.
- **Rationale**: không cần khoá giải mã vẫn kiểm được hỏng/thiếu (FR-012 mức tự động); khôi phục
  kiểm trước khi đụng dữ liệu (FR-010).
- **Giới hạn (ghi trong tài liệu)**: recipient là công khai nên kẻ đã chiếm máy chủ có thể thay cả
  file lẫn manifest bằng dữ liệu giả mã hoá đúng định dạng. Chống được việc này cần ký manifest bằng
  khoá không nằm trên máy chủ — ngoài phạm vi; lớp phòng thủ là đích đồng bộ ngoài máy chủ giữ lịch
  sử (NAS snapshot / object lock).

## R4 — Mã hoá kho tệp khi lưu (FR-014..016)

- **Decision**: MinIO SSE-S3 với KMS tích hợp một khoá: `MINIO_KMS_SECRET_KEY=vivichat-key:<base64 32 byte>`
  trong `.env`, truyền vào service `minio`. Bật mã hoá mặc định từng bucket bằng
  `mc encrypt set sse-s3 local/<bucket>` (cờ `.env` `MINIO_ENCRYPT_AT_REST=1`, do `minio-init` áp
  mỗi lần `up`). Tệp có sẵn: `scripts/encrypt-file-store.sh` chép đè tại chỗ từng object với
  `--enc-s3` (MinIO mã hoá lại), bỏ qua object đã mã hoá (`mc stat --json` có trường mã hoá) ⇒
  chạy lại được, tiếp tục sau gián đoạn, báo tiến độ.
- **Bật mặc định**: `install.sh` luôn sinh `MINIO_KMS_SECRET_KEY` nếu thiếu (cả bản nâng cấp —
  khoá có mặt không làm đổi gì cho tới khi bật); bản cài **mới** đặt `MINIO_ENCRYPT_AT_REST=1`,
  bản nâng cấp nhận `0` qua `.env.example` cho tới khi người vận hành bật và chạy chuyển đổi.
- **Rationale**: trong suốt với backend (AWS SDK), URL ký sẵn, avatar công khai, Gotenberg — không
  sửa dòng code Java nào. Khoá nằm trong `.env` (ngoài thư mục dữ liệu `/data` của MinIO) và đi
  theo gói cấu hình đã mã hoá (FR-016).
- **Alternatives**: mã hoá ở tầng ứng dụng (phá URL ký sẵn, avatar công khai, Range request video,
  xem trước tài liệu); MinIO KES + Vault (thêm 2 dịch vụ cho máy chủ đơn — over-engineering);
  chỉ LUKS (vẫn khuyến nghị, kiểm ở R6, nhưng không phải do sản phẩm kiểm soát).
- **Rủi ro đã nhận**: mất `MINIO_KMS_SECRET_KEY` = mất mọi tệp đã mã hoá. Giảm thiểu: khoá nằm
  trong gói cấu hình của mọi bản sao lưu; `check-protection.sh` cảnh báo nếu chưa có bản sao lưu
  mã hoá thành công nào kể từ khi bật.

## R5 — Nhật ký kiểm toán: lấp chỗ sót (FR-017..020)

- Hiện có **ba** bản sao chép logic "chỉ admin đang hoạt động": `AdminAccessGuard`,
  `UserAdminService.requireAdmin`, `AppUpdateService.requireAdmin` ⇒ gom về `AdminAccessGuard`
  (Nguyên tắc IV: 3 chỗ giống nhau thì tách). Một chỗ duy nhất ⇒ ghi `ADMIN_ACCESS_DENIED` cho mọi
  thao tác quản trị bị từ chối 403; 401 (thiếu token) không ghi (theo Clarification).
- Detail của lần bị từ chối: `METHOD path` của request hiện tại, lấy qua `ClientRequestInfo`
  (chỗ duy nhất trong audit biết HTTP) — không phải sửa chữ ký `requireActiveAdmin`.
- `AUDIT_LOG_VIEWED`: ghi trong `AuditQueryService.search` sau khi đã qua kiểm quyền; detail là tóm
  tắt bộ lọc (`action=…, actor=…, target=…, from=…, to=…, offset=…`), mỗi truy vấn một dòng.
- `APP_RELEASE_PUBLISHED`: ghi trong `AppUpdateService.publishRelease`; detail
  `platform, versionName, versionCode, downloadUrl`. Hệ thống không nhận file cài đặt (chỉ lưu
  đường tải) nên "dấu nhận dạng tệp" = đường tải đã công bố.
- Bảng `audit_events.action` là `varchar` không có CHECK ⇒ **không cần migration**.
- FR-020: không có endpoint sửa/xoá — thêm test khẳng định `PUT/PATCH/DELETE /api/audit-events`
  trả 405/404.
- `AuditRetentionJob` đã ghi lại việc dọn (edge case) — giữ nguyên.

## R6 — Kiểm tra bảo vệ (FR-021)

- **Decision**: `scripts/check-protection.sh` (bash, chạy trên máy chủ, mã thoát 0 khi mọi mục
  Đạt, 1 khi có mục Chưa đạt; `--json` cho máy đọc). Mục kiểm:
  1. Khoá sao lưu: `BACKUP_AGE_RECIPIENT` có, đúng định dạng `age1…`; **không** có file identity
     dạng rõ (`AGE-SECRET-KEY-…`) hay file `backup-key-*.age` nào trong thư mục cài đặt/thư mục sao lưu.
  2. Bản sao lưu gần nhất: đọc `backups/.last-backup` (do `backup-prod.sh` ghi): thành công, đã
     mã hoá, không quá 26 giờ.
  3. Đích đồng bộ ngoài máy chủ: `BACKUP_RSYNC_DEST` hoặc `BACKUP_RCLONE_DEST` có giá trị.
  4. Mã hoá ổ đĩa: thiết bị chứa Docker data-root và thư mục sao lưu có tầng `crypt` (`findmnt -T`
     → `lsblk -s -o TYPE`).
  5. Kho tệp mã hoá khi lưu: `MINIO_ENCRYPT_AT_REST=1`, `MINIO_KMS_SECRET_KEY` hợp lệ, và
     `mc encrypt info` của cả hai bucket là `sse-s3`.
  6. Bí mật mặc định: không biến nhạy cảm nào rỗng, chứa `thay_the_bang`, `CHANGE_ME`,
     `minioadmin`, `changeme`, hoặc ngắn hơn 16 ký tự.
  7. Cổng quản trị: 5432, 6379, 9000, 9001 không lắng nghe trên địa chỉ khác loopback (`ss -ltnH`).
  8. Diễn tập đầy đủ: `backups/.last-full-drill` không quá 90 ngày.
- Mỗi mục Chưa đạt in kèm một dòng hướng dẫn khắc phục (lệnh cụ thể).
- `setup-backup.sh` gọi script này ở cuối; `health-summary.sh` có thể gọi sau (ngoài phạm vi).

## R7 — Trạng thái vận hành

- `backups/.last-backup`: `ts=…`, `status=ok|failed`, `encrypted=1|0`, `key_id=…` — ghi cuối
  `backup-prod.sh` (kể cả khi thất bại qua trap).
- `backups/.last-full-drill`: ghi bởi `restore-prod.sh --drill --key …` khi thành công.
- `backups/key-history.log`: mỗi lần tạo/thay khoá một dòng `ts  key-id  người-chạy(SUDO_USER)` —
  không có nội dung khoá; được đồng bộ ra ngoài cùng bản sao lưu (FR-013 "nhật ký vận hành").
- Thất bại sao lưu ⇒ `scripts/send-alert.sh` (đã có, email + webhook).

## R8 — Khả năng chạy chồng, thất bại, dọn dẹp (Edge cases)

- `flock` trên `backups/.backup.lock` — lần sau chờ tối đa 0 giây rồi bỏ qua, có cảnh báo.
- Mọi file mã hoá ghi ra `*.partial` rồi `mv` nguyên tử; trap ERR/EXIT xoá `*.partial`, không
  bao giờ có tệp dạng rõ tạm trên đĩa (stream qua pipe: `pg_dump | gzip | age`).
- `tar` cấu hình: stream `tar -cz … | age` — không ghi `config_*.tar.gz` dạng rõ.
- Bản dạng rõ cũ (trước khi bật): `backup-prod.sh` đếm và cảnh báo mỗi lần chạy;
  `backup-key.sh purge-plaintext` liệt kê và chỉ xoá sau khi gõ xác nhận. Đồng bộ ra ngoài ở chế
  độ mã hoá chỉ gửi `*.age`, `manifest_*`, `minioenc_*`, `key-history.log` (rsync `--include`/
  `--exclude`, không `--delete-excluded` ⇒ không tự xoá bản cũ ở đích).
- Dọn theo hạn lưu giữ áp dụng cho cả tên mới (`pg_<TS>.sql.gz.age`, `config_<TS>.tar.gz.age`,
  `manifest_<TS>.txt`, `minioenc_<TS>/`, `full_<TS>.tar`).

## R9 — Kiểm thử

- Backend: mở rộng `AuditControllerIT`, `AppUpdateControllerIT`, `UserAdminControllerIT` (hoặc IT
  tương ứng) + `AdminAccessGuardTest` (unit). Testcontainers Postgres như hiện có.
- Script: `scripts/tests/backup-encryption-e2e.sh` — dựng Postgres + MinIO tạm bằng Docker, chạy
  `backup-prod.sh` với khoá thử (identity không mật khẩu, chỉ dùng trong test), quét chuỗi đánh dấu
  (SC-001), khôi phục bằng khoá đúng / khoá sai / manifest bị sửa (SC-004), thay khoá (US3).
  `shellcheck` cho mọi script đổi. Chạy khi máy có Docker + age; không đưa vào `mvn verify`.
