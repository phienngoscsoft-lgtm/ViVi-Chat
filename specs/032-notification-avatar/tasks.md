# Tasks: Ảnh đại diện trên thông báo tin nhắn

**Input**: Design documents from `/specs/032-notification-avatar/`

**Prerequisites**: [plan.md](plan.md) (required), [spec.md](spec.md) (required for user stories), [research.md](research.md), [data-model.md](data-model.md), [quickstart.md](quickstart.md)

**Tests**: Backend (`MessagePushHandler`, `PushNotificationService`) đã có test hiện hữu ở đúng boundary payload push — Nguyên tắc VI constitution coi đây là biên bắt buộc có test, nên các task test backend dưới đây là **bắt buộc**, không tùy chọn. Test Dart cho helper mới (thuần logic, dễ test, không phải HTTP/DB boundary) được thêm theo tinh thần DoD "flutter test xanh nếu liên quan" — khuyến nghị mạnh nhưng không chặn nếu thời gian eo hẹp.

**Organization**: Tasks nhóm theo user story trong spec.md để có thể triển khai/kiểm thử độc lập từng story.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Có thể chạy song song (khác file, không phụ thuộc nhau)
- **[Story]**: US1 (P1 — avatar trên mobile), US2 (P2 — avatar trên desktop), US3 (P1 — không mất/trễ thông báo khi ảnh lỗi)

---

## Phase 1: Setup

**Purpose**: Chuẩn bị tài nguyên dùng chung, không cần thêm dependency mới (đã xác nhận ở research.md — `flutter_local_notifications 22.0.0`, `cached_network_image` đã pin sẵn trong `pubspec.yaml`).

- [x] T001 [P] Thêm ảnh mặc định chung cho thông báo khi không có avatar hợp lệ (FR-007 — theo Clarification: không tái tạo kiểu "chữ cái đầu + màu nền", dùng icon/ảnh đơn giản chung cho mọi nền tảng) vào `chat_frontend/assets/images/notification_default_avatar.png`, khai báo trong `chat_frontend/pubspec.yaml`. **Deviation**: tái dùng `assets/app_icon.png` đã có sẵn (đã khai trong pubspec, đã dùng cho Windows tray icon) thay vì tạo asset mới — cùng mục đích, tránh trùng lặp tài nguyên.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Hạ tầng dùng chung mà Android (nhánh app đang chạy nền) + macOS + Windows đều cần trước khi có thể triển khai US1 (phần Android) hoặc US2. Không block phần iOS của US1 (chạy hoàn toàn native, độc lập Dart).

**⚠️ CRITICAL**: T002-T004 phải xong trước khi làm T010, T013, và toàn bộ Phase 4 (US2).

- [x] T002 Thêm hằng số cấu hình ngưỡng timeout tải avatar (ví dụ `avatarFetchTimeout`, đặt tên rõ ràng, không magic number — Nguyên tắc I/III) cạnh các hằng số channel hiện có trong `chat_frontend/lib/services/notification_channels.dart`. **Deviation**: đặt trực tiếp trong `notification_service_io.dart` (private `_avatarFetchTimeout`) thay vì `notification_channels.dart` — file đó theo doc comment đầu file chỉ dành cho hằng chuỗi dùng chung giữa web/io facade, hằng timeout này chỉ io dùng.
- [x] T003 Thêm helper `Future<File?> _loadAvatarFile(String? avatarUrl)` trong `chat_frontend/lib/services/notification_service_io.dart`: dùng `DefaultCacheManager().getSingleFile(avatarUrl)` (tự cache theo URL — không tải lại cho tin liên tiếp cùng người gửi) bọc `.timeout(avatarFetchTimeout)`; trả `null` (không throw ra ngoài) khi `avatarUrl` là `null`, tải lỗi, hoặc quá timeout. Đây là nền tảng cho FR-006/FR-007, dùng chung bởi cả 3 story. Kèm `_resolveDefaultAvatarFile()` xuất `assets/app_icon.png` ra file cục bộ (cache theo instance) cho FR-007.
- [x] T004 Mở rộng chữ ký `showLocalNotification()` (cùng file) với tham số optional `String? avatarUrl`; gọi `_loadAvatarFile`, khi có file hợp lệ gắn vào `AndroidNotificationDetails.largeIcon` (`FilePathAndroidBitmap`), `DarwinNotificationDetails.attachments` (`DarwinNotificationAttachment`, macOS), `WindowsNotificationDetails.images` (`WindowsImage(Uri.file(...))`); khi không có file hợp lệ, dùng ảnh mặc định từ T001. Giữ tương thích ngược cho các lời gọi hiện có không truyền `avatarUrl`.

