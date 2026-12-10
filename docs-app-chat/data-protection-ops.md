# Bảo vệ dữ liệu lưu trữ — hướng dẫn vận hành

Tài liệu cho người vận hành bản cài on-premise (feature 048). Mục tiêu: dữ liệu nằm trên đĩa,
trong bản sao lưu và ở nơi đồng bộ bên ngoài đều **không đọc được** nếu bị lấy mất, và mọi
thao tác quản trị đều **để lại dấu vết**.

| Lớp | Bảo vệ khỏi | Công cụ |
|---|---|---|
| Mã hoá bản sao lưu (khoá tách đôi) | Lộ thư mục sao lưu, NAS, cloud; cả kẻ đã chiếm máy chủ cũng không mở được bản cũ | `scripts/backup-key.sh`, `backup-prod.sh`, `restore-prod.sh` |
| Mã hoá kho tệp khi lưu | Lấy được đĩa/volume chứa tệp đính kèm | `scripts/encrypt-file-store.sh` |
| Mã hoá ổ đĩa (LUKS) | Mất ổ cứng, VPS bị chụp ổ đĩa | Hệ điều hành — xem mục 6 |
| Nhật ký kiểm toán | Quản trị viên lạm quyền, dò quyền | Màn Nhật ký kiểm toán (API `/api/audit-events`) |
| Kiểm tra bảo vệ | Quên bật, cấu hình trôi theo thời gian | `scripts/check-protection.sh` |

Mọi lệnh chạy trong thư mục cài đặt (thường `/opt/app-chat`) bằng `sudo`.

## 1. Vai trò và quyền

Tách người để không một ai một mình vừa lấy được dữ liệu vừa xoá được dấu vết.

| Vai trò | Được làm | Không được làm |
|---|---|---|
| **Quản trị viên ứng dụng** (tài khoản ADMIN trong app) | Quản lý người dùng, xem nhật ký kiểm toán, công bố bản cập nhật app | Đăng nhập máy chủ; giữ khoá sao lưu |
| **Người vận hành máy chủ** (SSH, `sudo`, Docker) | Cài đặt, nâng cấp, chạy sao lưu, chạy `check-protection.sh` | Giữ khoá GIẢI MÃ bản sao lưu; sửa/xoá bảng `audit_events` |
| **Người giữ khoá sao lưu** (≥ 2 người, ví dụ Giám đốc + Trưởng phòng CNTT) | Cất file khoá + mật khẩu; có mặt khi tạo/thay khoá, diễn tập đầy đủ, khôi phục thật | Một mình truy cập máy chủ sản xuất |
| **Quản trị cơ sở dữ liệu** (nếu có) | Truy cập Postgres khi sự cố, có người thứ hai chứng kiến | Truy cập thường xuyên; xoá nhật ký kiểm toán |

Nguyên tắc:

- Tài khoản ADMIN trong app và tài khoản SSH máy chủ là **hai người khác nhau** khi tổ chức đủ người.
- Postgres (5432), Redis (6379), MinIO (9000/9001) **chỉ** nghe trên `127.0.0.1` — `check-protection.sh`
  kiểm điều này. Cần vào giao diện MinIO thì dùng đường hầm SSH: `ssh -L 9001:127.0.0.1:9001 <máy chủ>`.
- Mỗi người dùng SSH bằng khoá riêng, không dùng chung tài khoản `root`: `SUDO_USER` được ghi vào
  `backups/key-history.log` khi tạo/thay khoá.

## 2. Khoá sao lưu — ai giữ, giữ thế nào

Khoá sao lưu là **cặp khoá tách đôi**:

- **Khoá mã hoá** (`BACKUP_AGE_RECIPIENT=age1…` trong `.env`): nằm trên máy chủ, chỉ dùng để khoá.
  Bị lộ cũng không sao — nó không mở được gì.
- **Khoá giải mã** (file `backup-key-<key-id>.age`, đã khoá bằng mật khẩu): **không bao giờ nằm trên
  máy chủ**. Chỉ người giữ khoá có, và chỉ mang tới khi diễn tập đầy đủ hoặc khôi phục.

### Tạo khoá lần đầu

```bash
sudo ./scripts/backup-key.sh init --out /tmp
```

1. Người giữ khoá đặt mật khẩu (`age` hỏi 2 lần; để trống thì `age` sinh một cụm mật khẩu mạnh và
   in ra — chép lại ngay).
2. Chép file `backup-key-<key-id>.age` ra **ít nhất hai nơi tách biệt, ngoài máy chủ**, ví dụ:
   - USB mã hoá cất trong két công ty;
   - trình quản lý mật khẩu của tổ chức (Bitwarden, 1Password…), mục chỉ người giữ khoá xem được.
