// Đo số lần REBUILD thừa của ConversationTile khi presence thay đổi.
//
// Vấn đề nghi ngờ: conversation_tile.dart đọc `ref.watch(userPresenceProvider)`
// (cả Map) thay vì select() theo từng userId → MỘT user bất kỳ online/offline
// làm MỌI tile đang hiển thị rebuild. Test này đo con số thực tế bằng hook
// debugOnRebuildDirtyWidget của framework (đếm chính xác, không ước lượng).
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/state/user_presence_state.dart';
import 'package:chat_frontend/features/chat/widgets/conversation_tile.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:chat_frontend/data/models/user_presence.dart';
import 'package:chat_frontend/data/presence_repository.dart';
import 'package:flutter_test/flutter_test.dart';

const _tileCount = 12;

ConversationSummary _dmConversation(int index) => ConversationSummary(
  conversationId: 'c_$index',
  peer: UserSummary(
    id: 'u_peer_$index',
    username: 'peer$index',
    displayName: 'Peer $index',
  ),
  lastMessage: LastMessagePreview(
    id: 'm_$index',
    text: 'Tin cuối của hội thoại $index',
    ts: 1751932800000 + index,
    senderIsMe: false,
  ),
);

Widget _tile(int index) => ConversationTile(
  conversation: _dmConversation(index),
  pinned: false,
  selected: false,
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
);

class _StubPresenceRepository implements PresenceRepository {
  @override
  Future<PresenceSnapshot> fetchPresence(List<String> userIds) async =>
      PresenceSnapshot(
        presenceByUserId: const {},
        serverTime: DateTime.now().toUtc(),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Một presence event làm bao nhiêu ConversationTile rebuild?', (
    tester,
  ) async {
    // Màn hình đủ cao để cả 12 tile cùng hiển thị (mô phỏng list dài trên desktop).
    tester.view.physicalSize = const Size(700, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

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
            body: ListView(
              children: [for (var i = 0; i < _tileCount; i++) _tile(i)],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final visibleTiles = tester
        .widgetList<ConversationTile>(find.byType(ConversationTile))
        .length;

    var tileRebuilds = 0;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      if (element.widget is ConversationTile) tileRebuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ConversationTile).first),
    );
    final presence = container.read(userPresenceProvider.notifier);

    // Kịch bản A: peer CÓ trong list online → lý tưởng chỉ 1 tile rebuild.
    tileRebuilds = 0;
    presence.applyServerPresence(const {
      'u_peer_0': UserPresence(online: true),
    });
    await tester.pump();
    final rebuildsForRelevantPeer = tileRebuilds;

    // Kịch bản B: user KHÔNG liên quan tile nào online → lý tưởng 0 tile rebuild.
    tileRebuilds = 0;
    presence.applyServerPresence(const {
      'u_stranger_999': UserPresence(online: true),
    });
    await tester.pump();
    final rebuildsForUnrelatedUser = tileRebuilds;

    debugPrint('\n== Rebuild ConversationTile khi presence đổi ==');
    debugPrint('Tile đang hiển thị:                        $visibleTiles');
    debugPrint(
      'A. 1 peer trong list online   → rebuild:   '
      '$rebuildsForRelevantPeer tile (lý tưởng: 1)',
    );
    debugPrint(
      'B. 1 user KHÔNG trong list online → rebuild: '
      '$rebuildsForUnrelatedUser tile (lý tưởng: 0)',
    );

    // Sanity: kịch bản A tối thiểu phải rebuild tile của chính peer đó.
    expect(rebuildsForRelevantPeer, greaterThanOrEqualTo(1));
  });
}
