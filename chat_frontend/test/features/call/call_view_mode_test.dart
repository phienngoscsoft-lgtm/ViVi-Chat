import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/call/widgets/participant_tile.dart';
import 'package:chat_frontend/services/call_media_service.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 021 — Làm nổi bật ô người đang nói bằng viền sáng (FR-013). Việc
/// chuyển chế độ lưới/người nói được kiểm ở call_controller_test (state), đây
/// kiểm phần render viền speaking của tile.
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: SizedBox(width: 200, height: 260, child: child)),
  );

  bool hasBorder(WidgetTester tester) {
    return tester.widgetList<Container>(find.byType(Container)).any((c) {
      final decoration = c.decoration;
      return decoration is BoxDecoration && decoration.border != null;
    });
  }

  testWidgets('isSpeaking = true → ô có viền sáng', (tester) async {
    await tester.pumpWidget(
      wrap(
        const ParticipantTile(
          participant: CallTileInfo(
            identity: 'u_bob',
            name: 'Bob',
            micMuted: false,
            cameraOn: false,
            isSpeaking: true,
          ),
        ),
      ),
    );

    expect(hasBorder(tester), isTrue);
  });

  testWidgets('isSpeaking = false → ô không có viền', (tester) async {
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

    expect(hasBorder(tester), isFalse);
  });
}
