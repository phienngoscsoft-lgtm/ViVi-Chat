# Implementation Plan: Sticker cá nhân ("Sticker của tôi")

**Branch**: `039-personal-sticker` | **Date**: 2026-10-01 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/039-personal-sticker/spec.md`

## Summary

Mỗi người dùng có một bộ "Sticker của tôi": tạo từ ảnh trong máy hoặc từ ảnh/sticker trong cuộc trò chuyện, rồi gửi như sticker hệ thống.

**Backend**
- Sticker cá nhân **dùng chung bảng `stickers`** của feature 011: `pack_id` null + `owner_user_id`. Nhờ vậy mọi lối đọc, chuyển tiếp, thu hồi, bookmark chạy nguyên trạng.
- File ảnh đã xử lý được định danh theo SHA-256, lưu trong bucket `chat-attachments` prefix `sticker/personal/`. Prefix này public-read sẵn và nằm trong backup hằng đêm. Ảnh trùng dùng chung một file.
- Xử lý ảnh tái dùng bộ giải mã chống bom ảnh của avatar, tách ra component dùng chung. Đầu ra PNG khi trong suốt, JPEG khi không; ≤ 512px, ≤ 500KB. Tối đa 2 ảnh xử lý cùng lúc.
- Giới hạn 100 / 30 lượt được đảm bảo bằng advisory lock theo người dùng.
- Xoá dựa trên cờ `first_sent_at`, đặt lúc gửi. Không bao giờ quét bảng `messages`.

**Frontend**
- Giải mã ảnh bằng engine Flutter (nhanh, đúng EXIF trên cả 6 nền tảng).
- Khung cắt tự viết, xuất PNG/JPEG trong isolate.
- Thêm mục "Của tôi" vào bảng chọn hợp nhất, và "Lưu thành sticker" vào menu tin.

## Technical Context

**Language/Version**: Java 17 (Spring Boot 3.3.5) · Dart 3.11 / Flutter 3.x

**Primary Dependencies**:
- Backend, đều đã có trong `pom.xml`: Thumbnailator 0.4.20, TwelveMonkeys imageio-webp 3.10.1 (chỉ đọc), Apache Tika, MinIO client qua `StorageClient`, Flyway, ULID creator.
- Frontend, đều đã có: `image` 4.x, `image_picker` 1.1, `flutter_riverpod`, `cached_network_image`, `http` qua `ApiClient`.

**Không thêm phụ thuộc mới.**

**Storage**:
- PostgreSQL: mở rộng `stickers`, thêm `sticker_images`, `personal_sticker_daily_usage` (migration V80).
- MinIO: bucket `chat-attachments`, prefix `sticker/personal/`.

**Testing**:
- Backend: JUnit 5 + MockMvc + AssertJ, IT với DB `chat_test` dùng chung, `@MockBean StorageClient`.
- Frontend: `flutter test` + `mocktail`.

**Target Platform**: Backend Linux (docker-compose prod + on-premise 2GB). Ứng dụng: web, Android, iOS, macOS, Windows, Linux.

**Project Type**: web-service + ứng dụng đa nền tảng (mobile + desktop + web).

**Performance Goals**:
- Tạo sticker ≤ 30 giây đầu-cuối (SC-001).
- Xử lý ảnh phía máy chủ vài chục ms với ảnh ứng dụng gửi (≤ 512px).
- Gửi và xem sticker không phát sinh xử lý ảnh (FR-018).

**Constraints**:
- Heap backend ~450MB trên máy 2GB. Tối đa 2 ảnh xử lý đồng thời, bộ nhớ giải mã bị chặn trên.
- Không quét `messages` (JSONB `metadata.sticker_id`, bảng partition, không index).
- Không ghi được WebP ở cả hai phía.

**Scale/Scope**:
- ~300 người dùng trên bản cài lớn nhất. Trần cứng 100 sticker × 300 người ≈ tối đa ~4,5GB ảnh.
- 4 endpoint (3 mới + đổi hành vi gửi tin).
- ~10 file backend mới, ~10 file frontend mới, sửa ~8 file có sẵn.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| I. Code dễ đọc | ✅ | Tên theo ý đồ (`findStickerForSend`, `hideOrDeletePersonalSticker`, `StickerProcessingGate`). Không magic number: mọi giới hạn nằm trong `PersonalStickerProperties`, hằng số ứng dụng có tên |
| II. Module theo nghiệp vụ | ✅ | Backend: gói `chat/sticker/personal/` tự chứa controller / service / repository / dto. Bộ giải mã chung ở `com.example.chat.image`, một domain rõ (giải mã ảnh an toàn), không phải `utils`. Frontend: `data/personal_sticker_repository.dart` + `features/chat/sticker/personal/`; widget không gọi `http` |
| III. Dễ mở rộng | ✅ | Cấu hình qua `@ConfigurationProperties` (`app.personal-sticker.*`). Phụ thuộc qua constructor. Idempotent tự nhiên theo hash nội dung (R6). Service phụ thuộc `StorageClient` (interface) |
| IV. Không over-engineer | ✅ | Không bảng mới cho sticker, không ref-count, không job GC, không realtime, không thư viện mới. Bộ giải mã tách ra vì đây là **luật bảo mật** dùng ở 2 nơi; chép thì hai bản trôi khác nhau |
| V. Bảo mật | ✅ | Kiểm định dạng theo nội dung (Tika), chặn kích thước trước khi giải mã, mã hoá lại để xoá EXIF/GPS. Chặn gửi sticker người khác ở một chỗ duy nhất. Kiểm quyền xem tin khi lưu từ tin. Không log bytes ảnh hay token |
| VI. Test ở biên | ✅ | `PersonalStickerControllerIT` phủ 3 endpoint mới (happy + lỗi). Luật gửi mới được phủ ở IT. Unit test cho bộ xử lý ảnh, bộ giải mã, khung cắt, chuẩn bị ảnh. `@DisplayName` tiếng Việt, `@Nested`, comment `// FR-xxx` |
| VII. Vietnamese-first | ✅ | Tài liệu, DisplayName, comment "vì sao" bằng tiếng Việt; chuỗi UI có vi + en (FR-040) |

