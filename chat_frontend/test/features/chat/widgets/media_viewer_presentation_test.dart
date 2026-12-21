import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/state/chat_interactions_state.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer_actions.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_users_sheet.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Hành động giả: chỉ ghi lại trình xem đã nhờ làm gì.
class _RecordingActions extends ChangeNotifier implements MediaViewerActions {
  final removed = StreamController<String>.broadcast();
  final shared = <String>[];

  @override
  MediaViewerCapabilities get capabilities => MediaViewerCapabilities.viewOnly;

  @override
  Listenable get reactionsChanged => this;

  @override
  ChatInteractionsState get reactionState => const ChatInteractionsState();

  @override
  Stream<String> get removedMessageIds => removed.stream;

  @override
  List<ReactionUser> reactionUsersOf(String messageId) => const [];

  @override
  Future<void> toggleReaction(String messageId, String emoji) async {}

  @override
  Future<void> deleteForMe(String messageId) async {}

  @override
  Future<void> recall(String messageId) async {}

  @override
  Future<void> copyImage(BuildContext context, Attachment attachment) async {}

  @override
  void share(MediaGalleryItem item) => shared.add(item.messageId);

  @override
  void viewOriginalMessage(String messageId) {}

  @override
  Future<MediaGalleryPage> loadPage(DateTime? before) async =>
      const MediaGalleryPage(items: []);
}

MediaGalleryItem _photo(String id) => MediaGalleryItem(
  messageId: id,
  senderId: 'alice',
  senderName: 'Alice',
  attachment: Attachment(
    url: 'https://cdn.test/$id.png',
    mime: 'image/png',
    size: 1,
  ),
  ts: DateTime(2026, 9, 28),
);

void main() {
  late _RecordingActions actions;
  late int closeCount;

  setUp(() {
    actions = _RecordingActions();
    closeCount = 0;
  });

  Future<void> pumpViewer(
    WidgetTester tester,
    MediaViewerPresentation presentation, {
    List<MediaGalleryItem>? items,
  }) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: MediaViewer(
          items: items ?? [_photo('m1'), _photo('m2')],
          initialIndex: 0,
          actions: actions,
          presentation: presentation,
          onClose: () => closeCount++,
        ),
      ),
    );
    await tester.pump();
  }

  group('Trình xem trong cửa sổ riêng (desktop)', () {
    testWidgets('Bấm vào nền đen → cửa sổ KHÔNG đóng', (tester) async {
      await pumpViewer(tester, MediaViewerPresentation.standaloneWindow);

      await tester.tapAt(const Offset(300, 300));
      await tester.pump();

      expect(closeCount, 0);
    });

    testWidgets('Kéo dọc ảnh → cửa sổ KHÔNG đóng', (tester) async {
      await pumpViewer(tester, MediaViewerPresentation.standaloneWindow);

      await tester.dragFrom(const Offset(400, 300), const Offset(0, 300));
      // Ảnh đang tải (vòng xoay) nên không chờ "settle" được — đợi quá thời
      // gian hoạt ảnh kéo-để-đóng là đủ.
      await tester.pump(const Duration(milliseconds: 400));

      expect(closeCount, 0);
    });

    testWidgets('Phím Esc → đóng cửa sổ', (tester) async {
      await pumpViewer(tester, MediaViewerPresentation.standaloneWindow);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      expect(closeCount, 1);
    });

    testWidgets('Header không có nút "Đóng" trùng với nút X của cửa sổ', (
      tester,
    ) async {
      await pumpViewer(tester, MediaViewerPresentation.standaloneWindow);

      expect(find.widgetWithText(TextButton, 'Đóng'), findsNothing);
    });

    testWidgets('Tin đang xem bị gỡ ở nơi khác → biến khỏi danh sách', (
      tester,
    ) async {
      await pumpViewer(tester, MediaViewerPresentation.standaloneWindow);

      actions.removed.add('m1');
      await tester.pump();
      await tester.pump();

      expect(closeCount, 0, reason: 'còn ảnh m2 nên chưa đóng');
      actions.removed.add('m2');
      await tester.pump();
      expect(closeCount, 1, reason: 'hết ảnh thì đóng trình xem');
    });

    testWidgets('Chia sẻ → nhờ actions, không tự điều hướng', (tester) async {
      await pumpViewer(tester, MediaViewerPresentation.standaloneWindow);

      await tester.tap(find.byTooltip('Chia sẻ'));
      await tester.pump();

      expect(actions.shared, ['m1']);
    });
  });

  group('Trình xem lớp phủ trong app (web/mobile) — giữ hành vi cũ', () {
    testWidgets('Bấm vào nền đen → đóng', (tester) async {
      await pumpViewer(tester, MediaViewerPresentation.overlay);

      await tester.tapAt(const Offset(300, 300));
      await tester.pump(const Duration(milliseconds: 400));

      expect(closeCount, 1);
    });

    testWidgets('Header có nút "Đóng"', (tester) async {
      await pumpViewer(tester, MediaViewerPresentation.overlay);

      // Kiểu Viber: nút chữ "Đóng" ở góc phải thanh đầu.
      await tester.tap(find.widgetWithText(TextButton, 'Đóng'));
      await tester.pump();

      expect(closeCount, 1);
    });
  });
}
