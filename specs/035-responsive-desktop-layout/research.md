# Research — 035 Bố cục co giãn kiểu Zalo PC

Tài liệu ghi quyết định kỹ thuật, dựa trên đọc code hiện tại (`chat_frontend/lib`, 2026-09-15).

## Hiện trạng

- `core/layout/responsive.dart`: một hằng `Breakpoints.wide = 900` và `isWideLayout(context)`.
- 24 file dùng `isWideLayout`, ~40 chỗ. Chúng trộn hai loại quyết định:
  - **Bố cục**: `ChatShell` (số cột, nav rail), trang `/conversations` là `WelcomePane` hay `ConversationsScreen`.
  - **Tương tác / điều hướng kiểu điện thoại**: `go` vs `push`, `NoTransitionPage` vs `CupertinoPage`, hộp thoại vs màn toàn cửa sổ, header xanh mobile, bottom nav, `SelectionArea`, nút ❤️ nhanh, lệnh `/gif`, sidebar + mũi tên trình xem ảnh, tab Phím tắt trong Cài đặt.
- `ChatShell.infoPanelMinWidth = 1024`: `chat_header` dùng để chọn "bật panel trong shell" vs "push route `/chat/:id/info` toàn màn"; `ChatShell` dùng để quyết định panel có hiện không. Ở 900–1023px trên desktop: bấm nút thông tin → push route toàn màn (thoát khỏi bố cục desktop).
- Esc trong khung chat được `CallbackShortcuts` của `ChatScreen` bắt (đóng tìm kiếm, huỷ trả lời, thoát chọn nhiều) — sự kiện không nổi lên tới shell.

## R1. Nhận biết "máy tính" (trục tương tác)

- **Decision**: `defaultTargetPlatform ∈ {macOS, windows, linux}` → máy tính. Hàm `usesDesktopInteraction` không phụ thuộc `kIsWeb`.
- **Rationale**: Flutter web suy `defaultTargetPlatform` từ user agent, nên web trên máy tính ra macOS/windows/linux, web trên điện thoại ra android/iOS — đúng yêu cầu clarify (web điện thoại giữ UI mobile). Widget test lật được bằng `debugDefaultTargetPlatformOverride`; mặc định test là android nên toàn bộ widget test hiện có giữ nguyên hành vi (SC-002).
- **Alternatives**: `dart:io Platform` (không chạy web, không lật được trong test); dò chuột qua `MouseTracker.mouseIsConnected` (đổi giữa phiên, gây nháy UI, laptop cảm ứng khó đoán).
- **Rủi ro chấp nhận**: Safari trên iPad báo UA macOS → nhận là máy tính. iPad web ít dùng; hành vi thu được vẫn hợp lý (có chuột/bàn phím thường đi kèm).

## R2. Luật cho Android/iOS

- **Decision**: giữ đúng luật cũ — `width < 900` là UI mobile; panel thông tin nằm cạnh khi `width ≥ 1024`, dưới đó push route toàn màn.
- **Rationale**: FR-013, không đổi UI đang ổn trên điện thoại/tablet.

## R3. Ngưỡng bố cục trên máy tính

- **Decision**:
  - Một khung khi `width < 800` (nav 64 + danh sách 340 + khung chat tối thiểu ~396).
  - Panel nằm cạnh khi `width ≥ 1160` (64 + 340 + 330 + 2 đường kẻ → khung chat còn ~424px).
  - Giữa hai ngưỡng: danh sách + chat, panel là ngăn kéo.
  - Cửa sổ macOS/Windows/Linux tối thiểu 420×520 (`main.dart`, trước là 800×600 — chặn mất chế độ một khung). Sửa 2026-09-15 sau phản hồi người dùng.
- **Rationale**: ngưỡng 1024 cũ chỉ để khung chat ~288px khi mở panel — chật hơn cả cửa sổ hẹp. Giờ đã có ngăn kéo nên không cần ép panel nằm cạnh ở cửa sổ vừa.
- **Alternatives**: giữ 1024 (khung chat quá hẹp); ngưỡng động theo số px còn lại (khó test, khó giải thích).

## R4. Giữ trạng thái ChatScreen khi đổi chế độ

