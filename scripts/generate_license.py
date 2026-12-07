#!/usr/bin/env python3
import json
import base64
import argparse
import subprocess
import datetime
import os
import sys

def main():
    parser = argparse.ArgumentParser(description="Tạo file license.key cho sản phẩm On-Premise")
    parser.add_argument("--customer", required=True, help="Tên khách hàng (VD: CongTyABC)")
    parser.add_argument("--days", type=int, default=30,
                        help="Số ngày sử dụng (mặc định 30). Số ÂM tạo license đã hết hạn — dùng để thử")
    parser.add_argument("--minutes", type=int, default=0,
                        help="Cộng thêm số phút vào hạn dùng. Dùng để thử mốc ranh giới, "
                             "vd --days 0 --minutes 2 là license hết hạn sau 2 phút")
    parser.add_argument("--hwid", default="*", help="Hardware ID (MAC address). Mặc định '*' cho mọi phần cứng")
    parser.add_argument("--max-users", type=int, default=200,
                        help="Số tài khoản tối đa hệ thống được phép tạo (mặc định 200). "
                             "0 = không giới hạn — dùng cho khách mua đứt")
    parser.add_argument("--key", default="scripts/license_private.key", help="Đường dẫn tới RSA Private Key")
    parser.add_argument("--out", default="license.key", help="File đầu ra (mặc định license.key)")

    args = parser.parse_args()

    if not os.path.exists(args.key):
        print(f"LỖI: Không tìm thấy Private Key tại {args.key}")
        sys.exit(1)

    # Backend coi maxUsers = null là không giới hạn (LicenseSeatGuard bỏ qua kiểm tra).
    max_users = args.max_users if args.max_users > 0 else None

    now = datetime.datetime.now(datetime.timezone.utc)
    expires = now + datetime.timedelta(days=args.days, minutes=args.minutes)

    # Đưa định dạng ISO-8601 khớp với Instant trong Spring Boot
    payload = {
        "customerName": args.customer,
        "hardwareId": args.hwid,
        "issuedAt": now.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "expiresAt": expires.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "maxUsers": max_users
    }

    payload_json = json.dumps(payload, separators=(',', ':')).encode('utf-8')
    payload_b64 = base64.b64encode(payload_json).decode('utf-8')

    # Ký RSA SHA256 bằng openssl CLI
    proc = subprocess.Popen(
        ["openssl", "dgst", "-sha256", "-sign", args.key],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE
    )
    signature_bytes, err = proc.communicate(input=payload_json)
    if proc.returncode != 0:
        print(f"LỖI ký chữ ký số: {err.decode()}")
        sys.exit(1)

    signature_b64 = base64.b64encode(signature_bytes).decode('utf-8')

    license_content = f"{payload_b64}.{signature_b64}"

    with open(args.out, "w", encoding="utf-8") as f:
        f.write(license_content)

    print(f"✅ Đã tạo thành công file license: {args.out}")
    print(f"   - Khách hàng: {args.customer}")
    print(f"   - Hardware ID: {args.hwid}")
    print(f"   - Hạn mức người dùng: {max_users if max_users else 'không giới hạn'}")
    print(f"   - Ngày hết hạn: {expires.strftime('%Y-%m-%d %H:%M:%S UTC')} ({_describe_lifetime(args)})")
    if expires <= now:
        print("   ⚠️  License này ĐÃ HẾT HẠN ngay khi cấp — chỉ dùng để thử, không giao khách.")


def _describe_lifetime(args):
    parts = []
    if args.days:
        parts.append(f"{args.days} ngày")
    if args.minutes:
        parts.append(f"{args.minutes} phút")
    return " ".join(parts) if parts else "hết hạn ngay"

if __name__ == "__main__":
    main()