3. Cất **mật khẩu ở nơi khác với file khoá** (ví dụ phong bì niêm phong trong két khác, hoặc mục
   riêng trong trình quản lý mật khẩu).
4. Gõ `DA CAT KHOA`. Script ghi khoá mã hoá vào `.env` rồi xoá file khoá giải mã khỏi máy chủ nếu nó
   nằm trong thư mục cài đặt; nằm ở nơi khác (như `/tmp`) thì script nhắc tự xoá.

> ⚠️ Thiếu file khoá **hoặc** thiếu mật khẩu thì **không ai** — kể cả nhà cung cấp phần mềm — mở được
> bản sao lưu. Đây là chủ đích của thiết kế, không phải lỗi.

Kiểm tra: `sudo ./scripts/backup-key.sh status`.

### Bản sao lưu dạng rõ cũ

Bản tạo trước khi có khoá vẫn nằm trong `backups/` tới khi hết hạn lưu giữ. Sau khi đã có ít nhất
một bản mã hoá diễn tập thành công:

```bash
sudo ./scripts/backup-key.sh purge-plaintext      # gõ XOA BAN RO để xác nhận
```

Lệnh này **không** đụng tới NAS/cloud — tự xoá ở đó các file `pg_*.sql.gz`, `config_*.tar.gz`,
thư mục `minio_*` và `full_*.tar` không có `manifest_` đi kèm.

## 3. Thay khoá

Thay khoá định kỳ (đề xuất mỗi năm) và **ngay** khi nghi khoá giải mã bị lộ:

```bash
sudo ./scripts/backup-key.sh rotate --out /tmp
```

- Bản sao lưu từ lần chạy kế tiếp dùng khoá mới.
- Bản cũ **vẫn mở bằng khoá cũ** — giữ file khoá cũ (và mật khẩu của nó) tới khi bản cuối cùng dùng
  nó hết hạn lưu giữ (mặc định 14 ngày, cộng thời gian giữ ở NAS/cloud).
- `status` cho biết còn bao nhiêu bản theo từng key-id; hết bản của key-id cũ mới huỷ khoá cũ.
- Nếu khoá cũ bị lộ: sau khi thay, xoá luôn các bản cũ (cả ở NAS/cloud) thay vì đợi hết hạn.

## 4. Khi người giữ quyền nghỉ việc

Trong ngày cuối làm việc của người đó:

| Người nghỉ là | Việc cần làm |
|---|---|
| Người giữ khoá sao lưu | `backup-key.sh rotate` với người giữ khoá mới; thu hồi bản sao file khoá người cũ đang giữ; xoá bản sao lưu dùng khoá cũ khi không còn cần |
| Người vận hành máy chủ | Xoá khoá SSH của họ khỏi `~/.ssh/authorized_keys`; đổi mật khẩu `sudo`; xem `sudo ./scripts/check-protection.sh` |
| Quản trị viên ứng dụng | Khoá tài khoản trong màn Quản lý người dùng (ghi `USER_DEACTIVATED`); kiểm tra trong Nhật ký kiểm toán các thao tác gần đây của họ |
| Người biết bí mật trong `.env` (DB, MinIO, JWT…) | Đổi các bí mật đó (`openssl rand -hex 32`), khởi động lại dịch vụ. **Không** đổi `MINIO_KMS_SECRET_KEY` — đổi là mất mọi tệp đã mã hoá |

## 5. Diễn tập khôi phục

| Loại | Ai chạy | Khi nào | Lệnh |
|---|---|---|---|
| Kiểm toàn vẹn | Tự động (cron 04:00 mùng 1) | Hằng tháng | `restore-prod.sh` — bản mã hoá không có khoá thì băm lại mọi file theo manifest |
| **Diễn tập đầy đủ** | Người giữ khoá + người vận hành | **Ít nhất 3 tháng/lần**, và sau mỗi lần thay khoá | `sudo ./scripts/restore-prod.sh --key /media/usb/backup-key-<key-id>.age` |

Diễn tập đầy đủ giải mã vào database và bucket **tạm**, đối chiếu với dữ liệu đang chạy, kiểm gói cấu
hình có `.env` + `license.key`, rồi tự dọn sạch — kể cả khoá giải mã tạm. Thành công thì ghi
`backups/.last-full-drill`; quá 90 ngày `check-protection.sh` báo Chưa đạt.

Mã thoát giúp đọc kết quả: `0` dùng được · `2` khoá không mở được bản này · `3` bản không toàn vẹn
(bị sửa hoặc hỏng — **không** khôi phục bản này, chọn bản khác bằng `--list`).

Khôi phục thật: xem [deploy-runbook-onprem.md](deploy-runbook-onprem.md) mục H4b, thêm `--key <file khoá>`.
Script kiểm toàn vẹn và khoá **trước** khi dừng backend hay xoá gì.

