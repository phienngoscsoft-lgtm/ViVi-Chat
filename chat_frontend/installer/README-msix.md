# Đóng gói bản Windows của ViVi Chat thành file MSIX

MSIX là định dạng cài đặt hiện đại của Windows (thay cho .exe/.msi). Cấu hình đã
đặt sẵn ở block `msix_config` trong `pubspec.yaml`. Lệnh chạy **trên máy Windows**.

> ⚠️ **Đọc phần "Ký số & việc khách phải làm" trước khi chọn MSIX cho bản dùng thử.**
> Khác với Inno Setup (khách chỉ bấm *Run anyway*), MSIX **bắt buộc được ký số**, và
> nếu ký bằng chứng chỉ tự tạo (self-signed) thì **khách phải cài chứng chỉ đó vào máy
> trước khi cài được app**. Đây là bước phiền hơn hẳn — cân nhắc kỹ.

---

## Cách nhanh nhất (test trên máy mình)

```bat
flutter pub add dev:msix
dart run msix:create
```

(Cấu hình `msix_config` đã có sẵn trong `pubspec.yaml`; chỉ cần thêm package `msix`
vào dev_dependencies bằng lệnh trên khi bạn muốn dùng MSIX.)

`msix:create` sẽ tự chạy `flutter build windows --release` (kèm
`--dart-define-from-file=env/prod.json` đã khai trong `windows_build_args` → trỏ
đúng backend prod), rồi đóng gói + ký bằng **test certificate self-signed** tự sinh,
và **tự cài chứng chỉ đó vào máy đang build**. Vì thế trên chính máy bạn, mở file
`.msix` là cài được ngay để kiểm thử.

Kết quả: `installer/dist/ViViChat-1.0.0.msix`.

---

## Ký số & việc khách phải làm (QUAN TRỌNG)

MSIX không cho cài nếu không được ký bởi chứng chỉ mà máy **tin tưởng**. Có 3 hướng:

| Hướng | Khách phải làm gì | Hợp với |
|-------|-------------------|---------|
| **Self-signed (tự tạo)** | Cài file chứng chỉ `.cer` vào "Trusted People" rồi mới cài `.msix` | Dùng thử nội bộ, số máy ít |
| **Chứng chỉ code-signing mua** (DigiCert/Sectigo…) | Không phải làm gì, cài thẳng | Phát hành rộng |
| **Microsoft Store** | Cài từ Store, không cần chứng chỉ | Phát hành công khai |

Cho bản **dùng thử**, thường chọn self-signed. Quy trình:

### 1. Tạo một chứng chỉ self-signed cố định (làm một lần)

Dùng cố định để mọi bản phát hành có **cùng chữ ký** → khách chỉ cài chứng chỉ 1 lần.

#### Trên macOS / Linux (openssl)

Cần OpenSSL **thật**, không phải LibreSSL mà macOS cài sẵn — LibreSSL không có
`-addext` nên không gắn được EKU Code Signing, và chứng chỉ thiếu EKU đó thì
signtool từ chối ký.

```bash
brew install openssl@3            # nếu chưa có
OSSL="$(brew --prefix openssl@3)/bin/openssl"

cd chat_frontend

# Chứng chỉ + khoá, hạn 5 năm (1825 ngày). CN phải khớp msix_config.publisher.
$OSSL req -x509 -newkey rsa:4096 -sha256 -days 1825 -nodes \
  -keyout installer/sync-cert.key -out installer/sync-cert.crt \
  -subj "/CN=SYNC" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "basicConstraints=critical,CA:FALSE"

# .pfx để KÝ. Bắt buộc dùng PBE cũ: OpenSSL 3 mặc định mã hoá AES-256 mà
# CryptoAPI của Windows không đọc được → signtool báo "invalid password".
$OSSL pkcs12 -export -out installer/sync-cert.pfx \
  -inkey installer/sync-cert.key -in installer/sync-cert.crt \
  -passout pass:MatKhauCuaBan \
  -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg sha1

# .cer (DER) để GỬI KHÁCH cài vào Trusted People.
$OSSL x509 -in installer/sync-cert.crt -outform DER -out installer/sync-cert.cer

rm installer/sync-cert.key installer/sync-cert.crt   # đã nằm trong .pfx
```

Kiểm tra lại trước khi dùng:

```bash
$OSSL pkcs12 -in installer/sync-cert.pfx -passin pass:MatKhauCuaBan -nokeys -clcerts -legacy \
  | $OSSL x509 -noout -subject -enddate -ext extendedKeyUsage
# subject=CN=SYNC / notAfter=... / X509v3 Extended Key Usage: Code Signing
```

#### Trên Windows (PowerShell)

```powershell
# Subject phải khớp field publisher của chứng chỉ; nhớ đúng chuỗi CN này.
# -NotAfter: mặc định chứng chỉ chỉ sống 1 năm — hết hạn thì không ký được bản
# mới và khách phải cài lại .cer. Đặt 5 năm ngay từ đầu cho đỡ vướng.
$cert = New-SelfSignedCertificate -Type Custom -Subject "CN=SYNC" `
  -KeyUsage DigitalSignature -FriendlyName "SYNC Trial Cert" `
  -CertStoreLocation "Cert:\CurrentUser\My" `
  -NotAfter (Get-Date).AddYears(5) `
  -TextExtension @("2.5.29.37={text}1.3.6.1.5.5.7.3.3", "2.5.29.19={text}")

# Xuất .pfx (dùng để KÝ — giữ bí mật, đặt mật khẩu):
$pwd = ConvertTo-SecureString -String "DoiMatKhauNay" -Force -AsPlainText
Export-PfxCertificate -Cert "Cert:\CurrentUser\My\$($cert.Thumbprint)" `
  -FilePath "installer\sync-cert.pfx" -Password $pwd

