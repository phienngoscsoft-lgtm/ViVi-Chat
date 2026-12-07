# Specification Quality Checklist: Typing Indicator (DM)

**Purpose**: Validate specification completeness and quality before proceeding to planning
**Created**: 2026-05-18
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

- Spec không cần `/speckit-clarify` — toàn bộ quyết định có default hợp lý (timeout 3s, debounce 2s, chỉ DM 1-1, không hiện ở conversations list trong MVP) và đã được tài liệu hoá trong Assumptions.
- Phạm vi MVP được khoanh rõ: DM 1-1, không bao gồm room/group, không bao gồm conversations list, không bao gồm push notification, không bao gồm cài đặt riêng tư.
- Sẵn sàng cho bước `/speckit-plan` để chốt kiến trúc (kênh Centrifugo riêng, namespace mới, REST endpoint phát tín hiệu, FE notifier).
- Items marked incomplete (nếu có) require spec updates before `/speckit-clarify` or `/speckit-plan`. Hiện tại: tất cả pass.

## Implementation status (sau `/speckit-implement`)

- **Backend**: 4 file mới trong `chat-backend/.../chat/typing/` (Dtos + RateLimiter + Service + Controller); cập nhật `AppProperties.Typing` + `application.yml` + `@EnableScheduling`; namespace `typing` thêm vào `centrifugo-config/config.json`.
- **Frontend**: 5 file mới (`typing_event.dart`, `typing_repository.dart`, `typing_indicator.dart`, `typing_notifier.dart`, 2 test); mở rộng `centrifugo_service.dart` (ChatTypingEvent + parse + `subscribeChannel` alias); mở rộng `MessageComposer` (`onTyping` prop); mở rộng `chat_screen.dart` (subscribe typing channel + debounce 2s + nhúng `TypingIndicator` + `onMessageReceived` + `ref.invalidate` khi đổi peer).
- **Tests**: BE 173/173 xanh (incl. 5 case `TypingControllerIT` + 7 case `TypingRateLimiterTest`). FE 78/78 xanh (incl. 11 case `TypingNotifier` cho US1/US2/US3 + 4 case `TypingIndicator` widget).
- **Docs**: `api.md`, `centrifugo-integration.md`, `roadmap.md` đã cập nhật; tick "Typing" trong Giai đoạn 4 và thêm backlog "Subscribe-token cho mọi kênh `chat:*` + `typing:*`" trong Giai đoạn 5.
- **Còn lại**: manual end-to-end testing trên 2 browser theo `quickstart.md` (cần Centrifugo + backend đang chạy — bước này dev thực hiện sau khi merge).
