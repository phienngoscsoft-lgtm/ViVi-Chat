import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'utils/diag_log.dart';
import '../data/models/message.dart';
import '../features/admin/admin_user_management_pane.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/splash_screen.dart';
import '../features/bookmarks/bookmarks_screen.dart';
import '../features/chat/my_documents/documents_cleanup_screen.dart';
import '../features/chat/chat_open_args.dart';
import '../features/chat/chat_screen.dart';
import '../features/chat/chat_shell.dart';
import '../features/chat/info/conversation_info_screen.dart';
import '../features/chat/info/storage_screen.dart';
import '../features/chat/room/create_room_screen.dart';
import '../features/chat/room/room_add_members_screen.dart';
import '../features/call/call_screen.dart';
import '../features/chat/room/room_members_screen.dart';
import '../features/forward/forward_screen.dart';
import '../features/share_receiver/incoming_share.dart';
import '../features/share_receiver/share_receiver_screen.dart';
import '../features/user_search/user_search_screen.dart';

import '../services/auth_storage.dart';

import '../features/chat/conversations_screen.dart';
import '../features/chat/welcome_pane.dart';
import 'layout/responsive.dart';

/// Root navigator key — dùng cho mọi route NGOÀI ShellRoute (auth, search,
/// forward, bookmarks). Đặt ở module scope (static instance) → KHÔNG đổi giữa
/// rebuild → Navigator state ổn định.
var _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
var _shellNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'shell');
var scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

GlobalKey<NavigatorState> get rootNavigatorKey => _rootNavigatorKey;

/// Mở màn hình cuộc gọi `/call` một cách idempotent — không đẩy trùng nếu đã
/// đứng ở đó.
///
/// Khi app khởi động lạnh từ nút "Nghe" trên thông báo cuộc gọi, có hai luồng
/// độc lập cùng muốn mở `/call`: SplashScreen (sau khi xác thực) và luồng
/// accept-from-push (`global_chat_listener`). Chúng chạy đua và có thể cùng gọi
/// mở màn gọi; guard này đảm bảo chỉ có đúng một frame `/call` trên stack dù
/// thứ tự thế nào.
void pushCallScreenOnce(GoRouter router) {
  if (router.state.uri.path == '/call') return;
  pushAboveMainScreen(router, '/call');
}

/// Đẩy [location] lên trên màn chính, không bao giờ chồng lên splash `/`.
///
/// Splash chỉ là loading tạm: nếu nó còn nằm dưới đáy stack thì khi pop route
/// vừa đẩy sẽ lộ ra màn trắng quay vòng vĩnh viễn. Không thể `go` rồi `push`
/// liền nhau vì redirect của router là async — `go` chưa áp xong, `push` lấy
/// stack cũ (còn splash) làm nền và ghi đè luôn lệnh `go`. Phải đợi router rời
/// splash thật sự rồi mới push.
Future<T?> pushAboveMainScreen<T extends Object?>(
  GoRouter router,
  String location, {
  Object? extra,
}) async {
  if (router.state.uri.path == '/') {
    router.go('/conversations');
    await _waitUntilRouterLeaves(router, '/');
  }
  return router.push<T>(location, extra: extra);
}

/// Đẩy [location] khi splash `/` đã TỰ điều hướng xong vào màn chính.
///
/// Khác [pushAboveMainScreen]: không tự `go` rời splash. Splash còn đang gọi
/// `/api/me` và sẽ `go('/conversations')` khi xong — lệnh `go` đó xoá sạch stack,
/// nên mọi `push` xảy ra trước nó đều mất (gốc lỗi "tap thông báo lúc app bị
/// killed chỉ vào danh sách hội thoại"). Splash chuyển sang `/login` → bỏ qua.
Future<void> pushAfterSplashSettles(GoRouter router, String location) async {
  if (router.state.uri.path == '/') {
    await _waitUntilRouterLeaves(router, '/', timeout: _splashBootstrapTimeout);
  }
  final current = router.state.uri.path;
  if (current == '/' || current == '/login' || current == location) return;
  await router.push(location);
}

const _routerSettleTimeout = Duration(seconds: 3);
// Splash chờ `/api/me` — mạng di động lúc mở lạnh có thể chậm hơn nhiều so với
// một lần áp redirect.
const _splashBootstrapTimeout = Duration(seconds: 30);
const _shareReceiverFadeDuration = Duration(milliseconds: 150);

