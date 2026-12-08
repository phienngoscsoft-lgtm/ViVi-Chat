#!/usr/bin/env bash

set -euo pipefail

# Phát hành bản macOS cho người dùng ngoài: build → ký Developer ID → đóng DMG → notarize.
#
#   ./scripts/release-macos.sh                  # server prod
#   ./scripts/release-macos.sh env/prod.json    # server khác
#
# Kết quả: dist/ViViChat-<phiên bản>-<build>.dmg, mở được trên mọi máy Mac.
#
# Chuẩn bị MỘT lần trên máy build (docs-app-chat/handover-macos-ios.md mục 2):
#   1. Chứng chỉ "Developer ID Application" nằm trong Keychain.
#   2. xcrun notarytool store-credentials vivichat-notary --apple-id <email> --team-id <TEAM_ID>

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FRONTEND_DIR="${PROJECT_ROOT}/chat_frontend"
DIST_DIR="${PROJECT_ROOT}/dist"

APP_NAME="ViViChat"
APP_PATH="${FRONTEND_DIR}/build/macos/Build/Products/Release/${APP_NAME}.app"
ENTITLEMENTS="${FRONTEND_DIR}/macos/Runner/Release.entitlements"
NOTARY_PROFILE="vivichat-notary"

ENV_FILE="${1:-env/prod.json}"
SIGNING_IDENTITY=""

step() { echo -e "${GREEN}==> $1${NC}"; }
fail() { echo -e "${RED}$1${NC}" >&2; exit 1; }

# pubspec ghi "1.0.2+8"; dấu + trong tên file gây phiền khi đưa lên link tải.
read_app_version() {
    sed -n 's/^version: *\([0-9.]*\)+\([0-9]*\).*/\1-\2/p' "${FRONTEND_DIR}/pubspec.yaml"
}

find_developer_id_identity() {
    security find-identity -v -p codesigning \
        | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -n 1
}

# Kiểm tra trước khi build: thiếu chứng chỉ hay thông tin notarize mà tới bước cuối mới
# biết thì mất trắng cả lượt build.
check_prerequisites() {
    [ -f "${FRONTEND_DIR}/${ENV_FILE}" ] || fail "Không thấy file env: chat_frontend/${ENV_FILE}"

    SIGNING_IDENTITY="$(find_developer_id_identity)"
    [ -n "${SIGNING_IDENTITY}" ] || fail "Keychain chưa có chứng chỉ \"Developer ID Application\".
Chứng chỉ \"Apple Development\" không dùng để phát hành được."

    xcrun notarytool history --keychain-profile "${NOTARY_PROFILE}" >/dev/null 2>&1 \
        || fail "Chưa lưu thông tin notarize. Chạy một lần:
  xcrun notarytool store-credentials ${NOTARY_PROFILE} --apple-id <email> --team-id <TEAM_ID>"
}

build_app() {
    step "1. Build bản release (${ENV_FILE})"
    (cd "${FRONTEND_DIR}" && flutter build macos --release --dart-define-from-file="${ENV_FILE}")
}

# Hardened Runtime và dấu thời gian của Apple là hai điều kiện bắt buộc để notarize.
sign_code() {
    codesign --force --options runtime --timestamp --sign "${SIGNING_IDENTITY}" "$@"
}

sign_app() {
    step "2. Ký Developer ID: ${SIGNING_IDENTITY}"
    # -depth cho thành phần lồng sâu hơn ra trước: chữ ký của bundle cha niêm phong cả
    # chữ ký của thành phần con, ký ngược thứ tự là chữ ký cha hỏng.
    local nested_code
    while IFS= read -r nested_code; do
        sign_code "${nested_code}"
    done < <(find "${APP_PATH}/Contents" -depth \
        \( -type f -name '*.dylib' -o -type d \( -name '*.framework' -o -name '*.xpc' -o -name '*.app' \) \))

    # Không dùng --deep: nó áp entitlements của app cho mọi thành phần con.
    sign_code --entitlements "${ENTITLEMENTS}" "${APP_PATH}"
    codesign --verify --deep --strict "${APP_PATH}"
}

package_dmg() {
    step "3. Đóng DMG"
    local staging_dir
    staging_dir="$(mktemp -d)"
    ditto "${APP_PATH}" "${staging_dir}/${APP_NAME}.app"
    # Lối tắt để người dùng kéo app vào Applications ngay trong cửa sổ DMG.
    ln -s /Applications "${staging_dir}/Applications"

    mkdir -p "${DIST_DIR}"
    hdiutil create -volname "${APP_NAME}" -srcfolder "${staging_dir}" -ov -format UDZO "${DMG_PATH}"
    rm -rf "${staging_dir}"
    codesign --force --timestamp --sign "${SIGNING_IDENTITY}" "${DMG_PATH}"
}

notarize_dmg() {
    step "4. Gửi Apple notarize (thường 2–10 phút)"
    local submission_log
    submission_log="$(mktemp)"
    xcrun notarytool submit "${DMG_PATH}" --keychain-profile "${NOTARY_PROFILE}" --wait \
        | tee "${submission_log}"
    # Exit code của notarytool chỉ cho biết đã gửi xong, không cho biết Apple có duyệt.
    grep -q "status: Accepted" "${submission_log}" || fail "Apple không duyệt. Xem lý do:
  xcrun notarytool log <id ở trên> --keychain-profile ${NOTARY_PROFILE}"

    # Đính vé notarize vào file để máy người dùng không cần mạng lúc mở lần đầu.
    xcrun stapler staple "${DMG_PATH}"
}

verify_dmg() {
    step "5. Kiểm tra Gatekeeper"
    spctl -a -vvv -t open --context context:primary-signature "${DMG_PATH}"
}

DMG_PATH="${DIST_DIR}/ViViChat-$(read_app_version).dmg"

check_prerequisites
build_app
sign_app
package_dmg
notarize_dmg
verify_dmg

echo -e "${GREEN}Xong: ${DMG_PATH}${NC}"
echo "Trước khi gửi, mở thử trên một máy Mac KHÁC — máy build luôn tin app của chính nó."