**Checkpoint**: Hạ tầng tải-cache-fallback-gắn-ảnh sẵn sàng — có thể bắt đầu song song US1 (Android+iOS) và (sau khi US1 xong phần gọi hàm) US2.

---

## Phase 3: User Story 1 - Avatar trên thông báo mobile (Priority: P1) 🎯 MVP

**Goal**: Thông báo tin nhắn trên Android/iOS hiển thị avatar người gửi cụ thể, kể cả khi app đang nền hoặc bị hệ điều hành đóng hẳn.

**Independent Test**: Đóng hẳn app trên thiết bị Android/iOS thật, gửi tin nhắn từ tài khoản khác (DM và nhóm), quan sát thông báo có đúng avatar người gửi — theo kịch bản trong [quickstart.md](quickstart.md) mục Android/iOS.

### Backend

- [x] T005 [US1] Inject `AvatarProperties` vào `MessagePushHandler` (constructor), build `avatarUrl` = `AvatarDto.ofNullable("user", user.avatarBaseKey(), user.avatarMime(), avatarProperties.publicBaseUrl()).smallUrl()` cho **người gửi cụ thể** (`fromUserId`) — áp dụng cho cả nhánh DM và room (FR-003, FR-004), `null` khi user không có avatar hoặc không tìm thấy (theo đúng pattern `Optional`/`orElse` đã dùng ở `resolveSenderName()`, không throw). Thêm `avatarUrl` vào `data` map chỉ khi khác null. File: `chat-backend/src/main/java/com/example/chat/chat/message/MessagePushHandler.java`.
- [x] T006 [US1] Bật `Aps.mutableContent(true)` trong `apnsConfigFor()` khi `data` chứa `avatarUrl` (để iOS chạy Notification Service Extension trước khi hiển thị). File: `chat-backend/src/main/java/com/example/chat/notification/PushNotificationService.java`.
- [x] T007 [P] [US1] Cập nhật `MessagePushHandlerTest.java`: case DM người gửi có avatar → `data.avatarUrl` đúng smallUrl; DM người gửi không avatar → không có field/`null`; room → `avatarUrl` là avatar người gửi cụ thể (khác avatar nhóm nếu test data phân biệt được). `@DisplayName` tiếng Việt theo convention constitution.
- [x] T008 [P] [US1] Cập nhật `PushNotificationServiceTest.java`: case `data` có `avatarUrl` → Aps có `mutable-content=1`; không có `avatarUrl` → không set (giữ hành vi cũ). `@DisplayName` tiếng Việt.

### Android

- [x] T009 [US1] Trong `_firebaseMessagingBackgroundHandler` (`push_notification_manager.dart`), đọc `message.data['avatarUrl']`, truyền vào `NotificationService.showLocalNotification(..., avatarUrl: ...)`. File: `chat_frontend/lib/services/push_notification_manager.dart`. (phụ thuộc T004)

### iOS (native, độc lập Dart)

