// Lượt nhắc được LƯU dạng `<@userId>` để tên đi theo hồ sơ hiện tại, nên bong
// bóng phải được cấp danh sách thành viên mới dịch ngược ra tên. Thiếu danh
// sách thì mọi lượt nhắc trong nhóm đều hiện "@Người dùng".

import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  RoomMember member(String userId, String displayName) => RoomMember(
    userId: userId,
    username: userId,
    displayName: displayName,
    avatar: null,
    role: 'member',
    joinedAt: DateTime(2026, 8, 9),
  );

  Widget wrap(Widget child) => ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(body: Center(child: child)),
    ),
  );

  Widget bubble({required String text, List<RoomMember> members = const []}) =>
      MessageBubble(
        text: text,
        timestamp: DateTime(2026, 8, 9, 21, 36),
        isMe: true,
        isClusterHead: true,
        isClusterTail: true,
        isLastFromMe: true,
        isRoom: true,
        roomMembers: members,
      );

  testWidgets('Có danh sách thành viên → `<@id>` hiện đúng tên người', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        bubble(
          text: '<@u_alice> haha',
          members: [member('u_alice', 'Ngô Văn Phiên')],
        ),
      ),
    );

    expect(find.textContaining('@Ngô Văn Phiên'), findsOneWidget);
    expect(find.textContaining('@Người dùng'), findsNothing);
  });

  testWidgets('Người được nhắc đã rời nhóm → lùi về "@Người dùng"', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        bubble(
          text: '<@u_alice> haha',
          members: [member('u_bob', 'Người khác')],
        ),
      ),
    );

    expect(find.textContaining('@Người dùng'), findsOneWidget);
  });
}
