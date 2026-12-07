# Implementation Plan: Avatar cho User & Group

**Branch**: `015-avatar-user-group` | **Date**: 2026-05-22 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/015-avatar-user-group/spec.md`

## Summary

Cho phép user upload ảnh đại diện cá nhân (P1) và admin upload ảnh đại diện nhóm (P2), với xoá-về-fallback (P3). Backend Spring Boot nhận multipart upload, validate (định dạng + size), center-crop về 1:1, resize ra 4 kích thước (64/128/256/512), lưu lên MinIO S3-compatible với key UUID-random (public-read), lưu metadata trong Postgres. Mỗi version avatar có path/URL khác (immutable cache). Backend phát sự kiện realtime qua Centrifugo (kênh user cho user-avatar, kênh room cho group-avatar). GC job xoá object cũ sau 24h. Frontend Flutter sửa `AvatarWidget` để ưu tiên URL ảnh, fallback chữ cái khi null/lỗi tải; thêm UI upload ở trang Hồ sơ + Quản lý nhóm; subscribe sự kiện realtime để swap URL ngay.

## Technical Context

**Language/Version**: Backend Java 17 (Spring Boot 3.3.5, Maven). Frontend Dart 3.x / Flutter 3.11+ (web).

**Primary Dependencies**:
- Backend: `spring-boot-starter-{web,validation,data-jpa}`, `flyway-core`, `postgresql`, AWS SDK v2 (`software.amazon.awssdk:s3` — tương thích MinIO), `net.coobird:thumbnailator` cho resize/crop (lựa chọn ổn định, single-jar, không phụ thuộc native — xem research).
- Frontend: `flutter_riverpod`, `go_router`, `http`, `image_picker_for_web` hoặc dùng `<input type=file>` qua `dart:html` cho Flutter web; `centrifuge` cho realtime.

**Storage**: PostgreSQL (Flyway migration mới `V004__avatar.sql`); MinIO S3-compatible (bucket `avatars`, public-read policy ở mức bucket).

**Testing**: Backend JUnit 5 + MockMvc + Testcontainers (Postgres + MinIO container `minio/minio` chạy local cho IT). Frontend `flutter test` + `mocktail` cho service, widget test cho `AvatarWidget`.

**Target Platform**: Backend Linux container (JVM 17). Frontend Flutter Web (Chrome/Edge/Firefox modern); mobile native out of scope v1.

**Project Type**: Web application — backend Spring Boot + frontend Flutter Web (đã sẵn).

**Performance Goals**:
- Upload + resize + persist + return URLs: ≤ 1500 ms p95 cho ảnh 5 MB JPEG trên dev hardware (đủ buffer cho SC-001 "≤ 3 s tổng end-to-end").
- Phát sự kiện Centrifugo: ≤ 200 ms từ commit DB → client nhận.

**Constraints**:
- Tệp gốc ≤ 5 MB (FR-004).
- Định dạng JPEG/PNG/WebP (FR-003); reject sớm bằng MIME check + magic-bytes check.
- Không lộ tên file gốc; object key luôn UUID-based.
- URL avatar public-read; path random ≥ 128 bit để chống enumerate.

**Scale/Scope**:
- Đối tượng đầu user-base hiện tại: dưới 10k user, dưới 1k nhóm. Mỗi user/group ≤ 1 avatar hiện hành + tối đa 1 avatar "trashed" trong cửa sổ 24h (chờ GC).
- Tổng object trong bucket avatars (cùng lúc): ~ (users + groups) × 4 sizes × 2 versions ≤ 100k object — MinIO dư sức.
- 5 phase render endpoints (chat list / header / member / bubble / profile) cần kích thước khác nhau.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

`.specify/memory/constitution.md` hiện vẫn là template (chưa được fill). Áp dụng thay thế: **Nguyên tắc cốt lõi trong [CLAUDE.md](../../CLAUDE.md)** (sections 1-5) làm constitution thực tế cho repo:

| Nguyên tắc CLAUDE.md | Áp dụng cho feature này | Status |
|---|---|---|
| 1. Code dễ đọc, rõ ràng | Tên hàm/biến: `AvatarService.uploadUserAvatar`, `RenderableAvatar.smallUrl`. Không magic number (size constants 64/128/256/512 lên enum). | ✅ Plan |
| 2. Module theo nghiệp vụ | Backend tạo package mới `avatar/` chứa controller/service/repo/dto. Không gom vào `controllers/`. Frontend tạo `features/avatar/` cho widget upload + state. | ✅ Plan |
| 3. Mở rộng, bảo trì | Service phụ thuộc interface `ObjectStorage` (tối thiểu 1 method `put`, 1 method `delete`) để dễ thay MinIO → S3 thật. Cấu hình bucket/url qua `AppProperties.AvatarProperties` (yaml-driven). Có integration test cho upload + permission denial. | ✅ Plan |
| 4. Không over-engineer | KHÔNG tạo abstraction `ImageProcessor<T>` generic; chỉ một class `AvatarImageProcessor` cụ thể cho ảnh. KHÔNG tự build job framework — dùng `@Scheduled` Spring có sẵn. | ✅ Plan |
| 5. Code dễ xoá | Toàn bộ avatar nằm trong package `avatar/` + Flutter `features/avatar/` + một bảng + một migration + một bucket. Có thể xoá feature gọn nếu cần rollback. | ✅ Plan |

**Kết quả Constitution Check**: PASS. Không có violation cần justify ở Complexity Tracking.

## Project Structure

### Documentation (this feature)

```text
specs/015-avatar-user-group/
├── plan.md              # This file
├── research.md          # Phase 0 — chọn thư viện resize, S3 client, policy bucket, channel realtime
├── data-model.md        # Phase 1 — bảng user_avatars + room_avatars + relation
├── quickstart.md        # Phase 1 — hướng dẫn dev verify nhanh
├── contracts/
│   └── avatar-api.yaml  # OpenAPI cho upload/delete avatar user + group
├── checklists/
│   └── requirements.md  # Từ stage specify
└── tasks.md             # Phase 2 — sinh ở /speckit-tasks
```

### Source Code (repository root)

```text
chat-backend/
└── src/main/java/com/example/chat/
    ├── avatar/                            # NEW — feature package theo CLAUDE.md §2
    │   ├── AvatarController.java          # POST/DELETE /api/me/avatar, POST/DELETE /api/rooms/{id}/avatar
    │   ├── AvatarService.java             # upload, delete, validate, orchestration
    │   ├── AvatarImageProcessor.java      # center-crop + resize multi-size (Thumbnailator)
    │   ├── AvatarStorage.java             # interface — put(key, bytes, contentType), delete(key)
    │   ├── MinioAvatarStorage.java        # impl S3 SDK v2 → MinIO
    │   ├── UserAvatarEntity.java          # JPA: id, user_id, base_key, mime, created_at, deleted_at
    │   ├── RoomAvatarEntity.java          # JPA: id, room_id, base_key, mime, created_at, deleted_at
    │   ├── UserAvatarRepository.java
    │   ├── RoomAvatarRepository.java
    │   ├── AvatarDto.java                 # record { smallUrl, mediumUrl, largeUrl, xlargeUrl }
    │   ├── AvatarGcJob.java               # @Scheduled hourly xoá object có deleted_at < now-24h
    │   └── AvatarChannelPublisher.java    # publish event Centrifugo
    ├── user/UserController.java           # CHANGE — GET /api/me trả AvatarDto?
    ├── chat/room/RoomController.java      # CHANGE — Room DTO trả AvatarDto?
    ├── config/AppProperties.java          # CHANGE — thêm AvatarProperties { bucket, publicBaseUrl, sizes[] }
    └── ...