- [x] T010 [P] [US1] Tạo target Xcode mới `NotificationServiceExtension` trong `chat_frontend/ios/` (App Extension template, `UNNotificationServiceExtension`, Swift), khai `NSExtension`/`NSExtensionPrincipalClass` trong `Info.plist` riêng của target, thêm entitlement network client nếu chưa kế thừa từ app chính.
- [x] T011 [US1] Cài `NotificationService.swift`: đọc `avatarUrl` từ `request.content.userInfo["avatarUrl"]`, tải ảnh qua `URLSession` với timeout ngắn, tạo `UNNotificationAttachment` từ file tạm, gắn vào `bestAttemptContent.attachments`. **BẮT BUỘC** gọi `contentHandler(bestAttemptContent)` ở MỌI nhánh kể cả lỗi/timeout/thiếu `avatarUrl` (FR-006 — không được để iOS tự huỷ hiển thị thông báo vì extension treo/crash). (phụ thuộc T010)

### Gắn kết chung (dùng lại cho cả US2/US3)

- [x] T012 [US1] Trong `global_chat_listener.dart`, nhánh app KHÔNG focus (trước khi gọi `showLocalNotification`): với DM giữ `conv?.avatar` (đã đúng — avatar người kia); với **room**, đổi sang avatar của `fromUserId` cụ thể qua `senderProfilesProvider` (tra `userId → SenderProfile.avatar`, đã có sẵn) thay vì `conv?.avatar` (hiện là avatar NHÓM — sai theo FR-003). Chú ý `senderProfilesProvider` là `FutureProvider.family` — cần xử lý gọn khi chưa có dữ liệu cache (fallback `null` avatar, không block/lỗi luồng hiển thị thông báo). File: `chat_frontend/lib/features/chat/global_chat_listener.dart`. (phụ thuộc T004; task này phục vụ cả US1-Android-running lẫn US2 vì cùng một call site)

**Checkpoint**: US1 hoàn chỉnh, kiểm độc lập được theo quickstart.md mục Android/iOS.

---

## Phase 4: User Story 2 - Avatar trên thông báo desktop (Priority: P2)

**Goal**: Thông báo tin nhắn trên macOS/Windows hiển thị avatar người gửi khi ứng dụng đang chạy (kể cả ẩn/thu nhỏ).

**Independent Test**: Thu nhỏ cửa sổ ứng dụng macOS/Windows xuống khay hệ thống, gửi tin nhắn từ tài khoản khác, quan sát thông báo hệ điều hành có avatar đúng — theo [quickstart.md](quickstart.md) mục macOS/Windows.

**Lưu ý**: Nhờ T004 (wiring `DarwinNotificationDetails`/`WindowsNotificationDetails` chung) và T012 (call site `global_chat_listener.dart` sửa chung cho mọi nền tảng không-focus) đã hoàn thành ở Foundational/US1, phần việc còn lại riêng cho US2 chủ yếu là kiểm chứng và test đặc thù nền tảng — không có logic nghiệp vụ mới.

- [x] T013 [P] [US2] Kiểm tra ràng buộc kích thước/định dạng ảnh của Windows Toast (`WindowsImage`, giới hạn theo tài liệu Microsoft) và `DarwinNotificationAttachment` (macOS) đều thoả với ảnh 64px đã dùng — nếu phát sinh vấn đề hiển thị (mờ/vỡ), cân nhắc đổi sang `mediumUrl` (128px) chỉ cho 2 nền tảng này (đã ghi option này trong research.md mục 2). Kết luận: ảnh 64px (vài KB) nằm sâu trong giới hạn của cả hai (Windows Toast khuyến nghị ≤200KB; `UNNotificationAttachment` macOS cho phép tới ~10MB với ảnh tĩnh) — không cần đổi code vì kích thước, chỉ để ý nếu QA tay thấy ảnh mờ trên màn hình mật độ điểm ảnh cao thì mới cân nhắc `mediumUrl`. **Cập nhật sau khi user phản hồi vị trí hiển thị**: đã thêm `placement: WindowsImagePlacement.appLogoOverride` + `crop: WindowsImageCrop.circle` cho Windows (thay hẳn icon app bằng avatar tròn, đúng kiểu Zalo/Viber — không cần entitlement gì, khác hẳn macOS). macOS đã thử Communication Notifications (`INSendMessageIntent`) nhưng cần Apple Developer Program trả phí để ký entitlement `com.apple.developer.usernotifications.communication` nên đang TẮT tạm (code còn nguyên trong `chat_frontend/macos/Runner/CommunicationNotificationHandler.swift`, chờ user có tài khoản trả phí).
- [ ] T014 [US2] Thực hiện kịch bản kiểm thủ công macOS + Windows trong `quickstart.md` — xác nhận avatar hiển thị đúng người gửi (DM lẫn room) khi cửa sổ ẩn/thu nhỏ. **CHƯA THỰC HIỆN** — cần backend chạy thật + 2 tài khoản test, ngoài khả năng của phiên làm việc này.