Future<void> _waitUntilRouterLeaves(
  GoRouter router,
  String path, {
  Duration timeout = _routerSettleTimeout,
}) {
  final delegate = router.routerDelegate;
  final completer = Completer<void>();
  void onRouteChanged() {
    if (delegate.currentConfiguration.uri.path == path) return;
    delegate.removeListener(onRouteChanged);
    if (!completer.isCompleted) completer.complete();
  }

  delegate.addListener(onRouteChanged);
  onRouteChanged();
  return completer.future.timeout(
    timeout,
    onTimeout: () => delegate.removeListener(onRouteChanged),
  );
}

/// Helper để sinh ra Page chuyển cảnh phù hợp theo kích thước màn hình.
///  - Trên Wide layout (Desktop/Web): sử dụng NoTransitionPage để tránh lỗi trùng lặp key HeroController của GoRouter.
///  - Trên Narrow layout (Mobile): sử dụng CupertinoPage để tạo hiệu ứng trượt Zalo-style (phải qua trái) mượt mà và hỗ trợ vuốt back.
Page<dynamic> _buildPage({
  required BuildContext context,
  required GoRouterState state,
  required Widget child,
}) {
  if (!usesMobileUi(context)) {
    return NoTransitionPage(key: state.pageKey, child: child);
  }
  return CupertinoPage(key: state.pageKey, child: child);
}

/// Đích cần chuyển hướng tới cho [location], hoặc `null` nếu được ở nguyên đó.
String? _redirectForSession(String? token, String location) {
  final isAuthed = token != null && token.isNotEmpty;
  final atAuthPage = location == '/login';

  if (!isAuthed && !atAuthPage) {
    // Mốc chẩn đoán duy nhất cho câu hỏi "vì sao app bật lên là màn Login":
    // ghi lại nơi người dùng đang định tới lúc bị đá về đăng nhập.
    DiagLog.log('[AUTH] không có token → chuyển hướng $location → /login');
    return '/login';
  }
  if (isAuthed && atAuthPage) return '/conversations';
  return null;
}

