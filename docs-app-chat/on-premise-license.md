# Bản quyền on-premise (license dùng thử / có hạn)

Tài liệu vận hành cơ chế bản quyền cho bản cài đặt tại máy chủ khách hàng.
Mặc định của bản dùng thử là **30 ngày**.

## Mô hình

```
scripts/license_private.key   (KHÔNG nằm trong repo — nhà cung cấp giữ)
        │  ký RSA SHA256
        ▼
   license.key   ──mount──►  container backend  ──xác thực bằng──►  license_public.key
   (giao khách)                                                     (đóng gói trong JAR)
```

`license.key` có dạng `<payload JSON base64>.<chữ ký RSA base64>`, payload gồm:
`customerName`, `hardwareId`, `issuedAt`, `expiresAt`, `maxUsers`.

## Quản lý khoá ký — bắt buộc

- `scripts/license_private.key` là **khoá ký duy nhất**. Ai có nó tự cấp được license
  vĩnh viễn cho chính mình. Đã có trong `.gitignore`, nhưng **phải cất ở nơi khác**
  (password manager / két bí mật của tổ chức), không để trong thư mục làm việc lâu dài.
- `chat-backend/src/main/resources/license_public.key` là khoá công khai — **được** commit,
  bắt buộc phải commit, vì bản giao khách xác thực bằng chính file này trong JAR.
- Mất khoá riêng = phải sinh cặp mới và phát hành lại bản build cho mọi khách hàng.

Sinh cặp khoá mới (chỉ làm khi khởi tạo hoặc khi khoá cũ bị lộ):

```bash
openssl genrsa -out scripts/license_private.key 2048 && openssl rsa -in scripts/license_private.key -pubout -out chat-backend/src/main/resources/license_public.key
```

## Cấp license cho một khách hàng

```bash
python3 scripts/generate_license.py --customer "CongTyABC" --days 30
```

| Tham số | Ý nghĩa |
|---|---|
| `--customer` | Tên khách hàng, hiện trong log khi khởi động |
| `--days` | Số ngày hiệu lực (mặc định 30). Số **âm** tạo license đã hết hạn — để thử |
| `--minutes` | Cộng thêm số phút, để thử đúng mốc ranh giới (vd `--days 0 --minutes 2`) |
| `--hwid` | Khoá theo MAC máy chủ. Mặc định `*` = chạy mọi máy |
| `--max-users` | Số tài khoản tối đa, mặc định 200 (xem "Hạn mức người dùng"). `0` = không giới hạn |

Khách **mua đứt** (vd khách doanh nghiệp): cấp license 100 năm, không giới hạn người
dùng — không cần sửa mã hay tắt kiểm tra:

```bash
python3 scripts/generate_license.py --customer "CongTyABC" --days 36500 --max-users 0
```
| `--out` | File đầu ra, mặc định `license.key` ở thư mục gốc repo |

Về `--hwid`: chỉ dùng khi backend chạy trực tiếp trên host. Trong Docker, MAC là địa chỉ
ảo và đổi mỗi lần tạo lại network, nên khoá phần cứng sẽ tự làm hỏng bản cài của khách.
Với triển khai Docker hãy giữ `*`.

## Đóng gói và giao hàng

```bash
./scripts/package-on-premise.sh --domain chat.congtyabc.vn --customer "CongTyABC" --days 30
```

Kết quả là **một file duy nhất** `dist/app-chat-CongTyABC-<ngày>.run` — copy lên máy chủ
khách, chạy `sudo ./app-chat-CongTyABC-<ngày>.run` là hệ thống lên.

`--domain` bắt buộc: domain được ghi vào bản build web (`API_BASE_URL`,
`CENTRIFUGO_WS_URL`), `nginx.conf`, `docker-compose.yml` (`APP_STORAGE_PUBLIC_BASE_URL`
của cả backend lẫn sticker-seed) và `centrifugo-config/config.json` (`allowed_origins`).
Script dừng nếu còn sót domain mặc định trong bộ cài.

Script cũng tự sinh `license.key` khi có `--customer` mà chưa có file, và tự dừng nếu phát
hiện `license_private.key` lọt vào bộ cài.