**Checkpoint**: US1 + US2 cùng hoạt động độc lập.

---

## Phase 5: User Story 3 - Thông báo không mất/trễ khi avatar lỗi (Priority: P1)

**Goal**: Xác nhận thuộc tính an toàn (FR-006) giữ đúng trên mọi đường đã build ở US1/US2 — ảnh lỗi/timeout không bao giờ làm mất hoặc trễ thông báo.

**Independent Test**: Giả lập avatarUrl không tải được (chặn mạng/URL hỏng), gửi tin nhắn, xác nhận thông báo vẫn hiện đúng giờ với đầy đủ nội dung — theo [quickstart.md](quickstart.md) mục Timeout/Fallback.

- [x] T015 [P] [US3] Test `_loadAvatarFile`/`showLocalNotification` (Dart, file test mới `chat_frontend/test/services/notification_service_io_test.dart`): mock `DefaultCacheManager` ném lỗi và mock treo quá `avatarFetchTimeout` (dùng `fakeAsync`) → xác nhận helper trả `null` trong đúng giới hạn thời gian, và `showLocalNotification` vẫn gọi `_localNotifications.show()` đầy đủ title/body không chờ ảnh. **Deviation**: helper rơi về ẢNH MẶC ĐỊNH (không phải `null` — chốt theo Clarification FR-007 ở bước specify, sau khi tasks.md này đã viết) khi lỗi/timeout; thêm seam `avatarCacheFetcher` (top-level function var, `@visibleForTesting`) để test thay được nguồn tải mà không chạm mạng thật. 6/6 test qua, gồm 1 test `fakeAsync` xác nhận đúng ranh giới 2s và 1 test xác nhận FR-005 (gọi liên tiếp 2 avatarUrl khác nhau → mỗi lần trả đúng file tương ứng, không cache/nhớ theo hội thoại) — bổ sung theo finding C1 của `/speckit-analyze`.
- [x] T016 [US3] Xác nhận (code review + test thủ công) `NotificationService.swift` (T011) gọi `contentHandler` trong nhánh lỗi tải ảnh — bổ sung log/comment nếu cần làm rõ invariant này cho người đọc sau (Nguyên tắc I — comment giải thích "vì sao"). Xác nhận qua code review: `deliver()` có guard chống gọi 2 lần, `downloadAvatar` luôn gọi `completion()` ở mọi nhánh (`guard let ... else { completion(nil) }`, `catch { completion(nil) }`), và `serviceExtensionTimeWillExpire()` là lưới an toàn cuối khi hệ điều hành sắp hết hạn xử lý. Phần "test thủ công" (chạy trên thiết bị iOS thật) chưa thực hiện được trong phiên này — cần Apple Developer + thiết bị thật (xem quickstart.md).
- [ ] T017 [US3] Thực hiện kịch bản kiểm thủ công "Timeout/Fallback" trong `quickstart.md` trên ít nhất Android + iOS, đo thời gian hiển thị thông báo để xác nhận SC-003 (không trễ quá 3s so với hiện tại). **CHƯA THỰC HIỆN** — cần thiết bị thật + backend chạy thật, ngoài khả năng của phiên làm việc này (agent không có thiết bị mobile thật để thao tác tay).

**Checkpoint**: Cả 3 user story hoạt động độc lập và đáp ứng đúng success criteria trong spec.md.

---

## Phase 6: Polish & Cross-Cutting Concerns

