<!--
Sync Impact Report
==================
- Version change: (template, chưa ratify) → 1.0.0
- Modified principles: n/a (lần ratify đầu tiên — 7 nguyên tắc được chuyển từ CLAUDE.md
  "Nguyên tắc cốt lõi" thành constitution chính thức)
- Added sections:
  - Core Principles (I–VII)
  - Ràng buộc kỹ thuật & Stack
  - Quy trình phát triển & Quality Gates
  - Governance
- Removed sections: n/a
- Templates:
  - ✅ .specify/templates/plan-template.md — Constitution Check đọc gate động từ file này,
    không cần sửa.
  - ✅ .specify/templates/spec-template.md — không tham chiếu nguyên tắc cụ thể, tương thích.
  - ✅ .specify/templates/tasks-template.md — cập nhật dòng "Tests are OPTIONAL" cho khớp
    Nguyên tắc VI (test bắt buộc ở biên HTTP/DB).
- Follow-up TODOs: không có.
-->

# app-chat Constitution

## Core Principles

### I. Code dễ đọc, rõ ràng rành mạch

Code được viết cho người đọc sau, không phải cho người viết hôm nay.

- Tên class/method/biến PHẢI nói lên ý đồ (`findActiveUserByUsername`, không phải
  `getUser`); đọc tên xong là hiểu, không cần đọc thân hàm để đoán.
- Một hàm làm một việc. Nếu phải dùng "và" để mô tả → tách. Thân hàm ≤ ~30 dòng,
  tham số ≤ 4, lồng nhau ≤ 2 cấp; vượt thì early-return hoặc tách hàm.
- KHÔNG viết tắt vô nghĩa (`u`, `usr`, `mgr`), trừ scope rất nhỏ hoặc thuật ngữ
  chuẩn (`id`, `dto`, `req`).
- KHÔNG magic number / magic string — đẩy lên constant có tên hoặc enum.
- Comment giải thích "vì sao" (ràng buộc ngầm, workaround, invariant), KHÔNG giải
  thích "cái gì" — code đã nói điều đó.
- Format & lint là bắt buộc: backend theo style hiện có; frontend chạy
  `dart format .` trước khi commit.

**Lý do**: chi phí lớn nhất của codebase là chi phí đọc-hiểu; mọi quy tắc trên đều
giảm trực tiếp chi phí đó.

### II. Phân chia module theo nghiệp vụ — separation of concerns

- Backend: package theo feature dưới `com.example.chat` (`auth/`, `user/`,
  `chat/dm/`, `chat/room/`, `centrifugo/`…), KHÔNG gom theo layer kỹ thuật
  (`controllers/`, `services/`).
- Mỗi feature backend tách 4 vai trò: Controller (chỉ nhận HTTP, không business
  logic, không gọi repository trực tiếp) / Service (business logic, không biết
  HTTP) / Repository (chỉ truy cập dữ liệu) / Dto ≠ Entity ≠ domain record —
  KHÔNG lộ entity ra controller.
- Frontend Flutter tách `core/` → `data/` → `services/` → `features/<feature>/`;
  widget KHÔNG gọi `http` trực tiếp — luôn qua repository.
- Hướng phụ thuộc một chiều: `features → data/services → core`. KHÔNG có chiều
  ngược, KHÔNG có vòng phụ thuộc giữa các feature.
- KHÔNG tạo `utils.dart` / `Helpers.java` chung chung — util phải thuộc về một
  domain rõ ràng.

**Lý do**: ranh giới theo nghiệp vụ giữ cho mỗi thay đổi nằm gọn trong một thư mục,
review và xoá bỏ đều dễ.

### III. Dễ mở rộng, dễ bảo trì

- Boundary ở interface, không ở implementation: service phụ thuộc facade/interface
  (`UserRepository`), không phụ thuộc implementation cụ thể.
- Open/Closed thực dụng: thêm tính năng tương tự bằng class/strategy mới, không
  sửa code cũ đang chạy đúng.
- Cấu hình qua `application.yml` + `@ConfigurationProperties` — KHÔNG hard-code
  URL, secret, TTL, limit trong code.
- Phụ thuộc rõ ràng qua constructor (`@RequiredArgsConstructor`); KHÔNG field
  injection, KHÔNG service locator.
- Idempotent ở chỗ cần (publish message, tạo user, init resource) để dễ retry,
  dễ test.

### IV. Không over-engineer — nhưng không bừa bãi

- KHÔNG thêm abstraction (interface, factory, generic) khi chưa có nhu cầu thứ
  hai. Ba dòng giống nhau tốt hơn một abstraction sai.
- KHÔNG thêm tham số / flag "phòng khi cần".
- Đồng thời KHÔNG nhân bản logic: cùng một quy tắc lặp ở 3 chỗ là tín hiệu cần tách.
- Khi không chắc: chọn cách dễ xoá. Code dễ xoá > code dễ tái sử dụng.

**Lý do**: abstraction sai đắt hơn duplication; module xoá được là module không
gây nợ.

### V. Bảo mật là bắt buộc, không phải tính năng

