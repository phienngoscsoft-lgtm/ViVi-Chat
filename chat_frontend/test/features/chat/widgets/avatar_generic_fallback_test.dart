import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/core/app_assets.dart';
import 'package:chat_frontend/features/chat/widgets/avatar_with_presence.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Ảnh thay thế khi người dùng chưa đặt avatar.
///
/// Màn hình cuộc gọi phải hiện hình người xám giống UI cuộc gọi native trên
/// mobile; danh sách và khung chat vẫn giữ chữ cái đầu vì ở cỡ nhỏ, chữ cái
/// phân biệt người tốt hơn các hình xám giống hệt nhau.
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: child),
  );

  group('AvatarWithPresence — chưa có avatar', () {
    testWidgets('Mặc định → hiện chữ cái đầu của tên', (tester) async {
      await tester.pumpWidget(
        wrap(const AvatarWithPresence(displayName: 'Phiên', seed: 'u_1')),
      );

      expect(find.text('P'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets(
      'useGenericPersonFallback → hiện hình người xám, không còn chữ cái',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            const AvatarWithPresence(
              displayName: 'Phiên',
              seed: 'u_1',
              useGenericPersonFallback: true,
            ),
          ),
        );

        expect(find.text('P'), findsNothing);
        final image = tester.widget<Image>(find.byType(Image));
        expect((image.image as AssetImage).assetName, defaultAvatarAsset);
      },
    );

    testWidgets('Tên rỗng + cờ bật → vẫn là hình người xám, không ra "?"', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const AvatarWithPresence(
            displayName: '',
            seed: '',
            useGenericPersonFallback: true,
          ),
        ),
      );

      expect(find.text('?'), findsNothing);
      expect(find.byType(Image), findsOneWidget);
    });
  });
}
