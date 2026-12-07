# Data model — 035 Bố cục co giãn

Không có dữ liệu lưu trữ hay API. "Mô hình" ở đây là các giá trị suy ra từ nền tảng + độ rộng cửa sổ, sống trong `core/layout/responsive.dart`.

## Hằng số `Breakpoints`

| Tên | Giá trị | Áp dụng | Ý nghĩa |
|---|---|---|---|
| `touchWide` | 900 | Android/iOS | Dưới ngưỡng: UI mobile một khung (luật cũ, đổi tên từ `wide`) |
| `touchSidePanel` | 1024 | Android/iOS | Từ ngưỡng: panel nằm cạnh; dưới: route toàn màn (luật cũ) |
| `desktopSinglePaneBelow` | 800 | Máy tính | Dưới ngưỡng: nav rail + một khung |
| `desktopSidePanelFrom` | 1160 | Máy tính | Từ ngưỡng: panel nằm cạnh; dưới: ngăn kéo |
| `dialogTwoColumnFrom` | 900 | Mọi nền tảng | Hộp thoại nhiều cột (Cài đặt) đủ chỗ cho 2 cột |

## `usesDesktopInteraction` (getter, không cần context)

`defaultTargetPlatform ∈ {macOS, windows, linux}`.

## `usesMobileUi(BuildContext)` → `bool`

`!usesDesktopInteraction && width < touchWide`.

Trên máy tính luôn `false`. Trên Android/iOS trùng khít `!isWideLayout` cũ.

## `enum PaneLayout`

| Giá trị | Máy tính | Android/iOS |
|---|---|---|
| `mobile` | — (không bao giờ) | `width < 900` |
| `singlePane` | `width < 800` | — |
| `listAndChat` | `800 ≤ width < 1160` | `900 ≤ width < 1024` |
| `listChatAndSidePanel` | `width ≥ 1160` | `width ≥ 1024` |

`mobile` tách khỏi `singlePane` vì mobile không có nav rail và dùng route push; `singlePane` desktop có nav rail và dùng `go`.

## `enum SidePanelPresentation`

| Giá trị | Khi nào |
|---|---|
| `sideBySide` | `PaneLayout.listChatAndSidePanel` |
| `drawer` | Máy tính, `PaneLayout` là `singlePane` hoặc `listAndChat` |
| `fullscreenRoute` | Android/iOS, `PaneLayout` là `mobile` hoặc `listAndChat` |

Suy ra: `presentation != fullscreenRoute` ⇔ panel do provider lái trong shell (thay cho `canSideBySide` cũ trong `ChatHeader`).

## State dùng lại (không thêm)

- `infoPanelOpenProvider`, `chatSearchOpenProvider` — mở/đóng, loại trừ nhau. Giữ nguyên qua đổi chế độ (FR-006).
- `activePeerStateProvider` — hội thoại đang mở; khung một khung dựa vào đây + `atConversationsRoot`.
- `infoPanelViewProvider` — info / kho lưu trữ trong panel.

## Hàm mới

- `closeSidePanels(WidgetRef ref)` (trong `info/conversation_info_state.dart`): đặt `infoPanelOpenProvider` và `chatSearchOpenProvider` về `false`; trả `true` nếu có panel vừa đóng (để Esc biết đã xử lý).