# Xuất .cer (gửi cho KHÁCH để họ cài vào Trusted People):
Export-Certificate -Cert "Cert:\CurrentUser\My\$($cert.Thumbprint)" `
  -FilePath "installer\sync-cert.cer"
```

> ⚠️ **KHÔNG commit `sync-cert.pfx`** (chứa khoá bí mật). Thêm vào `.gitignore`.
> File `.cer` thì công khai được — nó chỉ để khách tin chữ ký.

### 2. Khai báo publisher trong `pubspec.yaml`

Thêm vào `msix_config` một dòng khớp tuyệt đối với `-Subject` ở bước 1:

```yaml
  publisher: CN=SYNC
```

> ⚠️ **Không điền `certificate_password` vào `pubspec.yaml`** — file này được commit,
> mà quy ước bảo mật của repo cấm commit secret. Truyền mật khẩu qua dòng lệnh ở
> bước 3 thay vì ghi vào file.

### 3. Build bản giao khách

Chỉ chạy được **trên Windows** (cần signtool + toolchain Flutter Windows). Không có
máy Windows thì bỏ qua bước này và dùng GitHub Actions ở mục dưới.

```bat
dart run msix:create ^
  --certificate-path installer/sync-cert.pfx ^
  --certificate-password MatKhauCuaBan ^
  --install-certificate false
```

`--install-certificate false`: mặc định package `msix` **hỏi tương tác** có cài
chứng chỉ vào máy đang build không. Trên máy cá nhân thì trả lời tay cũng được,
nhưng trên CI câu hỏi này sẽ treo job.

Gửi cho khách **2 file**: `ViViChat-1.0.0.msix` và `sync-cert.cer`.

### 4. Hướng dẫn khách cài (một lần cho chứng chỉ, sau đó chỉ cài app)

1. Chuột phải `sync-cert.cer` → **Install Certificate**.
2. Chọn **Local Machine** → Next (bấm Yes ở UAC).
3. Chọn **Place all certificates in the following store** → **Browse** →
   **Trusted People** → OK → Next → Finish.
4. Giờ mở `ViViChat-1.0.0.msix` → bấm **Install**. Xong.

Các bản cập nhật sau chỉ cần gửi lại file `.msix` mới (chứng chỉ đã tin từ trước).

### 5. Ra bản mới

Tăng `msix_version` trong `pubspec.yaml` (bắt buộc đủ **4 số**, vd `1.0.1.0`) rồi
chạy lại lệnh ở bước 3 với đúng file `.pfx` cũ. Chữ ký không đổi → khách chỉ mở
file `.msix` mới và cài đè, không phải làm gì với chứng chỉ.

---

## Build MSIX qua GitHub Actions

Workflow `.github/workflows/build-windows-msix.yml` chạy sẵn trên runner
`windows-latest` — **không cần máy Windows riêng**. Chạy bằng tay từ tab Actions
(`workflow_dispatch`), không tự chạy theo push để không đụng pipeline Inno Setup.

### Cấu hình một lần

Đưa chứng chỉ vào **Settings → Secrets and variables → Actions**:

```bash
base64 -i chat_frontend/installer/sync-cert.pfx | pbcopy   # macOS
```

| Secret | Giá trị |
|--------|---------|
| `MSIX_PFX_BASE64` | nội dung `.pfx` đã encode base64 (lệnh trên) |
| `MSIX_PFX_PASSWORD` | mật khẩu đặt khi xuất `.pfx` |

Commit `installer/sync-cert.cer` vào repo (file này công khai được) để workflow
đính kèm nó vào release — khách cần cả 2 file.

### Chạy

Actions → **Build Windows MSIX** → **Run workflow**. Kết quả nằm ở GitHub Release
tag `windows-msix-<số run>`, gồm `ViViChat-1.0.0-build<N>.msix` và `sync-cert.cer`.

Job sẽ dừng ngay ở bước đầu nếu thiếu secret, thay vì build ~10 phút rồi mới fail
ở bước ký.

---

## So với bản Inno Setup (.exe)

| | MSIX | Inno Setup (.exe) — `installer/README.md` |
|---|---|---|
| Khách cài | Phải cài chứng chỉ trước (self-signed) | Bấm *Run anyway* rồi Install |
| Cập nhật | Sạch, tự quản lý phiên bản | Cài đè bản mới |
| Gỡ cài | Rất sạch (sandbox) | Qua Control Panel |
| Độ phiền cho "dùng thử" | Cao hơn | Thấp hơn |

Nếu chỉ để khách **dùng thử nhanh**, bản `.exe` Inno Setup thường nhẹ nhàng hơn.
MSIX hợp khi bạn hướng tới phát hành chuẩn/qua Store về sau.
