import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/call/call_state.dart';
import 'package:chat_frontend/features/call/widgets/participant_tile.dart';
import 'package:chat_frontend/services/call_media_service.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 021 — Overlay emoji reaction bay trên ô người gửi (FR-007).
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

  testWidgets('có reaction → render đúng emoji trên ô', (tester) async {
    await tester.pumpWidget(
      wrap(
        const ParticipantTile(
          participant: bob,
          reactions: [
            FlyingReaction(id: 1, targetIdentity: 'u_bob', emoji: '👍'),
          ],
        ),
      ),
    );

    expect(find.text('👍'), findsOneWidget);
    // Không pump quá kReactionTtl để tránh timer treo trong test.
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('nhiều reaction → render nhiều emoji', (tester) async {
    await tester.pumpWidget(
      wrap(
        const ParticipantTile(
          participant: bob,
          reactions: [
            FlyingReaction(id: 1, targetIdentity: 'u_bob', emoji: '👍'),
            FlyingReaction(id: 2, targetIdentity: 'u_bob', emoji: '🎉'),
          ],
        ),
      ),
    );

    expect(find.text('👍'), findsOneWidget);
    expect(find.text('🎉'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('không có reaction → không có emoji overlay', (tester) async {
    await tester.pumpWidget(wrap(const ParticipantTile(participant: bob)));

    expect(find.text('👍'), findsNothing);
    expect(find.text('🎉'), findsNothing);
  });
}
