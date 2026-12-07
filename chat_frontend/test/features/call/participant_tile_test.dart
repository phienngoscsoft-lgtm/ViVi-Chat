import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/call/widgets/participant_tile.dart';
import 'package:chat_frontend/features/chat/widgets/avatar_with_presence.dart';
import 'package:chat_frontend/services/call_media_service.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 017 — ô participant: avatar khi camera tắt (US2), icon mute (FR-009).
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: SizedBox(width: 200, height: 260, child: child)),
  );

  testWidgets('camera tắt + không có avatarUrl → fallback chữ cái đầu', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const ParticipantTile(
          participant: CallTileInfo(
            identity: 'u_bob',
            name: 'Bob',
            micMuted: false,
            cameraOn: false,
          ),
        ),
      ),
    );

    // Màn hình cuộc gọi dùng hình người xám thay chữ cái đầu, để khớp UI cuộc
    // gọi native trên mobile (xem defaultCallAvatarAsset).
    expect(find.text('B'), findsNothing);
    final avatar = tester.widget<AvatarWithPresence>(
      find.byType(AvatarWithPresence),
    );
    expect(
      avatar.avatar,
      isNull,
      reason: 'không có avatarUrl → không render ảnh từ mạng',
    );
    expect(
      avatar.useGenericPersonFallback,
      isTrue,
      reason: 'ô người tham gia phải rơi về hình người xám',
    );
  });

  testWidgets('camera tắt + có avatarUrl → render AvatarWithPresence với ảnh', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const ParticipantTile(
          participant: CallTileInfo(
            identity: 'u_bob',
            name: 'Bob',
            micMuted: false,
            cameraOn: false,
            avatarUrl: 'http://cdn.test/avatars/user/k/large.png',
          ),
        ),
      ),
    );

    final avatar = tester.widget<AvatarWithPresence>(
      find.byType(AvatarWithPresence),
    );
    expect(
      avatar.avatar?.mediumUrl,
      'http://cdn.test/avatars/user/k/large.png',
      reason:
          'avatarUrl từ metadata phải được đưa vào Avatar để render ảnh thật',
    );
    expect(
      avatar.seed,
      'u_bob',
      reason: 'seed = identity để màu nền fallback ổn định theo user',
    );
  });

  testWidgets('người tham gia tắt tiếng → hiện icon mic gạch đỏ cạnh tên', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const ParticipantTile(
          participant: CallTileInfo(
            identity: 'u_bob',
            name: 'Bob',
            micMuted: true,
            cameraOn: false,
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.mic_off), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);
  });

  testWidgets('đang bật tiếng → không có icon mic gạch', (tester) async {
    await tester.pumpWidget(
      wrap(
        const ParticipantTile(
          participant: CallTileInfo(
            identity: 'u_bob',
            name: 'Bob',
            micMuted: false,
            cameraOn: false,
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.mic_off), findsNothing);
  });

  testWidgets('ô của chính mình → nhãn "Bạn" thay cho tên thật', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const ParticipantTile(
          participant: CallTileInfo(
            identity: 'u_me',
            name: 'Alice',
            micMuted: false,
            cameraOn: false,
            isLocal: true,
          ),
        ),
      ),
    );

    // Nhãn góc dưới là "Bạn"; avatar là hình người xám (chưa đặt ảnh) chứ không
    // còn chữ cái đầu của tên thật.
    expect(find.text('Bạn'), findsOneWidget);
    expect(find.text('Alice'), findsNothing);
    expect(find.text('A'), findsNothing);
  });

  // Feature 023 — chống lồng vô hạn ("màn hình trong màn hình"): ô chia sẻ màn
  // hình CỦA CHÍNH MÌNH không render lại luồng mà hiện placeholder xác nhận.
  testWidgets(
    'ô chia sẻ màn hình của chính mình → hiện placeholder, không lồng',
    (tester) async {
      await tester.pumpWidget(
        wrap(
          const ParticipantTile(
            participant: CallTileInfo(
              identity: 'u_me#screen',
              name: 'Alice',
              micMuted: true,
              cameraOn: true, // có track nhưng KHÔNG được render (tránh đệ quy)
              isLocal: true,
              isScreenShare: true,
            ),
          ),
        ),
      );

      expect(find.text('Bạn đang chia sẻ màn hình này'), findsOneWidget);
    },
  );

  group('Tên gợi nhớ trong ô người tham gia', () {
    testWidgets(
      'Có tên gợi nhớ → ô hiện tên đó thay cho tên LiveKit mang theo',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            const ParticipantTile(
              participant: CallTileInfo(
                identity: 'u_bo',
                name: 'Ngô Văn Phượng',
                micMuted: false,
                cameraOn: false,
              ),
              displayNameOverride: 'Bố',
            ),
          ),
        );

        expect(find.text('Bố'), findsOneWidget);
        expect(find.text('Ngô Văn Phượng'), findsNothing);
      },
    );

    testWidgets('Không truyền tên gợi nhớ → giữ tên LiveKit mang theo', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const ParticipantTile(
            participant: CallTileInfo(
              identity: 'u_bo',
              name: 'Ngô Văn Phượng',
              micMuted: false,
              cameraOn: false,
            ),
          ),
        ),
      );

      expect(find.text('Ngô Văn Phượng'), findsOneWidget);
    });
  });
}
