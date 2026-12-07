import 'package:chat_frontend/data/models/avatar.dart';
import 'package:chat_frontend/features/chat/room/widgets/group_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Avatar ghép của nhóm chưa đặt ảnh riêng: mỗi ô lấy ảnh thật của thành viên,
/// ô nào chưa có ảnh thì rơi về chữ cái đầu (chữ cái CUỐI của tên theo lối Việt
/// Nam: "Ngô Văn Phiên" → "P").
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: Center(child: child)),
  );

  Avatar avatarAt(String prefix) => Avatar(
    smallUrl: '$prefix/64.jpg',
    mediumUrl: '$prefix/128.jpg',
    largeUrl: '$prefix/256.jpg',
    xlargeUrl: '$prefix/512.jpg',
  );

  testWidgets('Thành viên chưa có ảnh → chỉ hiện chữ cái đầu, không có Image', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const GroupAvatar(
          members: [
            (userId: 'u_1', displayName: 'Ngô Văn Phiên', avatar: null),
            (userId: 'u_2', displayName: 'Trần Bình', avatar: null),
          ],
          size: 48,
        ),
      ),
    );

    expect(find.text('P'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('Thành viên có ảnh → render Image đè lên chữ cái đầu', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        GroupAvatar(
          members: [
            (
              userId: 'u_1',
              displayName: 'Ngô Văn Phiên',
              avatar: avatarAt('http://cdn.test/user/a'),
            ),
            (userId: 'u_2', displayName: 'Trần Bình', avatar: null),
          ],
          size: 48,
        ),
      ),
    );

    // Ô có ảnh: 1 Image; ô còn lại vẫn là chữ cái.
    expect(find.byType(Image), findsOneWidget);
    // Chữ cái vẫn nằm dưới ảnh → không bao giờ lộ ô trống khi ảnh đang tải.
    expect(find.text('P'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
  });

  testWidgets('Danh sách rỗng → icon nhóm, không ném lỗi', (tester) async {
    await tester.pumpWidget(wrap(const GroupAvatar(members: [], size: 48)));

    expect(find.byIcon(Icons.group), findsOneWidget);
  });
}