**Kết quả**: PASS, không có vi phạm cần biện minh.

**Re-check sau Phase 1**: PASS.
- Thiết kế không thêm abstraction nào ngoài `BoundedImageDecoder` (có 2 nơi dùng thật) và `StickerProcessingGate` (một semaphore có tên, để test và cấu hình).
- Sửa code đang chạy đúng chỉ ở 4 điểm hẹp, đều có test giữ hành vi cũ:
  - `findStickerForSend` thêm tham số `senderId`.
  - `StickerRef` thêm `personal`.
  - `AvatarImageProcessor` gọi bộ giải mã chung.
  - Bảng chọn: nút "+" từ toast "sắp có" thành mở luồng tạo.

## Project Structure

### Documentation (this feature)

```text
specs/039-personal-sticker/
├── plan.md                 # file này
├── research.md             # R1–R15 quyết định kỹ thuật
├── data-model.md           # V80, trạng thái sticker, cấu hình, DTO
├── quickstart.md           # kịch bản kiểm tay end-to-end
├── contracts/
│   └── personal-stickers-api.yaml
├── checklists/requirements.md
└── tasks.md                # /speckit-tasks
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/
├── image/
│   └── BoundedImageDecoder.java            MỚI — header-first, trần điểm ảnh, subsampling, EXIF (tách từ avatar)
├── avatar/
│   └── AvatarImageProcessor.java           SỬA — gọi BoundedImageDecoder, hành vi giữ nguyên
└── chat/
    ├── message/
    │   └── MessageService.java             SỬA — findStickerForSend(stickerId, senderId)
    └── sticker/
        ├── StickerEntity.java              SỬA — owner/image_hash/hidden/first_sent/collected; packId nullable
        ├── StickerDtos.java                SỬA — StickerRef.personal
        ├── StickerRepository.java          SỬA — truy vấn sticker cá nhân (đếm, liệt kê, markSent, hide, delete)
        ├── StickerService.java             SỬA — nhánh sticker cá nhân khi gửi; toRef có personal
        └── personal/
            ├── PersonalStickerController.java      MỚI — GET/POST /api/stickers/mine, from-message, DELETE
            ├── PersonalStickerService.java         MỚI — tạo / lưu từ tin / xoá / liệt kê, giới hạn, khoá
            ├── PersonalStickerDtos.java            MỚI
            ├── PersonalStickerProperties.java      MỚI — app.personal-sticker.*
            ├── PersonalStickerLocks.java           MỚI — advisory lock người dùng / ảnh (JDBC)
            ├── PersonalStickerDailyUsageRepository.java  MỚI — upsert lượt + dọn ngày cũ (JDBC)
            ├── StickerImageEntity.java             MỚI
            ├── StickerImageRepository.java         MỚI
            ├── StickerImageProcessor.java          MỚI — Tika → header → decode → fit 512 → PNG/JPEG → ≤500KB
            ├── ProcessedStickerImage.java          MỚI — record bytes/mime/width/height/hash
            └── StickerProcessingGate.java          MỚI — Semaphore(2) + tryAcquire(30s)

chat-backend/src/main/resources/
├── db/migration/V80__personal_stickers.sql MỚI
└── application.yml                         SỬA — khối app.personal-sticker

chat-backend/src/test/java/com/example/chat/
├── image/BoundedImageDecoderTest.java                      MỚI
├── avatar/AvatarImageProcessorTest.java                    giữ nguyên, phải xanh
└── chat/sticker/
    ├── StickerServiceTest.java                             SỬA — chữ ký mới + nhánh cá nhân
    └── personal/
        ├── StickerImageProcessorTest.java                  MỚI
        ├── PersonalStickerControllerIT.java                MỚI — 3 endpoint mới + giới hạn + tranh chấp
        └── PersonalStickerSendIT.java                      MỚI — gửi / chặn / chuyển tiếp

chat_frontend/lib/
├── data/
│   ├── models/sticker.dart                         SỬA — personal
│   ├── models/personal_sticker_collection.dart     MỚI — items + quota
│   └── personal_sticker_repository.dart            MỚI — list / create / saveFromMessage / delete
├── features/chat/
│   ├── outbox/send_failure_classifier.dart         SỬA — STICKER_DELETED / PERSONAL_STICKER_NOT_OWNED → l10n
│   ├── widgets/
│   │   ├── unified_composer_picker.dart            SỬA — mục "Của tôi", nút "+", Gần đây tra cả sticker của tôi
│   │   ├── message_context_menu.dart               SỬA — "Lưu thành sticker" (desktop + mobile)
│   │   ├── message_action_item.dart                SỬA — enum saveAsSticker
│   │   └── copy_image_action.dart                  SỬA — mở `attachmentImageBytes` dùng chung
│   └── sticker/personal/
│       ├── personal_sticker_collection_notifier.dart   MỚI — AsyncNotifier, khoá theo tài khoản
│       ├── personal_sticker_errors.dart                MỚI — mã lỗi → chuỗi l10n
│       ├── sticker_crop_rect.dart                      MỚI — toán khung cắt thuần
│       ├── sticker_crop_view.dart                      MỚI — widget khung cắt
│       ├── sticker_crop_dialog.dart                    MỚI — màn/hộp thoại cắt + nút Tạo
│       ├── sticker_image_preparation.dart              MỚI — decode engine + crop/resize/encode isolate
│       ├── personal_sticker_flows.dart                 MỚI — tạo từ máy / từ tin ảnh / từ tin sticker / xoá
│       └── personal_sticker_grid.dart                  MỚI — lưới "Của tôi", ô "+", menu xoá, trạng thái rỗng
└── l10n/app_vi.arb, app_en.arb (+ generated)       SỬA

chat_frontend/test/
├── data/personal_sticker_repository_test.dart                  MỚI
└── features/chat/sticker/personal/
    ├── sticker_crop_rect_test.dart                             MỚI
    ├── sticker_image_preparation_test.dart                     MỚI
    ├── personal_sticker_collection_notifier_test.dart          MỚI
    └── personal_sticker_grid_test.dart                         MỚI

docs-app-chat/api.md, docs-app-chat/data-model.md, .env.example, .env.prod.example   SỬA
```

**Structure Decision**: Theo đúng cấu trúc web-service + ứng dụng đa nền tảng sẵn có của repo.
- Backend đặt mọi thứ của sticker cá nhân vào gói con `chat/sticker/personal/`, cạnh sticker hệ thống mà nó mở rộng. Xoá tính năng = xoá gói con + V80 + 4 điểm sửa nhỏ, đúng nguyên tắc "dễ xoá".
- Frontend gom UI và luồng vào `features/chat/sticker/personal/`. Truy cập API nằm ở `data/`.

## Complexity Tracking

Không có vi phạm constitution cần biện minh.