└── src/main/resources/db/migration/
    └── V004__avatar.sql                   # NEW — user_avatars + room_avatars

chat-backend/src/test/java/com/example/chat/avatar/
├── AvatarImageProcessorTest.java          # unit — crop + resize đúng size
├── AvatarServiceTest.java                 # unit — validate, permission
└── AvatarControllerIT.java                # IT — upload happy + lỗi + permission, Testcontainers (PG + MinIO)

chat_frontend/lib/
├── features/avatar/                       # NEW
│   ├── avatar_upload_button.dart          # widget chọn file, gọi repo, show error
│   ├── avatar_picker_dialog.dart          # web file input wrapper
│   └── state/avatar_upload_state.dart     # Riverpod notifier (idle/uploading/error)
├── data/
│   ├── avatar_repository.dart             # NEW — upload, delete user + group avatar
│   └── models/avatar_dto.dart             # NEW — model 4 URLs + helpers
├── core/widgets/
│   └── avatar_widget.dart                 # CHANGE — ưu tiên URL, fallback letter; chọn size theo prop
├── features/auth/profile/profile_screen.dart  # (nếu chưa có, tạo) — gắn AvatarUploadButton
├── features/chat/room/widgets/room_manage_view.dart  # CHANGE — admin thêm "Đổi ảnh nhóm"
└── services/centrifugo_service.dart       # CHANGE — handle event `avatar_updated`

