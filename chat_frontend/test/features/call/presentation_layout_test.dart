import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/call/widgets/participant_tile.dart';
import 'package:chat_frontend/services/call_media_service.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 023 — Render ô luồng chia sẻ màn hình ở bố cục trình bày: nhãn
/// "Màn hình", icon chia sẻ, và KHÔNG hiện icon tắt tiếng (FR-005).
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: SizedBox(width: 320, height: 200, child: child)),
  );

  testWidgets(
    'ô chia sẻ của người khác → nhãn "Màn hình · <tên>" + icon share',
    (tester) async {
      await tester.pumpWidget(
        wrap(
          const ParticipantTile(
            participant: CallTileInfo(
              identity: 'u_bob#screen',
              name: 'Bob',
              micMuted: true,
              cameraOn: false,
              isScreenShare: true,
            ),
          ),
        ),
      );

      expect(find.text('Màn hình · Bob'), findsOneWidget);
      expect(find.byIcon(Icons.screen_share), findsOneWidget);
      // Ô chia sẻ KHÔNG hiển thị icon tắt tiếng dù micMuted=true.
      expect(find.byIcon(Icons.mic_off), findsNothing);
    },
  );

  testWidgets('ô chia sẻ của chính mình → nhãn "Màn hình của bạn"', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const ParticipantTile(
          participant: CallTileInfo(
            identity: 'u_me#screen',
            name: 'Tôi',
            micMuted: true,
            cameraOn: false,
            isScreenShare: true,
            isLocal: true,
          ),
        ),
      ),
    );

    expect(find.text('Màn hình của bạn'), findsOneWidget);
  });

  testWidgets('ô camera thường (không chia sẻ) → vẫn hiện icon tắt tiếng', (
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
    expect(find.byIcon(Icons.screen_share), findsNothing);
  });
}
