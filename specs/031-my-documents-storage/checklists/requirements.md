# Specification Quality Checklist: My Documents đợt 2 — dung lượng, lưu tạm và dọn dẹp

**Purpose**: Validate specification completeness and quality before proceeding to planning
**Created**: 2026-08-02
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

Ba quyết định sản phẩm được chốt trực tiếp với người dùng trước khi viết spec, nên không còn
[NEEDS CLARIFICATION] nào:

1. Hạn mức mỗi người, đặt qua biến môi trường (FR-008) — mặc định **100MB** lúc chốt spec, nâng lên **5GB** ngày 2026-08-10.
2. Vượt trần → nội dung mới thành **lưu tạm**, không chặn thao tác (FR-009, FR-010).
3. Thời hạn lưu tạm **30 ngày** (FR-011).

Các quyết định còn lại được chọn theo mặc định hợp lý và ghi ở mục Assumptions — đáng chú ý nhất:

- Không tự thăng cấp lưu tạm → dài hạn; người dùng chủ động chọn giữ lại (FR-013).
- Hạn mức xét theo trạng thái *trước* lượt lưu, chấp nhận vượt trần trong một lượt.
- Xoá trong kho là **xoá thật**, khác thao tác ẩn tin của hội thoại thường (FR-023) — đây là điểm
  khác biệt cần nhấn khi review, vì đợt 1 dùng cơ chế ẩn tin làm cách xoá mục khỏi kho.

Ràng buộc rủi ro cao nhất, đã ghi thành yêu cầu tường minh: tệp trong kho dùng chung với tin gốc
ở hội thoại khác (030 FR-010), nên mọi đường xoá phải kiểm tham chiếu còn lại trước khi xoá tệp
vật lý (FR-015, FR-024).
