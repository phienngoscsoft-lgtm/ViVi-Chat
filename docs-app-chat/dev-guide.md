# Dev guide — Quy ước phát triển

## Quy ước nhánh & commit

- `main`: ổn định, deploy được.
- Nhánh tính năng: `feat/<scope>-<short>`, vd `feat/auth-login`.
- Nhánh sửa lỗi: `fix/<scope>-<short>`.
- Commit theo [Conventional Commits](https://www.conventionalcommits.org/):
  - `feat(auth): add login endpoint`
  - `fix(centrifugo): correct channel naming for dm`
  - `chore: bump spring-boot to 3.3.5`
  - `docs(api): document /me endpoint`

## Backend (Spring Boot)

### Cấu trúc gói đề xuất

```
com.example.chat
├── ChatApplication.java
├── centrifugo/         # client + JWT cho Centrifugo
├── auth/               # đăng ký, đăng nhập, JWT app filter
├── user/               # entity, repository, service
├── chat/
│   ├── dm/             # direct message
│   └── room/           # nhóm chat (giai đoạn 3)
├── common/             # exception, response wrapper, util
└── config/             # CORS, Web, Security
```

### Quy ước code
- Dùng `record` cho DTO bất biến.
- Dùng `@RestController`, không trả `ResponseEntity` trừ khi cần custom status/header.
- Validation bằng `@Valid` + Jakarta validation (`@NotBlank`, `@Size`, ...).
- Exception → `@RestControllerAdvice` map về `ApiError`.
- Logger: `org.slf4j.Logger`, KHÔNG dùng `System.out`.
- Lombok: `@Slf4j`, `@RequiredArgsConstructor`. Không lạm dụng `@Data` cho entity.

### Test
- Unit test với JUnit 5 + Mockito.
- Integration test: `@SpringBootTest` + Testcontainers (Postgres, Centrifugo container) khi cần.

## Frontend (Flutter)

### Cấu trúc thư mục đề xuất

```
lib/
├── main.dart
├── app.dart                  # MaterialApp + router
├── core/
│   ├── env.dart              # base URL, ws URL
│   ├── theme.dart
│   ├── router.dart
│   └── result.dart           # sealed class Result<T>
├── data/
│   ├── api_client.dart       # http client + auth interceptor
│   ├── auth_repository.dart
│   ├── chat_repository.dart
│   └── models/
│       ├── user.dart
│       └── message.dart
├── services/
│   ├── auth_storage.dart     # secure storage cho JWT app
│   └── centrifugo_service.dart
└── features/
    ├── auth/
    │   ├── login_screen.dart
    │   └── register_screen.dart
    └── chat/
        ├── conversations_screen.dart
        └── chat_screen.dart
```

### Quy ước
- State management: **Riverpod** (`flutter_riverpod`) + `freezed` cho state class.
- Routing: `go_router`.
- HTTP: bắt đầu bằng `package:http`, chuyển sang `dio` khi cần interceptor phức tạp.
- Realtime: package `centrifuge` (chính chủ Centrifugal).
- Format: `dart format .`, lint theo `flutter_lints`.
- Test: `flutter test`, mock bằng `mocktail`.
- **Thông báo (Toast/Notification)**: Sử dụng lớp phủ Toast tùy chỉnh ở giữa màn hình bằng `AppToast.show(context, message)` thay vì dùng `SnackBar` trượt lên từ dưới đáy màn hình.
- **Báo lỗi cho người dùng**: KHÔNG nội suy thẳng ngoại lệ (`'... thất bại: $e'`).
  Dùng `showErrorToast(context, e, action: 'Thêm thành viên thất bại')` hoặc
  `friendlyErrorMessage(e)` trong `core/errors/user_facing_error.dart` — hàm này
  đổi ngoại lệ thành câu tiếng Việt bình thường (lỗi mạng, hết giờ chờ, máy chủ
  bận, hết phiên…) và ghi nguyên văn ngoại lệ vào `sync_diag.log` để hỗ trợ kỹ
  thuật vẫn tra được. Log nội bộ (`debugPrint`, `DiagLog`, `_trace*`) thì giữ
  nguyên `$e` — đó là nơi chi tiết kỹ thuật cần có.
- **Ô soạn tin (`MessageComposer`)**: phím Enter chia theo kiểu bàn phím, giống Zalo — bàn phím mềm (Android/iOS, kể cả bản web mở trên điện thoại) thì Enter **xuống dòng**, gửi bằng nút gửi; bàn phím vật lý (desktop/web) thì Enter **gửi**, Shift+Enter xuống dòng. Phân nhánh qua `defaultTargetPlatform` (không dùng `io.Platform`, để widget test lật được bằng `TargetPlatformVariant`). Shift+Enter phải tự chèn `\n`: ô soạn đặt `textInputAction: send` nên engine nuốt Enter thành hành động gửi.
- **Emoticon → emoji trong ô soạn** (`features/chat/text/emoticon_replacer.dart`): gõ `:D`, `<3`, `:((`… thành emoji ngay khi soạn, giống Zalo/Viber. Ba luật cần giữ khi sửa bảng `emoticonEmojis`:
  - Emoticon phải đứng **sau khoảng trắng hoặc đầu chuỗi**, nếu không `http://` sẽ thành `http😕`.
  - Emoticon là **tiền tố của emoticon khác** (`:)` với `:))`): vẫn đổi ngay, nhưng khi ký tự gõ tiếp có thể kéo dài nó thì `EmoticonInputFormatter` **hoàn nguyên** emoji về text gốc rồi chạy lại luật (🙂 nhảy sang 😆). Vì vậy formatter **có trạng thái** — phải giữ một instance ở field của `State`, dựng `const` mới mỗi lần build là mất tính năng này.
  - Mỗi khoá thêm vào là một chuỗi **mất khả năng gõ như văn bản thường**; vì vậy bảng không có `8)` (đụng cách đánh số danh sách).
  Formatter bỏ qua khi bàn phím đang có vùng composing (không phá IME tiếng Việt) — ca đó rơi vào nhánh "con trỏ vừa qua dấu cách"; lúc gửi `_submit` gọi `replaceStandaloneEmoticons` để chốt nốt phần chưa đổi.
- **Giới hạn text tin nhắn**: 4000 ký tự, hằng `kMessageTextMaxLength` trong `core/chat/message_limits.dart`, phải khớp `@Size` của `DmDtos.SendMessageRequest` phía backend.
- **Gửi tệp từ hệ điều hành vào app**: hai lối vào, đừng nhầm chỗ sửa.
  - *Kéo–thả* — `DropTarget` (`desktop_drop`) bọc màn chat, gửi **ngay** từng tệp thả vào (`chat_screen._sendDroppedFile`).
  - *Ctrl/Cmd+V* — đưa tệp vào **dải đính kèm chờ gửi** của composer. Web bắt sự kiện `paste` của trình duyệt; desktop native (Windows/macOS/Linux) đọc clipboard qua `pasteboard` trong `services/clipboard_service_io.dart` và được composer gọi bằng cách override `PasteTextIntent` (`EditableText` khai báo intent này dạng overridable). Vì đọc clipboard là bất đồng bộ, nhánh "clipboard chỉ có text" **tự chèn text** vào ô soạn thay cho hành vi dán mặc định — đổi logic chèn phải giữ việc cắt theo `kMessageTextMaxLength`.
  - **Tệp dán phải tới đúng khung soạn đang hiển thị.** Có thể có hai khung soạn cùng sống: bấm thông báo mở hội thoại B bằng `push` chồng lên A. Desktop native: khung soạn nhận phím dán tự gọi `ClipboardService.readClipboardFiles()` rồi tự nhận kết quả — không có nơi đăng ký dùng chung. Web: `clipboard_service_web.dart` giữ **ngăn xếp** các khung soạn đang sống, khung dựng sau cùng nhận. Đừng quay về "một ô handler static": khung soạn bên dưới không bao giờ đăng ký lại (nó chưa hề bị huỷ), nên ảnh dán bị nuốt im lặng tới khi tắt app.
  - Ảnh clipboard trên Windows là BMP (CF_DIB) nên phải mã hoá lại PNG trước khi upload; macOS/Linux đã trả PNG sẵn.
  - Mọi trục trặc đọc clipboard ghi vào `sync_diag.log` với tiền tố `[PASTE]` (bản release không có console); không ghi đường dẫn tệp.
  - Widget test chạm nhánh đọc tệp phải bọc `tester.runAsync` — Future IO thật không hoàn tất trong đồng hồ giả của `testWidgets`.
- **Mỗi hội thoại một khung soạn**: ở bố cục rộng, đổi hội thoại không dựng lại `ChatScreen` (go_router đặt `pageKey` theo mẫu `/chat/:peerId` nên chỉ `didUpdateWidget`). `ChatScreen` vì vậy thay `_composerKey` mỗi lần đổi `peerId`; khung soạn cũ tự cất chữ + tệp đang soạn vào `ComposerDraftStore` (`widgets/composer_draft.dart`, chỉ trong bộ nhớ, sống cùng màn chat) và khung soạn của hội thoại đó lấy lại khi người dùng quay về. Giữ nguyên một khung soạn cho mọi hội thoại là nháp soạn cho người này nằm sẵn trong ô của người khác.
- **Luồng gửi có bước chờ phải ghim hội thoại đích**: cũng vì `ChatScreen` được dùng lại, "hội thoại đang mở" lúc gửi có thể đã khác lúc người dùng thao tác. Luồng nào còn `await` trước khi gọi `_sendChatMessage` (nén ảnh, đọc tệp, tải tin thoại lên) lấy `final target = _outboxTarget;` ngay đầu hàm rồi truyền `target:` vào; tin thoại thì khung soạn nhận sẵn callback đã gắn hội thoại (`_voiceSenderTo`). Luồng gửi ngay sau một hộp thoại chặn (danh thiếp, vị trí) hoặc gửi tức thì (sticker, GIF) không cần.
- **Hover (desktop/web)**: vùng hover có side-effect (chèn/xoá overlay, đẩy route, đọc render object, `setState` kéo theo dựng lại cây) phải dùng `SafeHoverRegion` (`core/widgets/safe_hover_region.dart`), **không** gắn thẳng `MouseRegion.onEnter/onExit`. Xem mục dưới.

#### Vì sao không gắn thẳng `MouseRegion.onEnter/onExit`

Flutter gọi `onEnter`/`onExit` ngay bên trong `MouseTracker._deviceUpdatePhase`. Pha này bật một cờ debug trước khi gọi callback và chỉ tắt sau khi callback trả về, nên **một ngoại lệ lọt vào đó làm cờ dính vĩnh viễn**: từ đó `RendererBinding.dispatchEvent` ném ở `mouse_tracker.dart:199` *trước* khi phát sự kiện cho widget → mọi thao tác chuột (di, click, kéo) chết, app trông như đóng băng dù vẫn vẽ frame. Đổi cây widget ngay trong pha đó (chèn/xoá overlay, đẩy route) cũng có thể sinh device-update lồng nhau và cho ra cùng assertion.

Chỉ xảy ra ở bản debug (release strip assert), nhưng đủ để chặn hết việc kiểm thử tay.

Hai lớp phòng vệ:

1. `SafeHoverRegion` — callback hover chạy trong microtask (ngoài pha device-update) và ngoại lệ được bắt rồi báo qua `FlutterError` thay vì thoát ra.
2. `MouseTrackerWatchdog` (`core/diagnostics/mouse_tracker_watchdog.dart`, cài ở đầu `main()`, chỉ debug) — lo phần `SafeHoverRegion` không với tới:
   - Thay `MouseTracker` mặc định bằng bản **bọc `try/catch` quanh hit test**. Hit test cũng chạy trong pha device-update (`updateAllDevices()` mỗi post-frame), nên một `RenderBox` ném ở đó làm dính cờ dù mọi callback hover đều sạch.
   - Khi vẫn thấy assertion cờ dính: in **ngoại lệ ngay trước đó** (nghi phạm thật) rồi **dựng lại `MouseTracker`** — cờ dính chết theo instance cũ nên chuột sống lại tại chỗ, không cần hot restart. Dựng lại tối đa 5 lần; quá số đó nghĩa là ngoại lệ gốc lặp mỗi frame và phải sửa.

Trong loạt log, `mouse_tracker.dart:199` chỉ là hậu quả — nguyên nhân luôn là ngoại lệ đứng trước nó.

MouseRegion **chỉ đổi con trỏ** (`cursor:`, không callback) thì vô hại, giữ nguyên.

### State gắn theo tài khoản — bắt buộc neo vào `currentAccountIdProvider`

`ProviderScope` sống suốt vòng đời tiến trình, còn đăng xuất chỉ dọn secure
storage và cache đĩa. Vì vậy **mặc định của Riverpod là dữ liệu người dùng cũ
sống sót qua lần đăng nhập kế tiếp** — tên, avatar, danh sách hội thoại của tài
khoản A vẫn hiện sau khi B đăng nhập.

Quy tắc: mọi provider giữ dữ liệu thuộc về **một người dùng cụ thể** phải
`ref.watch(currentAccountIdProvider)` (khai báo ở `services/auth_storage.dart`).
Đổi id → Riverpod dựng lại provider; id không đổi (vd đổi mật khẩu cũng tick
`authNotifierProvider`) → không rebuild.

Áp dụng cho:

- Provider **không** `autoDispose` (`NotifierProvider`, `StateNotifierProvider`,
  `StateProvider`).
- Provider `autoDispose` nhưng có gọi `ref.keepAlive()` — `keepAlive` chặn
  autoDispose, **không** chặn rebuild khi dependency đổi, nên hai thứ kết hợp
  được với nhau.

Hai điểm dễ sót:

1. **Đường ghi cache trễ** (debounce, `onDispose`, callback của future đã bay)
   không còn `Ref` để tra provider. Chụp id chủ sở hữu lúc `build()` rồi so với
   `AuthStorage.currentUserId` (getter đồng bộ) ngay trước khi ghi — nếu khác
   thì bỏ qua, nếu không dữ liệu chủ cũ sẽ đáp xuống cache của chủ mới.
2. **Khoá `SharedPreferences`** phải mang id người dùng. Dùng
   `AccountScopedPrefs.resolveKey` (`services/account_scoped_prefs.dart`) — nó
   gắn id vào khoá và di trú một lần từ khoá dùng chung của bản cũ, để bản cập
   nhật không thổi bay dữ liệu của chính người đang dùng máy.

Test kèm theo: `test/features/chat/state/account_switch_state_reset_test.dart`
(phải dùng **một** `ProviderContainer` và đổi id giữa chừng — dựng container mới
cho mỗi tài khoản sẽ xanh kể cả khi lỗi vẫn còn) và
`test/services/account_scoped_prefs_test.dart`.

### Responsive — tách "bố cục" khỏi "kiểu tương tác"

Nguồn: `lib/core/layout/responsive.dart` (feature 035). **Không** dùng độ rộng màn hình trực tiếp để quyết định UI kiểu điện thoại.

| Câu hỏi | Hàm | Luật |
|---|---|---|
| Hover, bôi đen chữ, hộp thoại hay bottom sheet, `go` hay `push`, header xanh mobile? | `usesMobileUi(context)` | Máy tính (macOS/Windows/Linux, kể cả web trên các hệ đó) luôn `false`; Android/iOS: `width < 900` |
| Khu chat có mấy cột? | `paneLayoutOf(context)` | Máy tính: `< 800` một khung (vẫn có nav rail), `< 1160` danh sách + chat, còn lại 4 cột. Android/iOS: luật cũ 900/1024 |
| Panel thông tin/tìm kiếm hiện thế nào? | `sidePanelPresentationOf` / `sidePanelLivesInShell` | Cạnh khung chat / ngăn kéo phủ (máy tính) / route toàn màn (Android/iOS hẹp) |

- Khung trong `ChatPanesLayout` mang key cố định để kéo cửa sổ qua ngưỡng không dựng lại `ChatScreen`. Thêm khung mới phải giữ bất biến này (có test ở `chat_panes_layout_test.dart`).
- Widget test mặc định là android → hành vi cũ. Test hành vi máy tính dùng `variant: TargetPlatformVariant.only(TargetPlatform.macOS)`.

### Cửa sổ xem ảnh riêng trên desktop (feature 038)

Desktop mở ảnh/video trong **một** cửa sổ hệ điều hành riêng (`desktop_multi_window`). Web và mobile vẫn dùng lớp phủ. Chi tiết nằm trong [specs/038-media-viewer-window/](../specs/038-media-viewer-window/).

- **Lối mở duy nhất**: `openMediaViewer(context, MediaViewerOpenRequest(...))` trong `features/chat/media_window/media_viewer_launcher.dart`. Không gọi thẳng `MediaViewer.openGallery` từ màn hình. Nếu không mở được cửa sổ riêng, hàm tự rơi về lớp phủ.
- **Cửa sổ ảnh là khung nhìn mỏng**: không token, không API, không Riverpod của app. Mọi hành động đi qua IPC về `MediaViewerWindowHost` ở cửa sổ chính và chạy bằng đúng `InAppMediaViewerActions` mà lớp phủ dùng. Hành động mới của trình xem thì thêm vào `MediaViewerActions` rồi cài ở cả hai bản (in-app, remote).
- **Đừng bao giờ gọi `windowManager.destroy()` trong engine phụ**. Trên Windows lệnh này là `PostQuitMessage`, trên macOS là `NSApp.terminate`, tức là thoát cả app. Muốn đóng thì tắt `setPreventClose` rồi gọi `close()`.
- **Plugin của engine phụ đăng ký chọn lọc** trong runner (`windows/runner/flutter_window.cpp`, `macos/Runner/MainFlutterWindow.swift`, `linux/runner/my_application.cc`). Plugin mới mà cửa sổ ảnh cần dùng thì phải thêm vào hàm `…MediaViewerWindowPlugins` ở cả 3 runner. Không đăng ký plugin thông báo, khay hay WebRTC cho engine phụ. Sửa runner xong phải build lại hoàn toàn, hot restart không đủ.
- Engine phụ dùng cache ảnh riêng (`mediaViewerWindowCache`), không chạm `DefaultCacheManager` của cửa sổ chính.

### Số tin chưa đọc trên icon app (badge)

Một nguồn duy nhất: `appIconBadgeSyncProvider` (`features/chat/state/app_icon_badge_sync.dart`) lấy `totalUnreadCountProvider` rồi gọi `NotificationService.updateAppBadge`. Widget gốc chỉ `watch` provider này, không tự đặt số.

- **Không đặt số trong `build()`**. Khi cửa sổ desktop bị ẩn / thu nhỏ / che kín (và khi tab web chạy nền), Flutter ngừng vẽ frame: widget không build lại, Riverpod cũng không tính lại provider dẫn xuất. Provider trên vì vậy nghe thẳng `conversationsProvider` + `conversationUiProvider` và đọc tổng trong một microtask. Có test ở `app_icon_badge_sync_test.dart` (ca "cửa sổ đang ẩn"). Đã đo trên máy thật: cửa sổ macOS thu nhỏ / ẩn, tab web ở nền và app iOS ở nền đều ngừng build lại, còn số trên Dock / tiêu đề tab / icon vẫn chạy theo.
- **Chưa biết thì không đụng**: danh sách hội thoại chưa nạp xong, hoặc còn đang đọc phiên lúc khởi động → giữ nguyên số hệ điều hành đang hiện. Đặt 0 lúc đó sẽ xoá số đúng mà push vừa đặt khi app còn tắt.
- **Ai đặt số, theo nền tảng**:

  | Nền tảng | App đang mở | App ở nền / đã tắt |
  |---|---|---|
  | iOS | plugin `app_icon_badge` (`UNUserNotificationCenter.setBadgeCount`) | hệ điều hành tự áp `aps.badge` của push |
  | Android | số gắn trên thông báo đang nằm trên khay; thêm plugin `app_icon_badge` cho launcher nhận số trực tiếp (Samsung…) | isolate nền của FCM gắn `data.conversationUnread` vào thông báo, và đọc `data.badge` rồi gọi cùng plugin (`push_notification_manager.dart`) |
  | macOS | `windowManager.setBadgeLabel` (dock) + tiêu đề cửa sổ | như lúc mở — desktop không có push nền, app vẫn giữ kết nối realtime |
  | Windows | overlay icon taskbar do runner vẽ + tiêu đề cửa sổ | như trên |
  | Web | tiêu đề tab | như trên |

- **macOS: bấm X phải là ẩn, không phải thoát.** `onWindowClose` (`app.dart`) gọi `windowManager.hide()`, nhưng AppKit coi việc ẩn cửa sổ cuối cùng là "đã đóng cửa sổ cuối": nếu `applicationShouldTerminateAfterLastWindowClosed` ở `macos/Runner/AppDelegate.swift` trả `true` (mặc định của template Flutter) thì app thoát hẳn, mất cả thông báo lẫn số trên Dock. Vì vậy hàm đó trả `false`, và `applicationShouldHandleReopen` hiện lại cửa sổ khi người dùng bấm icon trên Dock (AppKit không tự hiện cửa sổ đã bị ẩn). Thoát thật đi qua Cmd+Q hoặc mục "Thoát" ở khay.
- **Windows: số nằm trên nút taskbar, nên chỉ thấy khi cửa sổ còn nút đó** (đang mở hoặc thu nhỏ). Bấm X ẩn cửa sổ xuống khay thì nút taskbar biến mất, không còn chỗ hiện số; runner giữ số lại và vẽ lại khi nút được tạo lại (message `TaskbarButtonCreated` ở `flutter_window.cpp`). Icon ở khay hiện chưa mang số.

- **`packages/app_icon_badge` là plugin cục bộ**, không phải `MethodChannel` khai trong `MainActivity`: isolate nền của FCM chỉ thấy plugin đăng ký qua `GeneratedPluginRegistrant`. Sửa phần native xong phải build lại hoàn toàn.
- **Android không có API badge chung**, và phần lớn launcher tự suy chấm / số từ thông báo đang nằm trên khay chứ không cho app đặt thẳng. Vì vậy trên Android có hai cơ chế chạy song song:
  - **Số gắn trên từng thông báo** (`Notification.number`) — cơ chế chính, áp cho Oppo, Xiaomi, Samsung ở chế độ số, Pixel (chấm). Launcher cộng `number` của các thông báo trên khay (đo trên Oppo CPH2363: một thông báo `number=5` → icon hiện 5, thêm một thông báo `number=3` → 8, gỡ cả hai → hết số). App vẽ mỗi hội thoại một thông báo, nên thông báo tin nhắn phải mang số chưa đọc của hội thoại đó, không thì 5 tin trong một hội thoại chỉ tính là 1. Hai đường vẽ đều gắn: isolate nền lấy `data.conversationUnread` của push (`notificationNumberFromPushData`), isolate chính lấy số trong app (`showLocalNotification(unreadCount:)`).
  - **Broadcast `BADGE_COUNT_UPDATE`** (plugin `app_icon_badge`) cho launcher nhận số trực tiếp: Samsung, LG, Sony…
- **Giới hạn của cơ chế theo thông báo, không vượt được**: vuốt bỏ thông báo là mất số; tin đến lúc app đang mở không sinh thông báo; kiểu huy hiệu là lựa chọn của người dùng trong phần cài đặt thông báo của máy — trên Oppo CPH2363 (ColorOS 14) mục "Huy hiệu" của từng app có hai lựa chọn "Số" / "Không hiển thị", và app vừa cài đang ở **"Không hiển thị"**: phải đổi sang "Số" thì icon mới có số, app không tự đổi được; Pixel chỉ có chấm; launcher POCO (HyperOS) được báo là bỏ qua `number` và chỉ đếm số thông báo.
- **Đừng thêm lại lời gọi provider `content://com.android.badge/badge` của ColorOS.** Đã đo trên Oppo CPH2363 (ColorOS 14): `setAppBadgeCount` chỉ được nhận từ gói nằm trong danh sách của Oppo (hệ thống cấp qua `com.oplus.notification_center/supportNumberBadge`; Facebook, WhatsApp… có sẵn), gói khác bị bỏ qua lặng lẽ, lời gọi không ném lỗi. Muốn vào danh sách phải đăng ký với Oppo.
- **Luật đếm phải khớp máy chủ**: tổng trong app bỏ hội thoại đang tắt thông báo, nên `unreadBadgeCountsFor` ở backend (hai số đính vào push) cũng bỏ. Đổi luật ở một phía thì đổi cả phía kia, nếu không số trên icon nhảy qua lại giữa hai giá trị.

### Đa ngôn ngữ (Tiếng Việt / English)

Mọi chuỗi người dùng nhìn thấy nằm trong `lib/l10n/app_vi.arb` (tệp mẫu) và `lib/l10n/app_en.arb`. **Không** viết cứng chuỗi tiếng Việt trong code. Thêm chuỗi thì thêm vào **cả hai** tệp, rồi chạy `flutter gen-l10n`.

- **Widget**: `AppLocalizations.of(context)!.tenKhoa`.
- **Code không có `BuildContext`** (model dựng chuỗi xem trước, service thông báo, handler push chạy nền, getter của enum): `currentL10n().tenKhoa` trong `core/l10n/current_l10n.dart`. Màn Cài đặt đặt ngôn ngữ vào đó. Isolate nền của FCM tự đọc lại bằng `loadCurrentLanguageFromPrefs()`, còn engine phụ của cửa sổ ảnh thì nhận ngôn ngữ qua tham số lúc mở.
- **Không** giữ nhãn trong `const` (`static const label = '...'`, tham số enum, giá trị mặc định của tham số). Dùng getter hoặc tham số `String?` rồi lấy bản dịch khi dựng.
- Chuỗi có biến thì dùng placeholder (`"{count} thành viên"`), **không** nối chuỗi. Thứ tự từ trong tiếng Anh khác tiếng Việt.
- **Cố ý không dịch**: tên ngôn ngữ trong bộ chọn ("Tiếng Việt", "English"), "My Documents", log và thông điệp của exception nội bộ.
- **Chưa dịch được ở frontend**: tin hệ thống trong nhóm ("A đã thêm B…") và nội dung push do backend dựng sẵn bằng tiếng Việt.
- **Widget test** phải có `localizationsDelegates: AppLocalizations.localizationsDelegates`, `supportedLocales: AppLocalizations.supportedLocales` và `locale: const Locale('vi')` trong `MaterialApp`. Thiếu các dòng này thì `AppLocalizations.of(context)!` sẽ ném lỗi null.

## Quy ước biến môi trường

| Var | Mô tả | Mặc định dev |
|-----|-------|---------------|
| `CENTRIFUGO_API_URL` | URL HTTP API Centrifugo | `http://localhost:8000` |
| `CENTRIFUGO_API_KEY` | Key gọi `/api/publish` | xem `.env.example` |
| `CENTRIFUGO_HMAC_SECRET` | Secret ký JWT kết nối | xem `.env.example` |
| `CENTRIFUGO_TOKEN_TTL_MINUTES` | Hạn token kết nối + token kênh Centrifugo (phút). Ngắn để người bị đá / bị thu hồi phiên mất quyền nghe kênh nhanh (SEC-10) | 15 |
| `APP_JWT_SECRET` | Secret JWT app (giai đoạn 1) | random 32 bytes |
| `APP_JWT_TTL_MINUTES` | TTL JWT app | 60 |
| `APP_JWT_MAX_DEVICES` | Số thiết bị đăng nhập cùng lúc mỗi tài khoản; máy thứ N+1 đẩy máy đăng nhập sớm nhất ra ngay (xem api.md "Giới hạn số thiết bị") | 5 |
| `APP_ACCOUNT_STATUS_CACHE_TTL_SECONDS` | Độ trễ tối đa để instance khác biết tài khoản vừa bị khoá / phiên vừa bị đá | 30 |
| `DATABASE_URL` | Postgres (giai đoạn 2) | `jdbc:postgresql://localhost:5432/chat` |
| `KLIPY_API_KEY` | Key kho GIF ([partner.klipy.com](https://partner.klipy.com)); trống → tắt tab GIF | trống |
| `KLIPY_LOCALE` | Ngôn ngữ nội dung GIF | `vi_VN` |
| `KLIPY_CONTENT_FILTER` | Mức lọc nội dung GIF | `medium` |
| `KLIPY_MAX_SEND_BYTES` | Trần dung lượng bản GIF tải về để gửi | 5 MB |
| `APP_PRESENCE_SCAN_INTERVAL_MS` | Chu kỳ quét Centrifugo xem ai đang mở ứng dụng | 20000 |
| `APP_PRESENCE_ONLINE_WINDOW_SECONDS` | Khoảng ân hạn còn coi là "Đang hoạt động" | 60 |
| `APP_PRESENCE_RETENTION_DAYS` | Giữ mốc truy cập bao lâu trước khi dọn khỏi bộ nhớ | 30 |
| `APP_PRESENCE_MAX_BATCH_SIZE` | Trần số userId mỗi lần hỏi `/api/presence` | 200 |
| `APP_PRESENCE_PEER_CACHE_TTL_SECONDS` | Hạn nhớ tạm tập người có quan hệ hội thoại | 60 |

> **Bất biến của nhóm `APP_PRESENCE_*`**: `ONLINE_WINDOW_SECONDS × 1000 ≥ 2 × SCAN_INTERVAL_MS`.
> Sai ràng buộc này thì một lượt quét bị trượt là đủ đẩy người đang online sang "đã rời đi" —
> đúng kiểu nhấp nháy mà feature 036 sinh ra để chữa. Ứng dụng **từ chối khởi động** nếu vi phạm.

## Definition of Done (DoD)

- [ ] Có test (unit + integration nếu chạm boundary).
- [ ] `mvn verify` xanh.
- [ ] `flutter test` xanh.
- [ ] Cập nhật tài liệu liên quan (api.md, roadmap.md...).
- [ ] Đã kiểm tra thủ công luồng end-to-end (gửi/nhận tin nhắn).
- [ ] Không có secret/log nhạy cảm bị commit.
