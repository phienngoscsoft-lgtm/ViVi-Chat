import 'dart:ui' as ui;

import 'package:chat_frontend/features/chat/sticker/personal/sticker_crop_dialog.dart';
import 'package:chat_frontend/features/chat/sticker/personal/sticker_image_preparation.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 039 — bước cắt báo trước khi ảnh nguồn là ảnh động: sticker chỉ lấy
/// khung hình đầu nên sẽ đứng yên (spec, Edge Cases "Ảnh động").
void main() {
  const animatedNotice =
      'Đây là ảnh động. Sticker chỉ lấy khung hình đầu tiên nên sẽ không '
      'chuyển động.';

  Future<void> openCropDialog(
    WidgetTester tester, {
    required bool isAnimated,
  }) async {
    final ui.Image preview = (await tester.runAsync(
      () => createTestImage(width: 200, height: 200),
    ))!;
    addTearDown(preview.dispose);
    final source = StickerSource(preview, isAnimated: isAnimated);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showStickerCropDialog(
              context,
              source: source,
              onSubmit: (_) async => true,
            ),
            child: const Text('mở'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở'));
    await tester.pumpAndSettle();
  }

  testWidgets('Ảnh động → bước cắt báo sticker sẽ không chuyển động', (
    tester,
  ) async {
    await openCropDialog(tester, isAnimated: true);

    expect(find.text(animatedNotice), findsOneWidget);
  });

  testWidgets('Ảnh tĩnh → không hiện dòng báo ảnh động', (tester) async {
    await openCropDialog(tester, isAnimated: false);

    expect(find.text('Tạo sticker'), findsOneWidget);
    expect(find.text(animatedNotice), findsNothing);
  });
}
