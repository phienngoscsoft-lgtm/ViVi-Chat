# Implementation Plan: Trạng thái hoạt động đồng nhất trên mọi thiết bị

**Branch**: `036-presence-status-sync` | **Date**: 2026-09-22 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/036-presence-status-sync/spec.md`

## Summary

Chuyển trạng thái hoạt động từ **mỗi máy tự suy ra** sang **máy chủ quyết định**.

Backend quét Centrifugo mỗi 20 giây bằng một lệnh duy nhất (`channels` với mẫu `system:*`) để biết ai đang mở ứng dụng, ghi mốc thời gian vào một bảng băm trong bộ nhớ, và phục vụ endpoint `GET /api/presence` cho mọi nền tảng. Ứng dụng khách bỏ hẳn việc suy diễn từ tín hiệu rời kênh — nguồn sai chính — và thay bằng một nguồn phát duy nhất hỏi theo lô.

Kết quả người dùng thấy: chấm xanh "Đang hoạt động" giống nhau trên điện thoại, máy tính và web; ngoài khoảng ân hạn 60 giây thì hiện "Truy cập N phút trước" kiểu Zalo.

## Technical Context

**Language/Version**: Java 17 (backend) · Dart 3.x / Flutter 3.x (frontend)

**Primary Dependencies**: Spring Boot 3.3.5 (`web`, `validation`, `data-jpa`), WebClient + Resilience4j (đã có trong `CentrifugoClient`), Riverpod, `package:http`. **Không thêm phụ thuộc mới nào** — xem [research.md](research.md) R2.

**Storage**: Bảng băm trong bộ nhớ tiến trình backend. **Không Postgres** (FR-025), **không Redis** (backend hiện chưa có client Redis nào; lý do đầy đủ ở research.md R2).

**Testing**: JUnit 5 + MockMvc + AssertJ + Testcontainers (backend, hậu tố `IT`) · `flutter test` + `mocktail` (frontend)

**Target Platform**: Backend Linux container · Frontend Android / iOS / Web / Windows / macOS

**Project Type**: Ứng dụng web + di động, backend và frontend tách riêng

**Performance Goals**: 1 lệnh Centrifugo mỗi 20 giây bất kể số người online (SC-007) · 1 yêu cầu mạng mỗi chu kỳ bất kể số người hiển thị (SC-006) · endpoint đọc ở mức micro giây (không I/O ngoài)

**Constraints**: Không chặn luồng đẩy thông báo đơn luồng (PERF-01, FR-024) · Centrifugo chết thì suy giảm mềm, không xoá trắng (FR-026) · khoảng ân hạn ≥ 2 × chu kỳ quét

**Scale/Scope**: ~200 người online đồng thời trên VPS 15 vCPU / 15Gi · 1 tiến trình backend · 1 node Centrifugo

## Constitution Check

*GATE: Phải qua trước Phase 0. Kiểm lại sau Phase 1.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| **I. Code dễ đọc** | ✅ ĐẠT | Tên nói ý đồ: `UserPresenceRegistry`, `PresenceScanScheduler`, `markOnline`, `lastActiveAt`. Mọi giá trị thời gian thành constant có tên trong properties, không magic number. |
| **II. Module theo nghiệp vụ** | ✅ ĐẠT | Package mới `com.example.chat.presence/` tự chứa controller / service / registry / dto. Frontend: model + repository ở `data/`, state ở `features/chat/state/`, không tạo `utils.dart`. |
| **III. Dễ mở rộng** | ✅ ĐẠT | Toàn bộ giá trị qua `@ConfigurationProperties`. Phụ thuộc qua constructor. `markOnline` idempotent — chạy lại cùng một tập cho cùng kết quả. |
| **IV. Không over-engineer** | ✅ ĐẠT | **Không** tách interface `PresenceStore` khi mới có một impl. **Không** thêm Redis. **Không** thêm tuỳ chọn ẩn trạng thái. Đường di trú khi cần nhiều tiến trình đã ghi ở research.md R2 nhưng không cài sẵn. |
| **V. Bảo mật** | ✅ ĐẠT | Không log userId kèm hành vi. Lọc quan hệ trước khi trả (FR-021). Người lạ và người chưa hoạt động trả cùng một hình dạng dữ liệu (FR-022) — tương tự nguyên tắc chống dò tài khoản ở đăng nhập. |
| **VI. Test ở biên** | ✅ ĐẠT | `PresenceControllerIT` có happy path + lọc riêng tư + vượt giới hạn lô + thiếu token. Unit test cho registry, cho quy tắc khoảng ân hạn, cho việc trích userId từ tên kênh. `@DisplayName` tiếng Việt, `@Nested`, trace `// FR-xxx`. |
| **VII. Vietnamese-first** | ✅ ĐẠT | Spec artifact, `@DisplayName`, comment "vì sao" đều tiếng Việt. Chuỗi hiển thị có cả `app_vi.arb` và `app_en.arb`. |

**Kết luận**: không có vi phạm. Bảng Complexity Tracking để trống.

**Kiểm lại sau Phase 1**: thiết kế cuối vẫn không thêm phụ thuộc, không thêm abstraction, không thêm bảng. Vẫn ✅.

## Project Structure

### Documentation (this feature)

```text
specs/036-presence-status-sync/
├── plan.md              # File này
├── spec.md              # Yêu cầu nghiệp vụ
├── research.md          # 7 quyết định kỹ thuật kèm bằng chứng trong mã
├── data-model.md        # Kiểu dữ liệu (không có migration)
├── quickstart.md        # Cách kiểm chứng + 10 kịch bản kiểm tay
├── contracts/
│   └── presence-api.yaml
├── checklists/
│   └── requirements.md
└── tasks.md             # Do /speckit-tasks tạo
```

