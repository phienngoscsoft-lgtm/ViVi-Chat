---
name: "speckit-flow"
description: "Orchestrate toàn bộ Spec-Driven-Development pipeline cho một feature: specify → (clarify) → plan → tasks → (analyze) → implement, với review gate giữa các stage."
argument-hint: "Mô tả feature cần phát triển, kèm flag tùy chọn: --from=specify|plan|tasks|implement, --skip-clarify, --skip-analyze, --auto (bỏ qua review gate)"
compatibility: "Requires spec-kit project structure with .specify/ directory and the speckit-* skills installed"
metadata:
  author: "app-chat"
  version: "1.0.0"
user-invocable: true
disable-model-invocation: false
---

## User Input

```text
$ARGUMENTS
```

You **MUST** parse the user input before proceeding. The text after `/speckit-flow` is the feature description plus optional flags.

## Mục đích

Skill này là một orchestrator chạy lần lượt các skill speckit-* để hoàn tất một vòng SDD (Spec-Driven Development) cho một tính năng. Thay vì người dùng phải nhớ từng bước, họ chỉ cần gọi:

```
/speckit-flow Hệ thống đăng ký/đăng nhập với JWT app token
```

## Cách parse flag

Tách `$ARGUMENTS` thành `FEATURE_DESCRIPTION` (mô tả) + flags. Các flag được hỗ trợ:

| Flag | Ý nghĩa | Mặc định |
|------|---------|----------|
| `--from=<stage>` | Bắt đầu từ stage (`specify`, `clarify`, `plan`, `tasks`, `analyze`, `implement`). Hữu ích khi feature đã có sẵn spec/plan. | `specify` |
| `--skip-clarify` | Bỏ qua bước `/speckit-clarify` | false |
| `--skip-analyze` | Bỏ qua bước `/speckit-analyze` | false |
| `--auto` | Không pause cho review gate giữa các stage (chạy thẳng đến implement) | false |
| `--no-implement` | Dừng trước `/speckit-implement` (chỉ tạo spec + plan + tasks) | false |

Nếu user không cung cấp flag nào, mặc định là chạy: specify → clarify → plan → analyze → implement, có review gate sau specify, plan và tasks.

## Pipeline

Pipeline gồm các stage sau, mỗi stage gọi đến một skill speckit-* tương ứng:

| Order | Stage | Skill được gọi | Output | Review gate sau stage? |
|-------|-------|----------------|--------|------------------------|
| 1 | specify | `speckit-specify` | `specs/<feature>/spec.md` | YES (trừ khi `--auto`) |
| 2 | clarify | `speckit-clarify` | Cập nhật `spec.md` | NO |
| 3 | plan | `speckit-plan` | `specs/<feature>/plan.md` + design artifacts | YES (trừ khi `--auto`) |
| 4 | tasks | `speckit-tasks` | `specs/<feature>/tasks.md` | YES (trừ khi `--auto`) |
| 5 | analyze | `speckit-analyze` | Báo cáo cross-artifact | NO |
| 6 | implement | `speckit-implement` | Code thật + cập nhật tasks | NO (đã review trước đó) |

## Outline thực thi

Khi skill được kích hoạt, làm theo các bước sau:

### Bước 1 — Parse arguments

1. Đọc `$ARGUMENTS`. Nếu trống, in hướng dẫn sử dụng và dừng.
2. Tách phần mô tả feature (mọi token không phải flag) và các flag.
3. Xác định danh sách stage thực sự phải chạy dựa trên `--from`, `--skip-*`, `--no-implement`, `--auto`.
4. In ra một bảng tóm tắt (stage nào sẽ chạy, review gate ở đâu) để user biết kế hoạch.

### Bước 2 — Pre-flight check

1. Kiểm tra thư mục `.specify/` tồn tại. Nếu không, đề xuất chạy speckit init.
2. Kiểm tra `.specify/memory/constitution.md` — nếu còn là template (chứa `[PROJECT_NAME]`, `[PRINCIPLE_1_NAME]`...), CẢNH BÁO user nên chạy `/speckit-constitution` trước. Hỏi user có muốn tiếp tục không (chỉ hỏi 1 lần ở đây, không hỏi nữa trong pipeline).
3. Kiểm tra git status — nếu có nhiều file đang dirty không liên quan, hỏi user có muốn stash trước không.

