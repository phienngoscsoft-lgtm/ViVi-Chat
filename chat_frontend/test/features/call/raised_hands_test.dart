import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/call/widgets/participant_tile.dart';
import 'package:chat_frontend/services/call_media_service.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 021 — Huy hiệu giơ tay ✋ trên ô participant (FR-010).
void main() {
  Widget wrap(Widget child) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(body: SizedBox(width: 200, height: 260, child: child)),
  );

  const bob = CallTileInfo(
    identity: 'u_bob',
    name: 'Bob',
    micMuted: false,
    cameraOn: false,
  );

  testWidgets('handRaised = true → hiện huy hiệu ✋', (tester) async {
    await tester.pumpWidget(
      wrap(const ParticipantTile(participant: bob, handRaised: true)),
    );

    expect(find.text('✋'), findsOneWidget);
  });

  testWidgets('handRaised = false → không có huy hiệu ✋', (tester) async {
    await tester.pumpWidget(
      wrap(const ParticipantTile(participant: bob, handRaised: false)),
    );

    expect(find.text('✋'), findsNothing);
  });
}