- **Decision**: trong `ChatShell` nhánh máy tính, mọi khung trong `Row` bọc `KeyedSubtree` với `ValueKey` cố định (`list`, `chat`, `side-panel`). Khung chat luôn nằm trong một `Stack` mà con đầu tiên là khung chat có key; scrim + ngăn kéo là con thêm vào phía sau.
- **Rationale**: `MultiChildRenderObjectElement.updateChildren` ghép theo `runtimeType + key`; khi danh sách bị bỏ khỏi `Row` (một khung) hay panel đổi từ `Row` sang `Stack`, khung chat vẫn được ghép đúng → `ChatScreen` không bị dispose → giữ nội dung đang soạn, vị trí cuộn, kết nối realtime (FR-006, SC-003).
- **Alternatives**: `GlobalKey` cho ChatScreen (được nhưng dễ vỡ khi route đổi page key, và cảnh báo trùng key khi hai route cùng dựng); `Offstage` danh sách (giữ state danh sách nhưng vẫn dựng/lắng nghe realtime ngầm, không cần).
- **Chú ý**: nhánh mobile (Android/iOS) có cấu trúc cây khác hẳn — chỉ đổi khi tablet xoay qua ngưỡng 900, hành vi cũ, không đụng.

## R5. Một khung trên máy tính: điều hướng

- **Decision**: dùng lại route sẵn có trong `ShellRoute`. Ở một khung: hiện danh sách khi `atConversationsRoot` hoặc chưa có `activePeer`, ngược lại hiện khung chat. Mở hội thoại luôn `context.go('/chat/:id')` trên máy tính (như wide hiện nay); nút quay lại trong header gọi `context.go('/conversations')` (đã có).
- **Rationale**: không tạo route mới; `go` giữ lịch sử phẳng nên kéo rộng ra không có trang thừa trong stack. Hội thoại X vẫn là route hiện tại khi đổi chế độ nên tự "giữ" (US2-3, US2-4).
- **Alternatives**: `push` như mobile (để lại trang chồng, kéo rộng ra phải xử lý pop).

## R6. Ngăn kéo panel

- **Decision**: widget mới `SidePanelDrawer` trong `features/chat/widgets/` — `Stack` phủ khung chat: scrim `Colors.black` alpha ~0.3 bắt tap → đóng; panel neo phải, rộng `min(330, 90% khung chat)`, trượt vào bằng `AnimatedSlide` ~200ms. Nội dung chính là `_InfoPaneContent` / `_SearchPaneHost` hiện có (FR-011).
- **Esc**: thêm vào binding Esc sẵn có của `ChatScreen` (khi focus trong khung chat) và một `CallbackShortcuts` ở shell bao ngăn kéo (khi focus trong ngăn kéo). Hai chỗ gọi chung `closeSidePanels(ref)` đặt cạnh các provider trong `info/conversation_info_state.dart`.
- **Rationale**: đúng Zalo (phủ, không đẩy); không cần route mới; loại trừ info/search giữ nguyên nhờ dùng chung provider.
- **Alternatives**: `Scaffold.endDrawer` (phủ cả nav rail và danh sách, trái FR-008); `showGeneralDialog` (tạo route, phá luồng provider đang lái panel).

## R7. Phân loại lại các chỗ dùng `isWideLayout`

- **Decision**: xoá `isWideLayout`, thay bằng 3 hàm có tên nói lên ý đồ (xem data-model.md):
  - `usesMobileUi(context)` — mọi quyết định tương tác/điều hướng/kiểu hộp thoại.
  - `paneLayoutOf(context)` — chỉ `ChatShell` và trang `/conversations`.
  - `sidePanelPresentationOf(context)` — `ChatShell`, `ChatHeader`, `ConversationInfoPanel` (mở kho lưu trữ), binding Esc.
- **Rationale**: FR-014; xoá tên cũ để compiler bắt hết chỗ còn sót.
- Bảng phân loại chi tiết: [contracts/layout-contract.md](contracts/layout-contract.md).

## R8. Hộp thoại ở cửa sổ máy tính rất hẹp

- **Decision**: giữ hộp thoại. Các hộp thoại hiện dùng `BoxConstraints(maxWidth: …)` trong `Dialog` nên tự co. Riêng `SettingsDialog` bố cục 2 cột (sidebar + nội dung) là quyết định bố cục: 2 cột khi độ rộng cửa sổ ≥ 900, tab Phím tắt hiện khi `!usesMobileUi`.
- **Rationale**: FR-012 + FR-016.

## R9. Test

- **Decision**:
  - `test/core/layout/responsive_test.dart`: bảng hành vi 3 hàm theo nền tảng × độ rộng (dùng `debugDefaultTargetPlatformOverride`).
  - `test/features/chat/widgets/side_panel_drawer_test.dart`: tap scrim đóng, không phủ ngoài vùng của nó.
  - `test/features/chat/widgets/chat_panes_layout_test.dart`: dựng `ChatShell` trên macOS ở 600/900/1300px với override provider tối thiểu — kiểm nav rail luôn có, số khung, ngăn kéo vs cột; kéo đổi kích thước giữ nguyên `State` của khung chat.
  - Sửa `router_test`, `conversation_info_panel_reminder_test` theo tên hàm mới.
- Baseline FE đang đỏ sẵn 77 test (memory) — so trước/sau, không tăng.