Trên máy chủ khách, `install.sh` (chạy tự động từ file `.run`) sẽ: sinh `.env` với secret
ngẫu nhiên cho mọi khoá (giữ nguyên `LIVEKIT_API_KEY=app-chat-key` vì phải khớp webhook),
tạo chứng chỉ tự ký nếu chưa có SSL để nginx không chết, `docker load` toàn bộ image
offline rồi `docker compose up -d`. Chạy lại lần hai không ghi đè `.env` đang dùng.

## Hạn mức người dùng (`maxUsers`)

Mặc định **200 tài khoản**. Hạn mức được đọc từ license sau mỗi lần xác thực thành công
và áp dụng ở hai đường tạo tài khoản: người dùng tự đăng ký (`POST /api/auth/register`)
và admin tạo tài khoản (`POST /api/users`). Vượt hạn mức trả về:

```
403  { "error": "LICENSE_USER_LIMIT_REACHED", "message": "License hiện tại chỉ cho phép 200 người dùng và đã dùng hết. ..." }
```

Nguyên tắc đã chọn:

- **Chỉ chặn tạo tài khoản mới.** Nếu số tài khoản hiện có đã vượt hạn mức (khách gia hạn
  xuống gói nhỏ hơn), người đang dùng vẫn đăng nhập và làm việc bình thường — khoá cả hệ
  thống vì lý do thương mại là phạt sai đối tượng.
- **Tài khoản `admin` khởi tạo lúc boot không bị chặn**, nếu không hệ thống mới cài mà đã
  hết hạn mức sẽ không có đường vào. Nhưng nó **vẫn chiếm một chỗ**: `--max-users 200`
  nghĩa là tài khoản `admin` + 199 tài khoản khác.
- Hạn mức đếm **tổng số tài khoản** trong bảng `users`. App không xoá mềm user, nên vô hiệu
  hoá một tài khoản vẫn chiếm một chỗ; muốn giải phóng chỗ phải xoá hẳn tài khoản.
- Kiểm tra là "đếm rồi chèn", không khoá bảng: hai request đăng ký đúng lúc sát trần có thể
  cùng lọt qua và vượt 1 tài khoản. Chấp nhận được với một ràng buộc thương mại.

Nâng hạn mức = cấp license mới với `--max-users` lớn hơn (xem phần Gia hạn).

## Vòng đời một license

Backend kiểm tra lúc khởi động và lặp lại **mỗi 1 giờ**. Trạng thái đi qua 4 giai đoạn:

```
       còn > 7 ngày        còn ≤ 7 ngày        quá hạn, trong 7 ngày      hết ân hạn
          ACTIVE      →    EXPIRING_SOON   →          GRACE          →     REJECTED
      (không báo gì)     (banner vàng,        (banner đỏ, hệ thống     (mọi API trả 403,
                         đóng tạm được)       vẫn chạy bình thường)     popup chặn toàn app)
```

- **Cảnh báo sớm** bật khi còn ≤ 7 ngày. Người dùng đóng được banner, nhưng nó hiện lại
  ở lần mở app sau.
- **Ân hạn 7 ngày** sau ngày hết hạn: hệ thống chạy đầy đủ chức năng, banner đỏ không
  đóng được, đếm ngược tới ngày khoá. Mục đích là để quản trị viên kịp xin license mới
  thay vì cả công ty mất hệ thống lúc nửa đêm.
- Cả hai mốc (7 ngày cảnh báo, 7 ngày ân hạn) là **hằng số trong mã**, không phải cấu
  hình — nếu đặt được qua `.env` thì khách tự gia hạn vô thời hạn bằng một dòng config.

## Hành vi khi kiểm tra thất bại

Khi một trong các điều kiện sau xảy ra, backend **không tắt** mà chuyển sang trạng thái
**khoá**: mọi endpoint dưới `/api/` — kể cả `/api/auth/login` — trả về
`403 LICENSE_EXPIRED`. Nhờ vậy ứng dụng hiển thị được đúng lý do thay vì để người dùng
nhìn thấy một lỗi mất kết nối và tưởng hệ thống hỏng.