/// Provider chứa GoRouter — chỉ build **1 lần** cho toàn vòng đời app.
///
/// Lưu ý quan trọng:
///  - Dùng `ref.read` (không phải `ref.watch`) → Provider không có dep, không
///    rebuild khi AuthNotifier notify. `refreshListenable` đã đủ để
///    re-evaluate redirect.
///  - Dùng `NoTransitionPage` cho mọi route → tránh `HeroControllerScope`
///    duplicate key trên Flutter Web (known issue go_router 14.x). Trên web
///    transition mặc định không thấy gì nên không mất UX.
final routerProvider = Provider<GoRouter>((ref) {
  _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
  _shellNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'shell');
  scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  final storage = ref.read(authStorageProvider);
  final authNotifier = ref.read(authNotifierProvider);
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: authNotifier,
    redirect: (context, state) {
      final location = state.matchedLocation;
      if (location == '/') return null;

      // Trả lời ĐỒNG BỘ khi phiên đã nằm sẵn trong RAM — đây là điều kiện để
      // `context.go(...)` áp được ngay trong cùng một khung hình.
      //
      // Redirect async mở ra một khoảng chờ giữa lúc gọi `go` và lúc route mới
      // được áp. Trong khoảng đó, mỗi lần routerDelegate báo route hiện tại về
      // engine, `GoRouteInformationProvider.value` bị ghi đè bằng URL CŨ; rồi
      // bất kỳ tick nào của `refreshListenable` (làm mới token, đăng nhập lại)
      // cũng huỷ lượt điều hướng đang chờ và áp lại đúng URL cũ đó. Cú bấm vào
      // hội thoại khi ấy rơi vào hư không và người dùng phải bấm lần thứ hai.
      if (storage.isSessionLoaded) {
        return _redirectForSession(storage.currentToken, location);
      }
      // Chỉ những khung hình đầu tiên (chưa đọc xong Keychain/DPAPI) mới rơi
      // vào nhánh chờ này; lúc đó app còn ở splash nên không có cú bấm nào để
      // mất.
      return storage.ensureSessionLoaded().then(
        (_) => _redirectForSession(storage.currentToken, location),
      );
    },
    routes: [
      GoRoute(
        path: '/',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (_, state) =>
            NoTransitionPage(key: state.pageKey, child: const SplashScreen()),
      ),
      GoRoute(
        path: '/login',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (_, state) =>
            NoTransitionPage(key: state.pageKey, child: const LoginScreen()),
      ),
      // Global search KHÔNG có route riêng — nó render inline trong cột
      // ConversationsScreen (Zalo-style: bấm search trên cột trái thì panel
      // search chiếm chính cột đó, cột chat bên phải giữ nguyên). Xem
      // `features/global_search/global_search_pane.dart` + state
      // `searchPaneOpenProvider`.
      GoRoute(
        path: '/search/users',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _buildPage(
          context: context,
          state: state,
          child: const UserSearchScreen(),
        ),
      ),
      // Feature 017 — Màn hình trong cuộc gọi. Không cần param: nội dung
      // driven bởi callControllerProvider; tự pop khi cuộc gọi kết thúc.
      GoRoute(
        path: '/call',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (_, state) =>
            NoTransitionPage(key: state.pageKey, child: const CallScreen()),
      ),
      // Feature 015 — Trang "Thông tin tài khoản" giờ là modal centered
      // (xem `AccountInfoModal.show()` gọi từ NavRail), không cần route riêng.
      // Feature — Chia sẻ danh thiếp giờ là modal centered
      // (`ShareNameCardModal.show()` gọi từ composer), không cần route riêng.
      // Feature 014 — Modal route tạo nhóm chat mới. Wide layout dùng
      // CustomTransitionPage opaque=false để CreateRoomScreen render overlay
      // backdrop xám phía trên trang chính (giống Zalo PC). Narrow layout
      // CreateRoomScreen tự render fullscreen Scaffold. Caller truyền
      // `seedPeerId` qua query param để pre-select peer.
      GoRoute(
        path: '/rooms/new',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          // Feature 014 — seedMemberIds CSV: vd "u_1,u_2,u_3" để pre-select
          // multi members ("Copy nhóm"). seedPeerId single dùng cho DM info
          // panel "Tạo nhóm".
          final seedCsv = state.uri.queryParameters['seedMemberIds'];
          final seedMemberIds = (seedCsv == null || seedCsv.isEmpty)
              ? const <String>[]
              : seedCsv.split(',').where((s) => s.isNotEmpty).toList();
          final child = CreateRoomScreen(
            seedPeerId: state.uri.queryParameters['seedPeerId'],
            seedMemberIds: seedMemberIds,
          );
          if (!usesMobileUi(context)) {
            return CustomTransitionPage(
              key: state.pageKey,
              opaque: false,
              barrierDismissible: false,
              transitionsBuilder: (_, _, _, child) => child,
              child: child,
            );
          }
          return CupertinoPage(key: state.pageKey, child: child);
        },
      ),
      // Feature 014 US2 — Screen full danh sách thành viên nhóm. Admin tap
      // row → bottom sheet promote/demote/kick; mọi role tap "+" để mở
      // add screen.
      GoRoute(
        path: '/rooms/:roomId/members',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final roomId = state.pathParameters['roomId']!;
          return _buildPage(
            context: context,
            state: state,
            child: RoomMembersScreen(roomId: roomId),
          );
        },
      ),
      // Feature 014 US2 — Screen thêm thành viên cho room hiện có. Wide
      // layout: modal centered backdrop xám (giống CreateRoomScreen);
      // narrow: fullscreen Scaffold. Dùng CustomTransitionPage opaque=false
      // để cho phép layer trang chính nhìn xuyên qua backdrop.
      GoRoute(
        path: '/rooms/:roomId/members/add',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final roomId = state.pathParameters['roomId']!;
          final child = RoomAddMembersScreen(roomId: roomId);
          if (!usesMobileUi(context)) {
            return CustomTransitionPage(
              key: state.pageKey,
              opaque: false,
              barrierDismissible: false,
              transitionsBuilder: (_, _, _, child) => child,
              child: child,
            );
          }
          return CupertinoPage(key: state.pageKey, child: child);
        },
      ),
      // Feature 031 — Màn dọn dẹp kho cá nhân. Route gốc (không lồng trong
      // shell hội thoại) vì mở được từ mọi cảnh báo dung lượng.
      GoRoute(
        path: '/my-documents/cleanup',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _buildPage(
          context: context,
          state: state,
          child: const DocumentsCleanupScreen(),
        ),
      ),
      // Lối vào quản lý nhân viên trên điện thoại (menu "+"), nơi không có nav
      // rail. Quyền do backend kiểm trên từng request; menu chỉ hiện với admin.
      GoRoute(
        path: '/admin/users',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _buildPage(
          context: context,
          state: state,
          child: const AdminUserManagementPane(),
        ),
      ),
      GoRoute(
        path: '/bookmarks',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => _buildPage(
          context: context,
          state: state,
          child: const BookmarksScreen(),
        ),
      ),
      GoRoute(
        path: '/forward',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final extra = state.extra;
          final messages = extra is List<ChatMessage>
              ? extra
              : const <ChatMessage>[];
          final child = ForwardScreen(messages: messages);
          if (!usesMobileUi(context)) {
            return CustomTransitionPage(
              key: state.pageKey,
              opaque: false,
              barrierDismissible: false,
              transitionsBuilder: (_, _, _, child) => child,
              child: child,
            );
          }
          return CupertinoPage(key: state.pageKey, child: child);
        },
      ),
      GoRoute(
        path: '/share-receiver',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final extra = state.extra;
          final share = extra is IncomingShare ? extra : const IncomingShare();
          final child = ShareReceiverScreen(share: share);
          if (!usesMobileUi(context)) {
            return CustomTransitionPage(
              key: state.pageKey,
              opaque: false,
              barrierDismissible: false,
              transitionsBuilder: (_, _, _, child) => child,
              child: child,
            );
          }
          // Người dùng vừa bấm chọn ViVi Chat trong share sheet của app khác —
          // màn này là thứ đầu tiên họ chờ thấy. Hiệu ứng trượt ngang/dọc chồng
          // thêm ~400ms sau splash và làm lộ danh sách hội thoại lướt qua bên
          // dưới, nên chỉ mờ dần thật nhanh.
          return CustomTransitionPage(
            key: state.pageKey,
            transitionDuration: _shareReceiverFadeDuration,
            reverseTransitionDuration: _shareReceiverFadeDuration,
            transitionsBuilder: (_, animation, _, child) =>
                FadeTransition(opacity: animation, child: child),
            child: child,
          );
        },
      ),

      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => ChatShell(
          atConversationsRoot: state.matchedLocation == '/conversations',
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/conversations',
            pageBuilder: (context, state) {
              final wide = !usesMobileUi(context);
              return NoTransitionPage(
                key: state.pageKey,
                child: wide ? const WelcomePane() : const ConversationsScreen(),
              );
            },
          ),
          GoRoute(
            path: '/chat/:peerId',
            pageBuilder: (context, state) {
              final peerId = state.pathParameters['peerId']!;
              final extra = state.extra;
              // extra có thể là String (chỉ tên — các nơi mở cũ) hoặc
              // ChatOpenArgs (tên + avatar — mở từ danh sách hội thoại).
              final displayName = switch (extra) {
                String s => s,
                ChatOpenArgs a => a.displayName,
                _ => null,
              };
              final initialAvatar = extra is ChatOpenArgs ? extra.avatar : null;
              return _buildPage(
                context: context,
                state: state,
                child: ChatScreen(
                  peerId: peerId,
                  peerDisplayName: displayName,
                  initialAvatar: initialAvatar,
                ),
              );
            },
          ),
        ],
      ),
      // Feature 013 — Conversation Info Panel. Đặt NGOÀI ShellRoute để mobile
      // mở fullscreen với AppBar back riêng (không bị bao bởi 3-pane layout).
      // Trên wide layout, panel hiển thị side-by-side trong chat_shell.dart
      // (không cần route này).
      GoRoute(
        path: '/chat/:peerId/info',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final peerId = state.pathParameters['peerId']!;
          return _buildPage(
            context: context,
            state: state,
            child: ConversationInfoScreen(peerId: peerId),
          );
        },
      ),
      // Cả 3 route đều mở chung màn "Kho lưu trữ" — chỉ khác tab khởi đầu.
      // Giữ 3 path riêng để panel info / deep-link cũ không đổi.
      GoRoute(
        path: '/chat/:peerId/info/media',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final conversationId = state.extra as String? ?? '';
          final peerId = state.pathParameters['peerId'] ?? '';
          return _buildPage(
            context: context,
            state: state,
            child: StorageScreen(
              conversationId: conversationId,
              peerId: peerId,
              initialTab: StorageTab.media,
            ),
          );
        },
      ),
      GoRoute(
        path: '/chat/:peerId/info/files',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final conversationId = state.extra as String? ?? '';
          final peerId = state.pathParameters['peerId'] ?? '';
          return _buildPage(
            context: context,
            state: state,
            child: StorageScreen(
              conversationId: conversationId,
              peerId: peerId,
              initialTab: StorageTab.files,
            ),
          );
        },
      ),
      // Feature 030 — Tab "Văn bản" của kho lưu trữ.
      GoRoute(
        path: '/chat/:peerId/info/texts',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final conversationId = state.extra as String? ?? '';
          final peerId = state.pathParameters['peerId'] ?? '';
          return _buildPage(
            context: context,
            state: state,
            child: StorageScreen(
              conversationId: conversationId,
              peerId: peerId,
              initialTab: StorageTab.texts,
            ),
          );
        },
      ),
      GoRoute(
        path: '/chat/:peerId/info/links',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          final conversationId = state.extra as String? ?? '';
          final peerId = state.pathParameters['peerId'] ?? '';
          return _buildPage(
            context: context,
            state: state,
            child: StorageScreen(
              conversationId: conversationId,
              peerId: peerId,
              initialTab: StorageTab.links,
            ),
          );
        },
      ),
    ],
  );
});
