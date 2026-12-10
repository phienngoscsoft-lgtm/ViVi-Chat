# shellcheck shell=bash
# Một container `minio/mc` sống suốt một lần sao lưu/khôi phục, để từng object đi thẳng giữa
# MinIO và công cụ mã hoá `age` trên máy chủ qua `docker exec` (feature 048, research R2).
#
# Vì sao không chạy `age` bên trong container: image mc không có age, và máy chủ có thể không có
# Internet để cài. Vì sao không mỗi object một `docker run`: chậm gấp nhiều lần `docker exec`.
#
# Người gọi đặt MINIO_NETWORK, MINIO_ROOT_USER, MINIO_ROOT_PASSWORD trước khi gọi mc_helper_start.
# Mật khẩu đi bằng biến môi trường, không nằm trên dòng lệnh (nơi `ps` của mọi user đều đọc được).

MC_HELPER_NAME=""

mc_helper_start() {
  MC_HELPER_NAME="vivichat-mc-$$-$RANDOM"
  MC_USER="$MINIO_ROOT_USER" MC_PASS="$MINIO_ROOT_PASSWORD" \
    docker run -d --rm --name "$MC_HELPER_NAME" --network "$MINIO_NETWORK" \
      -e MC_USER -e MC_PASS --entrypoint sleep minio/mc infinity >/dev/null
  # shellcheck disable=SC2016  # $MC_USER/$MC_PASS mở rộng BÊN TRONG container
  docker exec "$MC_HELPER_NAME" sh -c 'mc alias set local http://minio:9000 "$MC_USER" "$MC_PASS" >/dev/null'
}

mc_helper_stop() {
  [ -n "$MC_HELPER_NAME" ] || return 0
  docker rm -f "$MC_HELPER_NAME" >/dev/null 2>&1 || true
  MC_HELPER_NAME=""
}

# mc_helper <tham số mc…> — chạy mc trong container helper, stdout đi xuyên qua. KHÔNG nối
# stdin: gọi trong vòng `while read` mà nối stdin thì docker exec nuốt mất các dòng còn lại.
mc_helper() {
  docker exec "$MC_HELPER_NAME" mc "$@"
}

# Đẩy stdin thành object <alias/bucket/key>.
mc_helper_pipe_into() {
  docker exec -i "$MC_HELPER_NAME" mc pipe "$1"
}

# Liệt kê object của bucket thành TSV "objectKey<TAB>etag", sắp theo byte (LC_ALL=C) để dùng
# được với comm/join. Phân tích JSON bằng mở rộng chuỗi của bash: key do ứng dụng sinh
# (<prefix>/<năm>/<tháng>/<uuid><đuôi>) nên không chứa dấu nháy kép.
mc_helper_list_objects() {
  local bucket="$1" line key etag
  mc_helper ls --recursive --json "local/$bucket" | while IFS= read -r line; do
    [[ "$line" == *'"type":"file"'* ]] || continue
    key="${line#*\"key\":\"}"; key="${key%%\"*}"
    etag="${line#*\"etag\":\"}"; etag="${etag%%\"*}"
    printf '%s\t%s\n' "$key" "$etag"
  done | LC_ALL=C sort
}
