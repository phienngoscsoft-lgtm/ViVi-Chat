import 'package:chat_frontend/core/theme/app_icons.dart';
import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_presence.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/data/presence_repository.dart';
import 'package:chat_frontend/features/chat/state/user_presence_state.dart';
import 'package:chat_frontend/features/chat/widgets/conversation_tile.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/features/chat/widgets/conversation_hover_actions.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubPresenceRepository implements PresenceRepository {
  @override
  Future<PresenceSnapshot> fetchPresence(List<String> userIds) async =>
      PresenceSnapshot(
        presenceByUserId: const <String, UserPresence>{},
        serverTime: DateTime.now().toUtc(),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Dòng danh sách theo bố cục Viber (docs-app-chat/giao-dien-viber.md):
/// vòng số chưa đọc màu thương hiệu, xám khi đã tắt thông báo, xem trước tối
/// đa hai dòng, ô đang chọn bo góc.
void main() {
  Future<void> pumpTile(
    WidgetTester tester, {
    int unreadCount = 0,
    DateTime? mutedUntil,
    bool selected = false,
    String lastMessageText = 'Xin chào',
  }) async {
    final conversation = ConversationSummary(
      conversationId: 'c_1',
      peer: const UserSummary(id: 'u_an', username: 'an', displayName: 'An'),
      lastMessage: LastMessagePreview(
        id: 'm_1',
        text: lastMessageText,
        ts: 1751932800000,
        senderIsMe: false,
      ),
      unreadCount: unreadCount,
      mutedUntil: mutedUntil,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userPresenceProvider.overrideWith(
            (ref) => UserPresenceNotifier(
              repository: _StubPresenceRepository(),
              listenToAppLifecycle: false,
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: SizedBox(
              width: 300,
              child: ConversationTile(
                conversation: conversation,
                pinned: false,
                selected: selected,
                onTap: () {},
                onTogglePin: () {},
                onMarkRead: () {},
                onMarkUnread: () {},
                onToggleMoveToKhac: () {},
                onMute: (_) {},
                onDelete: () {},
                onHide: () {},
                onClearHistory: () {},
                onAssignTag: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Color badgeColorOf(WidgetTester tester, String label) {
    final badge = tester.widget<Container>(
      find
          .ancestor(of: find.text(label), matching: find.byType(Container))
          .first,
    );
    return (badge.decoration! as BoxDecoration).color!;
  }

  group('ConversationTile — vòng số chưa đọc', () {
    testWidgets(
      'Có 3 tin chưa đọc, đang bật thông báo → vòng số màu thương hiệu',
      (tester) async {
        // given / when
        await pumpTile(tester, unreadCount: 3);

        // then
        expect(badgeColorOf(tester, '3'), AppColors.unreadBadge);
      },
    );

    testWidgets('Có tin chưa đọc nhưng đã tắt thông báo → vòng số xám', (
      tester,
    ) async {
      // given — tắt thông báo tới một giờ sau
      final mutedUntil = DateTime.now().add(const Duration(hours: 1));

      // when
      await pumpTile(tester, unreadCount: 3, mutedUntil: mutedUntil);

      // then
      expect(badgeColorOf(tester, '3'), AppColors.unreadBadgeMuted);
      expect(
        find.byIcon(AppIcons.muted),
        findsOneWidget,
        reason: 'loa gạch hiện ngay sau tên khi đã tắt thông báo',
      );
    });

    testWidgets('Hơn 99 tin chưa đọc → hiện "99+"', (tester) async {
      await pumpTile(tester, unreadCount: 120);

      expect(find.text('99+'), findsOneWidget);
    });
  });

  group('ConversationTile — bố cục dòng', () {
    testWidgets('Tin cuối dài → xem trước tối đa 2 dòng, cắt bằng "…"', (
      tester,
    ) async {
      // given
      final longText = List.filled(40, 'nội dung dài').join(' ');

      // when
      await pumpTile(tester, lastMessageText: longText);

      // then
      final preview = tester.widget<RichText>(
        find.textContaining('nội dung dài', findRichText: true),
      );
      expect(preview.maxLines, 2);
      expect(preview.overflow, TextOverflow.ellipsis);
    });

    testWidgets('Dòng đang chọn → nền xanh nhạt, bo góc', (tester) async {
      await pumpTile(tester, selected: true);

      final selectedInk = tester.widget<Ink>(find.byType(Ink).first);
      final decoration = selectedInk.decoration! as BoxDecoration;
      expect(decoration.color, AppColors.selected);
      expect(decoration.borderRadius, isNotNull);
    });

    testWidgets('Dòng không chọn → không tô nền', (tester) async {
      await pumpTile(tester);

      final ink = tester.widget<Ink>(find.byType(Ink).first);
      expect((ink.decoration! as BoxDecoration).color, isNull);
    });
  });

  group('Thanh nút khi rê chuột (kiểu Viber)', () {
    testWidgets(
      'Rê chuột lên dòng 0,5 giây → hiện thanh nút; rời chuột → ẩn',
      (tester) async {
        // given
        await pumpTile(tester);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: Offset.zero);

        // when — rê vào giữa dòng, chưa đủ 0,5 giây
        await mouse.moveTo(tester.getCenter(find.byType(ConversationTile)));
        await tester.pump(const Duration(milliseconds: 200));

        // then
        expect(find.byType(ConversationHoverActions), findsNothing);
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(ConversationHoverActions), findsOneWidget);

        await mouse.moveTo(const Offset(1000, 1000));
        await tester.pump();
        expect(find.byType(ConversationHoverActions), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  });
}