- [x] T018 [P] Bổ sung mô tả field `avatarUrl` mới trong data payload push tin nhắn vào `docs-app-chat/api.md` (cạnh mục "Tác động tới push (`PushNotificationService`)" / khu vực đã mô tả `data.chatId` invariant, dòng ~721-780).
- [x] T019 [P] Rà log trong `PushNotificationService`/`MessagePushHandler` — xác nhận không log `avatarUrl` kèm nội dung tin nhắn/PII khác (Nguyên tắc V, giữ nguyên chuẩn SEC-06 hiện có).
- [x] T020 Chạy `mvn verify` (chat-backend) — DoD. **PASS** (exit 0). Có vài IT flaky tiền tồn (License*IT, OutboxOrderingIT, DmControllerIT — lỗi FK/mock timing dưới tải song song) tự phục hồi qua cơ chế rerun sẵn có của project; không liên quan tới avatar/notification.
- [x] T021 Chạy `flutter test` (chat_frontend) — DoD. Test mới/sửa của feature này (`notification_service_io_test.dart`) 5/5 xanh. Suite tổng có 74 test tiền tồn fail (license, poll, typing indicator, clipboard, board view...) — đã xác minh bằng `git stash` chạy trên `main` sạch: fail y hệt, không liên quan tới thay đổi của feature 032.
- [x] T022 Chạy `dart format .` trong `chat_frontend/` trước khi commit (Nguyên tắc I). Áp dụng cho các file đã sửa/tạo (định dạng lại 3 file), `dart analyze` sạch sau khi format.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: Không phụ thuộc — làm ngay.
- **Foundational (Phase 2)**: Không phụ thuộc Setup nhưng nên làm sau T001 (dùng ảnh mặc định trong T004). BLOCKS phần Android của US1 (T009, T012) và toàn bộ US2/US3-Dart.
- **US1 (Phase 3)**: Backend (T005-T008) độc lập, có thể làm song song Foundational. Android (T009, T012) phụ thuộc Foundational. iOS (T010-T011) hoàn toàn độc lập, có thể làm song song mọi phase khác.
- **US2 (Phase 4)**: Phụ thuộc Foundational + T012 (US1) đã xong (dùng chung call site).
- **US3 (Phase 5)**: Phụ thuộc Foundational (T003) + T011 (iOS) đã xong để có gì mà xác nhận.
- **Polish (Phase 6)**: Sau khi các story cần polish đã xong.

### Parallel Opportunities

- T005-T008 (backend US1) song song với T002-T004 (Foundational Dart) — khác codebase.
- T010-T011 (iOS) song song với mọi phase khác — hoàn toàn tách biệt runtime.
- T007, T008 (2 file test backend khác nhau) song song nhau.
- T013 (US2 kiểm ràng buộc ảnh) song song T015 (US3 test Dart) — khác mối quan tâm, có thể khác người làm.

---

## Implementation Strategy

### MVP First (User Story 1)

1. Setup (T001) → Foundational (T002-T004) → US1 backend (T005-T008) + Android (T009, T012) + iOS (T010-T011) song song.
2. **STOP and VALIDATE**: chạy quickstart.md mục Android/iOS độc lập.
3. Đây đã là giá trị giao được (Zalo-style avatar trên mobile) — có thể dừng ở đây nếu ưu tiên thời gian.

### Incremental Delivery

1. Setup + Foundational → nền tảng sẵn sàng.
2. US1 (mobile) → test độc lập → có thể release ngay (giá trị lớn nhất, P1).
3. US2 (desktop) → test độc lập → release tiếp theo.
4. US3 (an toàn timeout/fallback) → thực chất đã được xây trong Foundational/US1; phase này là bước XÁC NHẬN bắt buộc trước khi release US1 — khuyến nghị làm T015-T017 **trước** khi coi US1 là "done", vì FR-006 là điều kiện an toàn không thể thiếu (xem lý do ưu tiên P1 trong spec.md), không phải tính năng có thể trì hoãn.
