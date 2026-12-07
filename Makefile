# Makefile tiện dụng cho dev local.
# Yêu cầu: Docker, Maven (hoặc dùng mvnw), Flutter SDK.

# IP LAN của máy dev + device id điện thoại thật (dùng cho target run-device).
# Có thể override: make run-device IP=192.168.1.50 DEVICE=R83L202L58R
IP ?= 192.168.0.106
DEVICE ?= R83L202L58R
# HMAC + api key phải khớp centrifugo-config/config.json (bản local), không phải secret prod trong .env.
CENTRIFUGO_LOCAL_HMAC ?= dev-only-centrifugo-hmac-please-change-min-32bytes
CENTRIFUGO_LOCAL_API_KEY ?= my-api-key-doi-thanh-cua-ban

# Env dùng chung khi chạy backend với hạ tầng local (postgres/minio/centrifugo trong docker):
#  - Postgres: volume local dùng user/db "chat" (KHÔNG phải credentials prod trong .env).
#  - Centrifugo: HMAC/api-key khớp config.json local, publish về centrifugo local.
#  - Storage public URL: trỏ MinIO local qua LAN IP $(IP) — feature 016 dùng presigned URL
#    ký theo Host, client KHÔNG rewrite được (đổi host = vỡ chữ ký). LAN IP truy cập được
#    từ web, Android emulator lẫn thiết bị thật. Avatar giữ localhost (bucket public,
#    client tự rewrite an toàn vì URL không có chữ ký).
#  - FIREBASE_CREDENTIALS để trống: .env trỏ tới path prod (/app/...) không có ở máy local;
#    để trống → FirebaseConfig fallback đọc file trong classpath (src/main/resources) → push thật.
# Kèm với `set -a && . .env && set +a` để lấy credentials MinIO của container từ .env.
BACKEND_LOCAL_ENV = DATABASE_URL=jdbc:postgresql://localhost:5432/chat POSTGRES_USER=chat POSTGRES_PASSWORD=chat \
  CENTRIFUGO_API_URL=http://localhost:8000 CENTRIFUGO_HMAC_SECRET=$(CENTRIFUGO_LOCAL_HMAC) CENTRIFUGO_API_KEY=$(CENTRIFUGO_LOCAL_API_KEY) \
  APP_STORAGE_PUBLIC_BASE_URL=http://$(IP):9000/chat-attachments APP_AVATAR_PUBLIC_BASE_URL=http://localhost:9000/avatars \
  FIREBASE_CREDENTIALS=

.PHONY: help up down logs restart \
        backend backend-local backend-test backend-build \
        frontend frontend-test frontend-build frontend-build-prod \
        run-device centrifugo-run seed-stickers backup-prod clean

help:
	@echo "Targets:"
	@echo "  up                 - docker compose up centrifugo + redis"
	@echo "  down               - docker compose down"
	@echo "  logs               - tail logs centrifugo"
	@echo "  restart            - restart docker stack"
	@echo "  backend            - chạy chat-backend (mvn spring-boot:run, KHÔNG nạp .env)"
	@echo "  backend-local      - chạy backend với hạ tầng local (postgres/minio/centrifugo docker) — dùng cho web"
	@echo "  backend-test       - mvn test"
	@echo "  backend-build      - mvn package"
	@echo "  frontend           - flutter run -d chrome"
	@echo "  frontend-test      - flutter test"
	@echo "  frontend-build     - flutter build web"
	@echo "  frontend-build-prod - build web & copy to frontend-dist for prod"
	@echo "  run-device         - chạy full stack + app lên điện thoại thật qua USB (LAN)"
	@echo "  centrifugo-run     - chạy centrifugo from source (cần Go)"
	@echo "  seed-stickers      - seed sticker pack/asset lên MinIO + Postgres (feature 011)"

up:
	docker compose -f docker-compose.dev.yml up -d

down:
	docker compose -f docker-compose.dev.yml down

logs:
	docker compose -f docker-compose.dev.yml logs -f centrifugo

restart: down up

# KHÔNG nạp cả .env (tránh kéo secret/credentials prod vào phiên dev), nhưng lấy
# riêng KLIPY_API_KEY: thiếu nó thì backend tắt tab GIF và rất khó đoán vì sao.
backend:
	cd chat-backend && \
	  KLIPY_API_KEY=$$(grep -E '^KLIPY_API_KEY=' ../.env 2>/dev/null | cut -d= -f2- | tr -d '\r') \
	  mvn spring-boot:run

# Backend chạy foreground với hạ tầng local (dùng cho web / dev trên máy).
# Realtime trỏ centrifugo local qua localhost — hợp cho `make frontend` (Chrome).
backend-local:
	cd chat-backend && set -a && . ../.env && set +a && \
	  CENTRIFUGO_WS_URL=ws://localhost:8000/connection/websocket \
	  $(BACKEND_LOCAL_ENV) \
	  mvn spring-boot:run

backend-test:
	cd chat-backend && mvn test

backend-build:
	cd chat-backend && mvn -DskipTests package

frontend:
	cd chat_frontend && flutter run -d chrome

frontend-test:
	cd chat_frontend && flutter test

frontend-build:
	cd chat_frontend && flutter build web

frontend-build-prod:
	cd chat_frontend && flutter build web --release --dart-define=API_BASE_URL=https://chat.sync.greentomatoes.online --dart-define=CENTRIFUGO_WS_URL=wss://chat.sync.greentomatoes.online/connection/websocket
	rm -rf frontend-dist/*
	cp -r chat_frontend/build/web/* frontend-dist/

run-device:
	@echo "==> Bật Centrifugo + Redis + Postgres + MinIO (local)..."
	docker compose -f docker-compose.dev.yml up -d
	@echo "==> Chạy backend (nền, log: /tmp/chat-backend.log)..."
	@echo "    - nạp .env để khớp credentials postgres/minio của container"
	@echo "    - override centrifugo về local ($(IP):8000) + HMAC/api-key của config.json local"
	cd chat-backend && set -a && . ../.env && set +a && \
	  CENTRIFUGO_WS_URL=ws://$(IP):8000/connection/websocket \
	  $(BACKEND_LOCAL_ENV) \
	  mvn spring-boot:run > /tmp/chat-backend.log 2>&1 &
	@echo "==> Chờ backend khởi động (25s)..."
	@sleep 25
	@echo "==> Chạy app lên thiết bị $(DEVICE)..."
	cd chat_frontend && flutter run -d $(DEVICE) --dart-define=API_BASE_URL=http://$(IP):8080

# Secret không nằm trong config.json (SEC-05) — nạp qua env, khớp HMAC/api-key dev local.
centrifugo-run:
	cd centrifugo && \
	  CENTRIFUGO_CLIENT_TOKEN_HMAC_SECRET_KEY=$(CENTRIFUGO_LOCAL_HMAC) \
	  CENTRIFUGO_HTTP_API_KEY=$(CENTRIFUGO_LOCAL_API_KEY) \
	  CENTRIFUGO_ADMIN_PASSWORD=admin123 \
	  CENTRIFUGO_ADMIN_SECRET=dev-admin-secret \
	  go run . --config=config.json --admin.enabled

seed-stickers:
	@echo "Đảm bảo 'make up' đã chạy + asset có sẵn ở scripts/sticker-assets/<slug>/*"
	./scripts/seed-stickers.sh

# Backup dữ liệu prod (Postgres + MinIO). Chạy trên VPS; đặt cron hàng ngày.
backup-prod:
	./scripts/backup-prod.sh $(BACKUP_DIR)

clean:
	cd chat-backend && mvn clean
	cd chat_frontend && flutter clean