| Điều kiện | Có ân hạn? | Thông báo |
|---|---|---|
| Không có `license.key` | không | `Không tìm thấy file license tại: …` |
| Chữ ký sai / file bị sửa | không | `Không xác thực được license: …` |
| Quá `expiresAt` | **có, 7 ngày** | `… đã HẾT HẠN lúc … và hết cả thời gian ân hạn lúc …` |
| `hardwareId` không khớp máy | không | `Hardware ID không khớp — …` |
| Giờ hệ thống lùi > 1 giờ so với mốc đã ghi | không | `Phát hiện LÙI GIỜ HỆ THỐNG — …` |

Sai máy chủ và lùi giờ là dấu hiệu can thiệp nên **không được hưởng ân hạn** — chỉ việc
hết hạn bình thường mới có.

Tiến trình vẫn sống nên actuator ở cổng quản trị (8081) vẫn trả lời được — đội vận hành
phân biệt được "máy chủ chết" với "bản quyền hết hạn". Thay `license.key` hợp lệ rồi khởi
động lại là mở khoá; nếu không khởi động lại thì lượt kiểm tra kế tiếp (trong vòng 1 giờ)
cũng tự mở khoá.

Phía ứng dụng, mã `LICENSE_EXPIRED` kích hoạt một lớp phủ toàn màn hình: nền mờ, thông báo
rõ ràng và **chỉ một nút Thoát** — không có đường vòng nào để tiếp tục dùng
(`chat_frontend/lib/features/license/license_locked_gate.dart`).

## Trạng thái cho client — `GET /api/license/status`

Cần JWT; mọi người dùng đã đăng nhập đều đọc được (hết hạn là cả hệ thống ngừng phục vụ,
nên ai cũng nên biết trước). Endpoint này chỉ dùng cho giai đoạn cảnh báo — khi đã bị khoá
thì chính nó cũng trả `403 LICENSE_EXPIRED` như mọi API khác.

```json
{
  "enforced": true,
  "status": "EXPIRING_SOON",
  "customerName": "CongTyABC",
  "expiresAt": "2026-09-03T04:35:03Z",
  "graceEndsAt": "2026-09-10T04:35:03Z",
  "daysUntilExpiry": 5,
  "daysUntilShutdown": 12,
  "maxUsers": 200,
  "currentUsers": 37
}
```

`enforced: false` nghĩa là bản cài chạy từ mã nguồn — client không hiển thị gì.
Frontend dùng endpoint này để vẽ dải cảnh báo trên cùng màn hình
(`chat_frontend/lib/features/license/`).

## Gia hạn

```bash
python3 scripts/generate_license.py --customer "CongTyABC" --days 365
```

Chép `license.key` mới đè lên file cũ trong thư mục triển khai của khách rồi:

```bash
docker compose restart backend
```

## Chống gian lận đã có

- **Chữ ký RSA-2048/SHA-256**: sửa hạn dùng trong payload là chữ ký hỏng ngay.
- **Khoá công khai chỉ đọc từ classpath**: không thể thay bằng khoá của khách để tự ký.
  Nhánh đọc file `license_public.key` cạnh thư mục chạy đã bị gỡ bỏ — không mở lại.
- **Không có cờ tắt kiểm tra**: bản quyền được thực thi khi và chỉ khi ứng dụng chạy từ
  JAR đã đóng gói. Không có property/biến môi trường nào tắt được, vì `.env` nằm trong
  tay khách hàng. Chạy từ mã nguồn (`mvn spring-boot:run`, test suite) thì bỏ qua.
- **Chống lùi giờ**: mốc hoạt động gần nhất ghi vào bảng `system_license_audit`
  (migration V57); giờ máy chủ lùi quá 1 giờ so với mốc đó bị coi là gian lận.

## Hạn chế đã biết

- **Trạng thái làm mới mỗi 1 giờ ở backend và mỗi lần mở app ở client.** Vừa thay
  license mới thì banner có thể còn hiện tới lần kiểm tra kế tiếp — restart backend
  để cập nhật ngay.
- **Chống lùi giờ có thể qua mặt** nếu khách có quyền truy cập CSDL
  (`UPDATE system_license_audit`). Đây là ràng buộc cố hữu của mô hình on-premise.