### Source Code (repository root)

```text
chat-backend/src/main/java/com/example/chat/
├── presence/                          # MỚI — package feature tự chứa
│   ├── PresenceController.java        # GET /api/presence — chỉ nhận HTTP, trả DTO
│   ├── PresenceService.java           # Suy trạng thái + lọc quan hệ; không biết HTTP
│   ├── UserPresenceRegistry.java      # Bảng băm trong bộ nhớ + dọn mục cũ
│   ├── PresenceScanScheduler.java     # Quét Centrifugo 20s/lần trên luồng riêng
│   ├── ConversationPeerCache.java     # Nhớ tạm 60s tập người có quan hệ
│   └── PresenceDtos.java              # record DTO
├── centrifugo/
│   └── CentrifugoClient.java          # SỬA — thêm channels(pattern)
└── config/
    └── AppProperties.java             # SỬA — thêm nhóm presence

chat-backend/src/test/java/com/example/chat/presence/
├── PresenceControllerIT.java          # MỚI
├── PresenceServiceTest.java           # MỚI
└── UserPresenceRegistryTest.java      # MỚI

chat_frontend/lib/
├── data/
│   ├── models/user_presence.dart      # MỚI — {online, lastActiveAt}
│   └── presence_repository.dart       # MỚI — gọi GET /api/presence
├── features/chat/
│   ├── state/user_presence_state.dart # SỬA NHIỀU — Map<String,UserPresence>,
│   │                                  #   sổ đếm tham chiếu, một timer duy nhất
│   ├── state/presence_text.dart       # MỚI — định dạng "Truy cập N phút trước"
│   ├── global_chat_listener.dart      # SỬA — bỏ nhánh ChatLeaveEvent + updatePresenceList
│   ├── chat_screen.dart               # SỬA — _presenceText dùng state mới
│   ├── widgets/conversation_tile.dart # SỬA — một lời gọi
│   │   (avatar_with_presence.dart KHÔNG đổi — widget câm, nhận isOnline qua tham số)
│   ├── info/conversation_info_panel.dart
│   └── room/widgets/{room_members_list_view,room_leaders_view,room_deputies_dialog}.dart
├── services/centrifugo_service.dart   # SỬA — gỡ getPresenceUserIds nếu hết người dùng
└── l10n/{app_vi.arb, app_en.arb}      # SỬA — chuỗi "Truy cập N …"

chat_frontend/test/
├── features/chat/state/user_presence_state_test.dart   # MỚI
├── features/chat/state/presence_text_test.dart         # MỚI
└── data/presence_repository_test.dart                  # MỚI
```

**Structure Decision**: giữ đúng bố cục hiện có của repo — backend chia package theo nghiệp vụ (Nguyên tắc II) nên `presence/` là một package ngang hàng với `auth/`, `user/`, `centrifugo/`, tự chứa đủ bốn vai trò. Frontend giữ hướng phụ thuộc một chiều `features → data/services → core`: model và repository nằm ở `data/`, state và hiển thị nằm trong `features/chat/`. Hàm định dạng chuỗi đặt cạnh state presence chứ không gom vào file tiện ích chung.

## Thứ tự thực hiện

Ba lát cắt, mỗi lát tự kiểm chứng được:

1. **Lát 1 — nguồn chân lý ở backend** (US1, ưu tiên P1): `channels(pattern)` → registry → scheduler → endpoint → lọc riêng tư. Kiểm được hoàn toàn bằng `curl` mà chưa cần đụng frontend.
2. **Lát 2 — frontend đổi nguồn** (US1 trọn vẹn): repository + notifier một-timer + gỡ suy diễn từ tín hiệu rời kênh. Xong lát này là chấm xanh đã đúng và đồng nhất — giải quyết đúng lời phàn nàn ban đầu.
3. **Lát 3 — "Truy cập N phút trước"** (US2, US3): hàm định dạng + chuỗi l10n + gắn vào tiêu đề khung chat và bảng thông tin.

US4 (riêng tư) nằm sẵn trong lát 1 vì vá sau sẽ phải đổi giao kèo dữ liệu.

## Rủi ro đã lường trước

| Rủi ro | Dấu hiệu | Cách xử lý |
|---|---|---|
| `channels` quét O(tổng số kênh) | Centrifugo tốn CPU khi rất nhiều người online | Đã đo là chấp nhận được ở quy mô hiện tại (research.md R1). Nếu tăng 10 lần → đổi sang API `connections` hoặc giãn chu kỳ |
| Backend nhiều tiến trình trong tương lai | Trạng thái phân kỳ giữa các tiến trình | Ghi rõ là ràng buộc đã biết. Lúc cần thì tách interface và cắm kho chia sẻ — không cài sẵn hôm nay |
| Khoảng ân hạn đặt nhỏ hơn 2× chu kỳ quét | Trạng thái nhấp nháy | Kiểm tra bất biến lúc khởi động, fail fast |
| Timer frontend rò khi hot-reload / đổi tài khoản | Nhiều timer chạy song song | `ref.watch(currentAccountIdProvider)` đã dựng lại notifier khi đổi chủ phiên; `dispose` phải huỷ timer. Có test riêng |
| `select()` bị bỏ khi đổi kiểu state | Cả danh sách trò chuyện rebuild theo mỗi thay đổi trạng thái | Giữ nguyên dạng `select()` ở cả 6 nơi tiêu thụ; đã có test perf `presence_rebuild_test.dart` canh việc này |

## Complexity Tracking

Không có vi phạm constitution cần biện minh.