## 6. Mã hoá ổ đĩa khi dựng máy chủ mới

Mã hoá ổ đĩa do hệ điều hành làm, nên phải quyết **lúc cài hệ điều hành** — làm sau rất tốn công.

- **Máy chủ vật lý / VM tự quản**: khi cài Ubuntu Server chọn *Use an entire disk* → *Set up this
  disk as an LVM group* → **Encrypt the LVM group with LUKS**. Cất passphrase LUKS như khoá sao lưu
  (mục 2). Máy khởi động lại cần người nhập passphrase — hoặc dùng mở khoá qua mạng (`clevis` + Tang)
  nếu máy đặt ở phòng máy không người trực.
- **Ổ dữ liệu riêng** (cài Docker data-root và `backups/` lên ổ thứ hai):
  ```bash
  sudo cryptsetup luksFormat /dev/sdb
  sudo cryptsetup open /dev/sdb data_crypt
  sudo mkfs.ext4 /dev/mapper/data_crypt
  # khai báo trong /etc/crypttab và /etc/fstab, gắn vào /var/lib/docker (hoặc đặt "data-root"
  # trong /etc/docker/daemon.json) và thư mục cài đặt
  ```
- **VPS thuê**: đa số nhà cung cấp mã hoá ổ phía họ (không bảo vệ khỏi chính nhà cung cấp). Bật tuỳ
  chọn mã hoá ổ đĩa của nhà cung cấp nếu có; dữ liệu nhạy cảm thì thuê máy có hỗ trợ LUKS.

`check-protection.sh` kiểm tầng `crypt` dưới thư mục dữ liệu Docker và thư mục sao lưu.

## 7. Mã hoá kho tệp khi lưu

Bản cài mới đã bật sẵn (`MINIO_ENCRYPT_AT_REST=1`). Bản nâng cấp từ trước 048:

```bash
sudo docker compose -f docker-compose.prod.yml up -d minio   # nạp MINIO_KMS_SECRET_KEY mà bộ cài vừa sinh
sudo ./scripts/encrypt-file-store.sh                          # bật mã hoá mặc định + mã hoá tệp có sẵn
sudo docker compose -f docker-compose.prod.yml restart minio  # dọn bản dạng rõ cũ trong thùng rác nội bộ MinIO
```

Người dùng không thấy khác biệt. Script chạy lại an toàn — tệp đã mã hoá được bỏ qua.

> ⚠️ `MINIO_KMS_SECRET_KEY` **không bao giờ được đổi hay xoá**: mất nó là mất mọi tệp đã mã hoá. Nó có
> trong gói cấu hình của mọi bản sao lưu (đã mã hoá bằng khoá sao lưu), nên giữ khoá sao lưu cẩn thận
> cũng là giữ khoá này.

## 8. Kiểm tra bảo vệ

```bash
sudo ./scripts/check-protection.sh          # bảng Đạt/Chưa đạt, mỗi mục chưa đạt kèm lệnh khắc phục
sudo ./scripts/check-protection.sh --json   # cho giám sát tự động
```

8 mục: khoá sao lưu (và không có khoá giải mã nằm trên máy chủ) · bản sao lưu gần nhất thành công, đã
mã hoá, ≤ 26 giờ · có đích ngoài máy chủ · ổ đĩa mã hoá · kho tệp mã hoá khi lưu · không còn bí mật
mẫu/ngắn · cổng quản trị chỉ nghe nội bộ · diễn tập đầy đủ ≤ 90 ngày. `setup-backup.sh` chạy nó ở cuối.

## 9. Giới hạn đã biết

- **Khoá mã hoá là công khai.** Kẻ đã chiếm máy chủ có thể thay bản sao lưu *mới* bằng dữ liệu giả
  mã hoá đúng định dạng (manifest không được ký). Bản *cũ* thì không đọc được. Lớp phòng thủ: đích
  ngoài máy chủ giữ lịch sử bất biến (snapshot NAS, object lock của S3) — bật nếu đích hỗ trợ.
- **Máy chủ đang chạy vẫn đọc được dữ liệu hiện hành** — đó là cách ứng dụng hoạt động. Mã hoá lưu
  trữ bảo vệ dữ liệu *bị lấy ra khỏi* máy chủ, không bảo vệ khỏi người đang điều khiển máy chủ;
  lớp đó là phân quyền (mục 1) và nhật ký kiểm toán.
- **Cơ sở dữ liệu không mã hoá theo cột** — để giữ tìm kiếm toàn văn. Bảo vệ ở mức ổ đĩa (mục 6) và
  bản sao lưu.
- Nhật ký kiểm toán nằm trong chính cơ sở dữ liệu; người có quyền DB trực tiếp vẫn sửa được. Đẩy
  nhật ký ra hệ thống SIEM bên ngoài nằm ngoài phạm vi 048.