- KHÔNG commit secret (`.env`, key files, config chứa secret thật).
- KHÔNG log password, token, HMAC secret, dữ liệu PII.
- Secret (`APP_JWT_SECRET`, `CENTRIFUGO_HMAC_SECRET`…) đọc từ env; giá trị mặc
  định trong code chỉ là placeholder dev.
- Login PHẢI trả cùng message cho "user không tồn tại" và "sai password"
  (chống user enumeration). BCrypt cost = 10.

### VI. Test ở biên, mô tả rõ ràng (NON-NEGOTIABLE)

- Mọi endpoint công khai PHẢI có ít nhất 1 integration test (happy path + 1 error
  path). Test là tài liệu sống cho hành vi mong đợi.
- Backend: JUnit 5 + MockMvc + AssertJ; integration test dùng Testcontainers
  Postgres, hậu tố `IT`. Frontend: `flutter test`, mock bằng `mocktail`.
- Mọi test backend PHẢI có `@DisplayName` tiếng Việt mô tả hành vi nghiệp vụ,
  tên method theo `should<Behavior>_when<Condition>`, thân test theo AAA,
  tổ chức `@Nested` theo nhóm hành vi, mỗi test verify một hành vi.
- Test trace tới spec khi liên quan Functional Requirement
  (comment `// FR-xxx: …`).

**Lý do**: test ở biên khóa chặt contract; mô tả rõ biến bộ test thành tài liệu
review được mà không cần đọc thân test.

### VII. Vietnamese-first

- Mọi giao tiếp với người dùng, tài liệu phát triển (`docs-app-chat/`), spec
  artifact, `@DisplayName` của test PHẢI bằng tiếng Việt.
- Tên định danh trong code (class, method, biến) bằng tiếng Anh theo chuẩn
  ngành; comment giải thích "vì sao" ưu tiên tiếng Việt.

## Ràng buộc kỹ thuật & Stack

Stack đã chốt — thay đổi thành phần nào phải qua amendment constitution hoặc ADR
trong `docs-app-chat/architecture.md`:

- Backend: Spring Boot 3.3.5 / Java 17 / Maven; `spring-security-crypto` (BCrypt
  only — KHÔNG bật full Spring Security), `jjwt 0.12.x`, Flyway, PostgreSQL.
- Frontend: Flutter 3.x / Dart 3.x; Riverpod, go_router, `package:http`,
  `flutter_secure_storage`, package `centrifuge`.
- Realtime: Centrifugo v6 (Redis engine ở prod). Storage file: MinIO (S3 API).
- Triển khai: self-host qua docker-compose (`docker-compose.dev.yml` /
  `docker-compose.prod.yml`), Nginx làm reverse proxy + TLS.
- Kiến trúc 3 thành phần: `chat_frontend ⇄ chat-backend (:8080) ⇄ centrifugo (:8000)`.
  Backend là nguồn sự thật duy nhất cấp token cho dịch vụ realtime/media bên thứ ba.

## Quy trình phát triển & Quality Gates

- Feature mới đi qua Spec Kit: `specify → (clarify) → plan → tasks → (analyze)
  → implement`, artifact sống trong `specs/NNN-<slug>/`.
- Git: branch chính `main`; nhánh feature `feat/<scope>-<short>` hoặc Spec Kit
  `NNN-<slug>`; commit theo Conventional Commits.
- Definition of Done (mọi thay đổi):
  1. Có test (unit; integration nếu chạm boundary HTTP/DB).
  2. `mvn verify` xanh (backend), `flutter test` xanh (frontend) nếu liên quan.
  3. Tài liệu chạm tới được cập nhật (`docs-app-chat/api.md`, `roadmap.md`,
     spec artifact…).
  4. Test thủ công end-to-end nếu thay đổi UI / luồng realtime.
  5. Không secret / log nhạy cảm bị commit.
- Khi xung đột giữa "nhanh" và "rõ ràng / dễ bảo trì" → ưu tiên rõ ràng.

## Governance

- Constitution này đứng trên mọi quy ước khác trong repo; CLAUDE.md và
  `docs-app-chat/dev-guide.md` là hướng dẫn vận hành chi tiết và PHẢI nhất quán
  với constitution.
- Amendment: sửa file này kèm lý do trong commit message (`docs: amend
  constitution to vX.Y.Z (...)`), cập nhật Sync Impact Report và propagate sang
  các template `.specify/templates/*` bị ảnh hưởng.
- Versioning theo semver: MAJOR = bỏ/định nghĩa lại nguyên tắc không tương thích;
  MINOR = thêm nguyên tắc/section hoặc mở rộng đáng kể; PATCH = làm rõ câu chữ.
- Mọi review (PR hoặc review gate của Spec Kit) PHẢI đối chiếu tuân thủ
  constitution; vi phạm Constitution Check trong plan phải được ghi vào bảng
  Complexity Tracking kèm lý do, hoặc sửa thiết kế.

**Version**: 1.0.0 | **Ratified**: 2026-07-17 | **Last Amended**: 2026-07-17
