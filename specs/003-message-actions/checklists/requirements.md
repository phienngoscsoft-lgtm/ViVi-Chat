# Specification Quality Checklist: Message Actions on DM

**Purpose**: Validate specification completeness and quality before proceeding to planning
**Created**: 2026-05-17
**Feature**: [spec.md](../spec.md)

## Content Quality

- [x] No implementation details (languages, frameworks, APIs)
- [x] Focused on user value and business needs
- [x] Written for non-technical stakeholders
- [x] All mandatory sections completed

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain
- [x] Requirements are testable and unambiguous
- [x] Success criteria are measurable
- [x] Success criteria are technology-agnostic (no implementation details)
- [x] All acceptance scenarios are defined
- [x] Edge cases are identified
- [x] Scope is clearly bounded
- [x] Dependencies and assumptions identified

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [x] Feature meets measurable outcomes defined in Success Criteria
- [x] No implementation details leak into specification

## Notes

- Spec đã hấp thụ informed defaults trong section "Clarifications" thay vì để [NEEDS CLARIFICATION] markers — phù hợp với chỉ thị "không stop for clarifying questions".
- **Round 2 (2026-05-17 Zalo-aligned)**: 5 quyết định khoá theo behavior thực tế của Zalo:
  1. Recall **không giới hạn thời gian** (override 24h ban đầu).
  2. Recall **cascade xoá reactions + auto-unpin**; giữ bookmark với placeholder.
  3. Forward UI **hiển thị nhãn "Đã chuyển tiếp"** (override "không hiển thị").
  4. Forward **multi-recipient** (≤ 20 tin × ≤ 10 người).
  5. **Cấm Reply tin đã recall** + đổi 2 stub "Tuỳ chọn khác" theo Zalo ("Lưu cloud của tôi", "Đọc thành tiếng").
- 7 user stories (US1 P1 — Reply có ngữ cảnh; US2 P1 — Recall; US3 P1 — Delete-for-me persist; US4 P2 — Forward multi-recipient; US5 P2 — Bookmark; US6 P2 — Multi-select batch; US7 P3 — Submenu) — mỗi story có Independent Test riêng để delivery incremental.
- **47 FR và 10 SC** (sau Round 2: thêm FR-013a, FR-013b, FR-027a; removed FR-014 thay bằng FR-013); cross-cutting (FR-040 → FR-045) đảm bảo backbone test/docs/realtime/error envelope đồng nhất với 001 + 002.
- Edge cases bao phủ các nhánh thực tế đáng lo: reply tới tin đã recall (cấm), recall tin có reactions/pin (cascade), recall tin đã forward (chỉ ảnh hưởng gốc), delete-for-me tin đang được reply, race 2 user cùng recall, batch atomic, self-forward.
- Items marked incomplete require spec updates before `/speckit-plan`.
