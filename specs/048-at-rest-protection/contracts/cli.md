# Contract — Công cụ dòng lệnh vận hành (048)

Mọi script chạy từ thư mục cài đặt (nơi có `.env`), thường bằng `sudo`. Không script nào in khoá,
mật khẩu hay giá trị bí mật ra màn hình/log (FR-008). Mã thoát `0` = thành công, khác `0` = thất bại.

## `scripts/backup-key.sh` (mới)

| Lệnh | Hành vi |
|---|---|
| `init` | Chỉ chạy khi chưa có khoá. Sinh cặp khoá age; hỏi mật khẩu người giữ khoá (do `age -p` hỏi 2 lần; để trống thì `age` sinh cụm mật khẩu mạnh và in ra); ghi `backup-key-<KEYID>.age` vào thư mục được chỉ định (`--out DIR`, mặc định thư mục hiện tại); ghi `BACKUP_AGE_RECIPIENT`, `BACKUP_KEY_ID` vào `.env`; thêm dòng `init` vào `backups/key-history.log`; buộc người vận hành gõ `DA CAT KHOA` sau khi đã chép file ra ngoài; cuối cùng **xoá** file `.age` khỏi máy chủ nếu nó nằm trong thư mục cài đặt. |
| `rotate` | Như `init` nhưng chạy khi đã có khoá; dòng `rotate` trong `key-history.log`. Bản sao lưu cũ vẫn mở bằng khoá cũ. |
| `status` | In key ID hiện tại, ngày tạo, số bản sao lưu theo từng key ID, số bản dạng rõ còn lại. |
| `purge-plaintext` | Liệt kê mọi bản sao lưu dạng rõ (`pg_*.sql.gz`, `config_*.tar.gz`, `minio_*`, `minio_live`, `full_*.tar` không có manifest) và chỉ xoá sau khi gõ `XOA BAN RO`. Không đụng đích đồng bộ ngoài máy chủ (in hướng dẫn tự xoá ở đó). |

Lỗi: thiếu `age`/`age-keygen` → hướng dẫn `apt install -y age`; `init` khi đã có khoá → gợi ý `rotate`.

## `scripts/backup-prod.sh` (sửa)

Không đổi cách gọi (`[BACKUP_DIR]`, `--bundle`).

- `BACKUP_AGE_RECIPIENT` có giá trị ⇒ chế độ mã hoá (bố cục ở data-model §1); sai định dạng ⇒ dừng **trước khi**
  ghi gì, mã thoát 1, cảnh báo.
- Không có ⇒ chế độ dạng rõ như cũ + `send-alert.sh "Bản sao lưu CHƯA được mã hoá"` mỗi lần chạy.
- Thất bại bất kỳ bước nào ⇒ xoá `*.partial`, ghi `.last-backup status=failed`, `send-alert.sh`, mã thoát 1.
- Đang có lần sao lưu khác giữ khoá ⇒ in cảnh báo, mã thoát 0, không làm gì.
- Kết thúc chế độ mã hoá bằng kiểm nhanh manifest; còn bản dạng rõ cũ ⇒ cảnh báo kèm lệnh `purge-plaintext`.
- Đồng bộ ra ngoài ở chế độ mã hoá: chỉ `*.age`, `manifest_*`, `minioenc_<TS>/`, `full_*.tar` có manifest,
  `key-history.log`.

## `scripts/restore-prod.sh` (sửa)

| Cách gọi | Bản mã hoá | Bản dạng rõ cũ |
|---|---|---|
| (không cờ) — diễn tập | Không có `--key`: chỉ **kiểm toàn vẹn đầy đủ** (không giải mã), báo rõ "cần --key để diễn tập đầy đủ". Có `--key`: kiểm toàn vẹn → kiểm khoá → nạp DB tạm + bucket tạm → đối chiếu → dọn → ghi `.last-full-drill`. | Như cũ + cảnh báo không mã hoá |
| `--verify` | Kiểm toàn vẹn đầy đủ, không cần khoá | Kiểm đủ cặp file |
| `--apply --key FILE` | Kiểm toàn vẹn + khoá **trước** khi dừng backend/xoá DB; rồi khôi phục như cũ | Như cũ + cảnh báo |
| `--list` | Thêm cột `mã hoá ✓/✗` và key ID | — |

- `--key FILE`: file `backup-key-<KEYID>.age` (hỏi mật khẩu) hoặc file identity dạng rõ (chỉ dùng cho test).
  Identity giải mã vào thư mục tạm `0700`, xoá khi thoát.
- Lỗi khoá: `LỖI: khoá không mở được bản sao lưu này (bản cần key-id X, khoá đưa vào là Y).` — mã thoát 2,
  không đụng dữ liệu.
- Lỗi toàn vẹn: `LỖI: bản sao lưu <TS> không toàn vẹn — <n> mục sai: …` — mã thoát 3, không đụng dữ liệu.

## `scripts/encrypt-file-store.sh` (mới)

- Bật mã hoá mặc định của hai bucket (`mc encrypt set sse-s3`), đặt `MINIO_ENCRYPT_AT_REST=1` trong `.env`.
- Duyệt từng object; object chưa mã hoá ⇒ chép đè tại chỗ với `--enc-s3`. In tiến độ `n/N` mỗi 100 object
  và tổng kết. Chạy lại an toàn: object đã mã hoá bị bỏ qua.
- Thiếu `MINIO_KMS_SECRET_KEY` hoặc MinIO chưa nạp khoá ⇒ dừng, hướng dẫn `docker compose up -d minio`.
- Chép đè để lại bản dạng rõ cũ trong thùng rác nội bộ của MinIO (`.minio.sys/tmp/.trash`) tới khi
  được dọn; script in lệnh `docker compose … restart minio` để dọn ngay (e2e đã kiểm chứng).

## `scripts/check-protection.sh` (mới)

```
Kiểm tra bảo vệ dữ liệu — <hostname> — <thời điểm>
  ✓ Khoá sao lưu            key-id 3f9a1c0b7d2e, không có khoá giải mã trên máy chủ
  ✗ Bản sao lưu gần nhất    thất bại lúc 2026-12-10 03:00
      → xem /var/log/chat-backup.log rồi chạy: sudo ./scripts/backup-prod.sh
  ...
Kết quả: 6/8 Đạt
```

- `--json`: `{"passed":6,"total":8,"items":[{"id":"backup_key","ok":true,"detail":"…","fix":null},…]}`
- Mã thoát: `0` mọi mục Đạt, `1` có mục Chưa đạt.
- ID các mục: `backup_key`, `last_backup`, `offsite`, `disk_encryption`, `file_store_encryption`,
  `default_secrets`, `admin_ports`, `full_drill`.

## `scripts/setup-backup.sh` (sửa)

- Kiểm/cài `age` (apt) trên máy chủ. Khoá đã bật mà không cài được `age` ⇒ dừng.
- Cài mới (chưa có `BACKUP_AGE_RECIPIENT` và chưa có bản sao lưu nào): bắt buộc chạy `backup-key.sh init`
  (cờ `--no-key` để bỏ qua bị từ chối). Bản nâng cấp: không ép, in cảnh báo + lệnh `init`.
- Cron diễn tập hằng tháng giữ nguyên lệnh `restore-prod.sh`: bản mã hoá mà không có `--key` thì
  tự dừng ở mức kiểm toàn vẹn đầy đủ (máy chủ không có khoá giải mã); bản dạng rõ diễn tập như cũ.
- Cuối cùng chạy `check-protection.sh` (không làm setup thất bại).
