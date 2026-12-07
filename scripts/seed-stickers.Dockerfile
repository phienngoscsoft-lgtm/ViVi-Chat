# Image công cụ chạy seed sticker tự động khi `docker compose up`.
# Chứa đủ công cụ mà scripts/seed-stickers.sh cần: mc (MinIO client), psql,
# imagemagick (identify — đo kích thước ảnh), md5sum (coreutils), bash.
# libwebp-tools: ImageMagick trên Alpine đọc WebP qua delegate `dwebp`; thiếu nó
# `identify` lỗi và script rơi về 256x256 → sticker WebP sai tỉ lệ khung.
# Script và asset được mount qua volume (xem docker-compose.prod.yml) nên đổi
# asset KHÔNG cần build lại image này.

# mc lấy từ image minio/mc (cùng image service minio-init đang dùng) vì
# dl.min.io đã gỡ bản tải binary (trả 410 Gone). mc là binary Go tĩnh nên chạy
# được trên Alpine.
FROM minio/mc:latest AS mc

FROM alpine:3.20

RUN apk add --no-cache bash postgresql-client imagemagick libwebp-tools coreutils curl ca-certificates

COPY --from=mc /usr/bin/mc /usr/local/bin/mc

WORKDIR /seed
