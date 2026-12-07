# app-chat

Ứng dụng chat cá nhân — kiến trúc realtime với Centrifugo, backend Spring Boot, client Flutter đa nền tảng.

```
chat_frontend (Flutter)  ⇄  chat-backend (Spring Boot 8080)  ⇄  centrifugo (8000)
```

## Bắt đầu nhanh

```bash
# 1. Khởi động Centrifugo + Redis
docker compose -f docker-compose.dev.yml up -d

# 2. Backend
cd chat-backend && ./mvnw spring-boot:run   # http://localhost:8080

# 3. Frontend
cd chat_frontend && flutter pub get && flutter run -d chrome
```

Chi tiết xem [docs-app-chat/setup.md](docs-app-chat/setup.md).

## Tài liệu

- [Roadmap](docs-app-chat/roadmap.md) — lộ trình phát triển
- [Kiến trúc](docs-app-chat/architecture.md) — sơ đồ thành phần và ADR
- [Setup](docs-app-chat/setup.md) — cài đặt và chạy local
- [API](docs-app-chat/api.md) — danh sách endpoint
- [Centrifugo integration](docs-app-chat/centrifugo-integration.md) — chi tiết tích hợp
- [Dev guide](docs-app-chat/dev-guide.md) — quy ước code, branch, commit
- [Data model](docs-app-chat/data-model.md) — schema giai đoạn 2+

## Cấu trúc thư mục

```
app-chat/
├── chat-backend/       # Spring Boot 3.3.5 (Java 17)
├── chat_frontend/      # Flutter 3.11+
├── centrifugo/         # Centrifugo server (Go)
├── docs-app-chat/      # Tài liệu phát triển
├── docker-compose.dev.yml
├── .env.example
└── Makefile
```

## Lệnh thường dùng

```bash
make up         # start docker compose (centrifugo + redis)
make down       # stop docker compose
make backend    # chạy backend
make frontend   # chạy frontend (web)
make logs       # tail logs centrifugo
```
