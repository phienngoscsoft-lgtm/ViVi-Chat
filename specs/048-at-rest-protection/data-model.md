# Data Model — 048 Bảo vệ dữ liệu lưu trữ

Phần lớn "dữ liệu" của feature này là file trên đĩa máy chủ, không phải bảng mới. Không có migration
Flyway.

## 1. Bản sao lưu (Backup set)

Một lần chạy `backup-prod.sh` tạo một bản, nhận dạng bằng `<TS>` = `YYYYmmdd-HHMMSS`.

### Dạng mã hoá (khi `BACKUP_AGE_RECIPIENT` có giá trị)

| Thành phần | Đường dẫn trong `BACKUP_DIR` | Ghi chú |
|---|---|---|
| Cơ sở dữ liệu | `pg_<TS>.sql.gz.age` | `pg_dump \| gzip \| age -r` — không có bước dạng rõ trên đĩa |
| Cấu hình + bí mật | `config_<TS>.tar.gz.age` | `.env*`, compose, nginx, `license*.key`, firebase, centrifugo, livekit |
| Kho tệp (snapshot) | `minioenc_<TS>/<bucket>/<objectKey>.age` | hard-link tới snapshot trước nếu không đổi |
| Manifest | `manifest_<TS>.txt` | xem §3 |
| Gói mang đi (tuỳ chọn) | `full_<TS>.tar` | tar của 4 mục trên, không mã hoá lại |

### Dạng rõ (cũ, hoặc chưa cấu hình khoá)

`pg_<TS>.sql.gz`, `config_<TS>.tar.gz`, `minio_<TS>/`, `full_<TS>.tar` — giữ nguyên như trước (FR-005,
FR-011).

### Trạng thái

- `ok` — mọi thành phần + manifest đã ghi xong và qua kiểm nhanh.
- `failed` — bất kỳ bước nào hỏng; mọi `*.partial` đã bị xoá; cảnh báo đã gửi.

Quy tắc: bản `failed` không bao giờ có manifest ⇒ restore không chọn nhầm nó (restore chỉ nhận bản có
manifest hoặc bản dạng rõ cũ đủ cặp `pg`/`minio`).

## 2. Mirror kho tệp đã mã hoá (`minioenc_live/`)

```
minioenc_live/
├── .index/
│   ├── chat-attachments.tsv
│   └── avatars.tsv
├── chat-attachments/attachments/2026/12/<uuid>.jpg.age
└── avatars/user/<baseKey>/sm.webp.age
```

Dòng chỉ mục (TSV, sắp theo objectKey):

```
<objectKey>\t<etag>\t<sha256 của file .age>\t<kích thước file .age>
```

- Object mới hoặc etag đổi ⇒ mã hoá lại, cập nhật dòng.
- Object không còn ⇒ xoá file `.age` + dòng.
- Không phải bản sao lưu: không bị dọn theo hạn lưu giữ, không đồng bộ riêng (snapshot mới là thứ đồng bộ).

## 3. Manifest (`manifest_<TS>.txt`)

```
# vivichat-backup v1 encrypted key-id=3f9a1c0b7d2e created=20261210-030000
<sha256>  <size>  pg_20261210-030000.sql.gz.age
<sha256>  <size>  config_20261210-030000.tar.gz.age
<sha256>  <size>  minioenc_20261210-030000/chat-attachments/attachments/2026/12/....jpg.age
...
```

- Hash là của **ciphertext** — kiểm được mà không cần khoá.
- `key-id` = 12 hex đầu `sha256(recipient)`.
- Thiếu dòng / thừa file / sai hash / sai kích thước ⇒ bản sao lưu **không toàn vẹn** (FR-006).

## 4. Khoá sao lưu (Backup key)

| Thuộc tính | Nơi ở | Ai thấy |
|---|---|---|
| Recipient `age1…` (mã hoá) | `.env` → `BACKUP_AGE_RECIPIENT` | máy chủ |
| Key ID | `.env` → `BACKUP_KEY_ID`, manifest, `key-history.log` | mọi người |
| Identity `AGE-SECRET-KEY-…` (giải mã) | `backup-key-<KEYID>.age` (khoá bằng mật khẩu) | **chỉ người giữ khoá**, ngoài máy chủ |

Vòng đời: `init` (tạo thế hệ 1) → `rotate` (tạo thế hệ mới; recipient cũ bị thay trong `.env`; file
identity cũ vẫn mở được các bản cũ) → hết hạn khi bản sao lưu cuối cùng dùng nó bị dọn.

Bất biến: identity dạng rõ chỉ tồn tại trong thư mục tạm `0700` của một lần `restore-prod.sh` và bị xoá
khi tiến trình thoát (kể cả lỗi). `check-protection.sh` báo Chưa đạt nếu thấy chuỗi `AGE-SECRET-KEY-`
trong thư mục cài đặt hoặc thư mục sao lưu.

## 5. Khoá mã hoá kho tệp

- `.env` → `MINIO_KMS_SECRET_KEY=vivichat-key:<base64 32 byte>` (sinh bằng `openssl rand -base64 32`).
- `.env` → `MINIO_ENCRYPT_AT_REST=1|0` (bản cài mới `1`, nâng cấp `0`).
- Nằm ngoài volume dữ liệu MinIO; đi theo `config_<TS>.tar.gz.age`.

## 6. File trạng thái vận hành

| File | Ghi bởi | Nội dung |
|---|---|---|
| `backups/.last-backup` | `backup-prod.sh` | `ts=… status=ok\|failed encrypted=1\|0 key_id=…` |
| `backups/.last-full-drill` | `restore-prod.sh --drill --key` | `ts=… backup=<TS> result=ok` |
| `backups/key-history.log` | `backup-key.sh` | `<ISO time>\t<init\|rotate>\t<key-id>\t<SUDO_USER>` |
| `backups/.backup.lock/` | `backup-prod.sh` | thư mục khoá chạy (`mkdir` nguyên tử) chứa `pid` của tiến trình giữ khoá |

## 7. Sự kiện kiểm toán (bổ sung vào `AuditAction`)

| Giá trị | Actor | Target | Outcome | Detail |
|---|---|---|---|---|
| `AUDIT_LOG_VIEWED` | admin | – | SUCCESS | `action=…; actor=…; target=…; from=…; to=…; offset=…; limit=…` (chỉ trường có giá trị) |
| `APP_RELEASE_PUBLISHED` | admin | – | SUCCESS | `platform=android; version=1.4.0 (140); minSupported=120; url=https://…` |
| `ADMIN_ACCESS_DENIED` | người gọi (không phải admin) | – | FAILURE | `POST /api/admin/users` |

Không cột mới, không migration (cột `action` là `varchar(64)` không ràng buộc giá trị). Chỉ **thêm** giá
trị enum, không đổi tên giá trị cũ.