### Bước 3 — Chạy lần lượt từng stage

Với mỗi stage trong danh sách:

1. **Thông báo bắt đầu**: In `\n=== Stage N/M: <stage-name> ===` để user biết đang ở đâu.
2. **Gọi skill tương ứng** thông qua tool `Skill` với tên `speckit-<stage>` và truyền `FEATURE_DESCRIPTION` (hoặc các argument đặc thù — xem mapping bên dưới).
3. **Sau khi skill hoàn tất**:
   - Đọc artifact vừa tạo (spec.md / plan.md / tasks.md) để xác nhận file thực sự tồn tại và không trống.
   - In summary ngắn (3-5 dòng) về nội dung artifact.
4. **Review gate** (chỉ với specify, plan, tasks; bỏ qua nếu `--auto`):
   - Dừng và hỏi user: "Review **<artifact-path>** trước khi sang stage tiếp theo. Tiếp tục? (approve/edit/abort)"
   - `approve` → sang stage tiếp theo.
   - `edit` → in path để user mở file chỉnh tay; chờ user nói "tiếp tục" rồi mới sang stage sau.
   - `abort` → dừng pipeline, in trạng thái cuối cùng.

### Bước 4 — Mapping stage → skill argument

| Stage | Skill | Argument truyền vào |
|-------|-------|---------------------|
| specify | speckit-specify | `FEATURE_DESCRIPTION` (toàn bộ phần mô tả người dùng nhập) |
| clarify | speckit-clarify | empty (skill tự đọc spec mới nhất) |
| plan | speckit-plan | empty (skill tự đọc spec) — chỉ truyền nếu user có thêm hint kỹ thuật |
| tasks | speckit-tasks | empty |
| analyze | speckit-analyze | empty |
| implement | speckit-implement | empty (skill đọc tasks.md) |

### Bước 5 — Kết thúc

Sau khi tất cả stage hoàn tất (hoặc khi dừng giữa chừng), in báo cáo tổng kết:

```
✅ speckit-flow hoàn tất cho feature: <FEATURE_DESCRIPTION>
   - Spec:  specs/<feature>/spec.md
   - Plan:  specs/<feature>/plan.md
   - Tasks: specs/<feature>/tasks.md (X/Y tasks done)
   - Branch: <git-branch>

Bước tiếp theo gợi ý:
   - Chạy test: <test-command tùy stack>
   - Tạo PR: gh pr create
   - Hoặc tiếp tục stage còn lại với: /speckit-flow --from=<stage> ...
```

## Examples

### Ví dụ 1 — Full flow từ đầu

```
/speckit-flow Hệ thống đăng ký/đăng nhập với JWT app token, dùng Spring Boot Security + Postgres users table
```

Sẽ chạy: specify → review → clarify → plan → review → tasks → review → analyze → implement.

### Ví dụ 2 — Auto mode (không có review gate)

```
/speckit-flow --auto Typing indicator dùng kênh Centrifugo phụ
```

Chạy hết pipeline không dừng review.

### Ví dụ 3 — Đã có spec + plan, chỉ chạy tasks + implement

```
/speckit-flow --from=tasks
```

Dùng spec/plan có sẵn của feature đang active.

### Ví dụ 4 — Chỉ generate artifact, không implement

```
/speckit-flow --no-implement Group chat rooms với role admin/member
```

Dừng sau khi tasks.md được tạo (không chạy `/speckit-implement`).

## Ràng buộc & lưu ý

- **KHÔNG được gọi skill khác đang chạy**. Mỗi stage chỉ gọi đúng một skill.
- **KHÔNG được bỏ qua review gate** nếu user không đưa `--auto`.
- **Vietnamese-first**: Mô tả feature có thể là tiếng Việt; phần thông báo trạng thái pipeline nên trả lời bằng tiếng Việt.
- **Idempotent**: Nếu user chạy lại với cùng feature description, skill speckit-specify sẽ tự xử lý (cập nhật spec cũ hay tạo branch mới). Skill này không cần lo việc đó.
- **Lỗi giữa pipeline**: Nếu một skill báo lỗi, DỪNG ngay, in lỗi và stage hiện tại; không cố tiếp.
