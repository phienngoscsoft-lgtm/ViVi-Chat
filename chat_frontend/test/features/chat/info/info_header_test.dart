import 'package:chat_frontend/core/theme/app_icons.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/info/widgets/info_header.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _peer = UserSummary(
  id: 'u_peer',
  username: 'peer',
  displayName: 'Ngô Quốc Đạt',
);

const _needFirstMessage = 'Hãy gửi tin nhắn đầu tiên để dùng tính năng này';

Widget _wrap({required bool canEditNickname}) => ProviderScope(
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(
      body: InfoHeader(
        conversationId: canEditNickname ? 'c_01HCONV' : 'u_me_u_peer',
        peer: _peer,
        canEditNickname: canEditNickname,
      ),
    ),
  ),
);

void main() {
  group('InfoHeader — nút đổi tên gợi nhớ', () {
    testWidgets(
      'DM chưa có hội thoại → bấm bút chì hiện hướng dẫn, không mở dialog',
      (tester) async {
        // given — tên gợi nhớ lưu theo conversationId; DM chưa có conversation
        // thì PUT nickname sẽ 403, nên nút bị làm mờ và chỉ giải thích
        await tester.pumpWidget(_wrap(canEditNickname: false));

        await tester.tap(find.byIcon(AppIcons.edit));
        await tester.pump();

        expect(find.text(_needFirstMessage), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);

        // Chạy hết timer tự-ẩn của toast (2s) để không còn timer treo.
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
      },
    );

    testWidgets('DM đã có hội thoại → bấm bút chì mở dialog đổi tên', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(canEditNickname: true));

      await tester.tap(find.byIcon(AppIcons.edit));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(_needFirstMessage), findsNothing);
    });
  });
}