chat_frontend/test/
└── features/avatar/
    ├── avatar_widget_test.dart            # render URL vs fallback
    └── avatar_repository_test.dart        # mock http
```

**Structure Decision**: Web application (backend + frontend riêng) — tái dùng cấu trúc dự án hiện hữu. Toàn bộ code mới của feature avatar tập trung trong package `avatar/` (backend) và `features/avatar/` (frontend) để tuân thủ nguyên tắc "module theo nghiệp vụ" và "code dễ xoá".

## Phase 0 — Outline & Research

Đầu vào: Technical Context bên trên. Các điểm cần research:

1. **Thư viện resize/crop ảnh trên JVM** — Thumbnailator vs Imgscalr vs ImageIO thuần.
2. **S3 client cho MinIO** — AWS SDK v2 vs MinIO SDK chính thức.
3. **Policy public-read** — anonymous read trên MinIO bucket; URL signing có cần không.
4. **Sự kiện realtime trên Centrifugo** — publish API + cấu hình namespace cho channel user/room đã có.
5. **Flutter Web file picker** — `image_picker` trên web vs raw `<input type=file>` với `dart:html`.
6. **Khi nào client tải kích thước nào** — quy tắc map size → vị trí UI để có chuẩn nhất quán.

Tất cả lựa chọn + lý do + alternatives consolidate trong `research.md`. Sau Phase 0, không còn `NEEDS CLARIFICATION` về tech.

**Output**: `research.md` (đã tạo trong stage này).

## Phase 1 — Design & Contracts

**Prerequisites**: research.md xong (đã có).

1. **Entities → `data-model.md`**:
   - `UserAvatar`: id, user_id (FK users), base_key (UUID), mime, created_at, deleted_at (nullable). Unique partial index `(user_id) WHERE deleted_at IS NULL`.
   - `RoomAvatar`: id, room_id (FK rooms), base_key, mime, created_at, deleted_at. Unique partial index `(room_id) WHERE deleted_at IS NULL`.
   - Object key trên MinIO: `avatars/{user|room}/{base_key}/{size}.{ext}` (size ∈ 64,128,256,512; ext theo `mime`).
   - State transitions: `active → trashed (set deleted_at)` khi user/admin đổi hoặc xoá; GC job xoá vật lý sau 24h.

2. **API contracts** → `contracts/avatar-api.yaml` (OpenAPI 3):
   - `POST /api/me/avatar` multipart `file` — 200 trả `AvatarDto { smallUrl, mediumUrl, largeUrl, xlargeUrl }`; 400 nếu validate fail; 401 nếu thiếu JWT.
   - `DELETE /api/me/avatar` — 204 nếu xoá thành công; 401.
   - `POST /api/rooms/{roomId}/avatar` multipart `file` — 200 trả `AvatarDto`; 403 nếu không phải admin; 404 nếu room không tồn tại; 400 validate fail.
   - `DELETE /api/rooms/{roomId}/avatar` — 204; 403; 404.
   - Phía GET: bổ sung field `avatar: AvatarDto | null` vào response `/api/me`, `/api/users/{id}` (nếu đã có), `/api/rooms/{id}`, `/api/rooms/{id}/members` (mỗi member kèm avatar), `/api/conversations` (DM lấy avatar đối phương; room lấy avatar room).
   - Realtime event payload: `{ type: "avatar_updated", subject: "user"|"room", id: <uuid>, avatar: AvatarDto | null }` — `null` khi xoá.

3. **Quickstart** → `quickstart.md`:
   - 1 trang cho dev: bật MinIO local, tạo bucket `avatars` + policy public-read, set env, chạy backend + frontend, gọi curl upload, verify event Centrifugo, verify GC bằng cách hạ `avatar.gc.gracePeriod=10s` trong dev.

4. **Agent context update**: Update CLAUDE.md, point Active feature plan tới `015-avatar-user-group/plan.md`.

**Output**: `data-model.md`, `contracts/avatar-api.yaml`, `quickstart.md`, CLAUDE.md updated.

### Constitution Check (Re-evaluate post-design)

Sau Phase 1 design: vẫn PASS — không phát sinh abstraction thừa, package theo nghiệp vụ, có IT test ở biên, không hard-code secret/url. Không có entry cho Complexity Tracking.

## Complexity Tracking

> Không có violation cần justify — bảng này để trống cố ý.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| _(none)_  | _(n/a)_    | _(n/a)_                              |
