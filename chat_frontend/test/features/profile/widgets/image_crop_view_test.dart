import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:chat_frontend/features/profile/widgets/image_crop_view.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ảnh thử: nửa trái đỏ, nửa phải xanh dương.
Future<ui.Image> _halfRedHalfBlue(int width, int height) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width / 2, height.toDouble()),
    Paint()..color = const Color(0xFFFF0000),
  );
  canvas.drawRect(
    Rect.fromLTWH(width / 2, 0, width / 2, height.toDouble()),
    Paint()..color = const Color(0xFF0000FF),
  );
  return recorder.endRecording().toImage(width, height);
}

Future<Color> _pixelAt(Uint8List png, int x, int y) async {
  final decoded = await decodeImageFromList(png);
  final rgba = (await decoded.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final offset = (y * decoded.width + x) * 4;
  return Color.fromARGB(
    rgba.getUint8(offset + 3),
    rgba.getUint8(offset),
    rgba.getUint8(offset + 1),
    rgba.getUint8(offset + 2),
  );
}

void main() {
  group(
    'renderCroppedImage — dựng lại đúng vùng người dùng thấy trong khung cắt',
    () {
      testWidgets(
        'Ảnh bìa 3:1, không zoom không kéo → xuất đúng 1500×500, giữ nguyên bố cục trái/phải',
        (tester) async {
          await tester.runAsync(() async {
            // given — ảnh đúng 3:1 khớp khung cắt 300×100
            final source = await _halfRedHalfBlue(600, 200);
            const selection = CropSelection(
              zoom: 1,
              offset: Offset.zero,
              viewport: Size(300, 100),
            );

            // when
            final png = await renderCroppedImage(
              source,
              selection,
              const Size(1500, 500),
            );

            // then
            final decoded = await decodeImageFromList(png);
            expect(decoded.width, 1500);
            expect(decoded.height, 500);
            expect((await _pixelAt(png, 100, 250)).r, greaterThan(0.9));
            expect((await _pixelAt(png, 1400, 250)).b, greaterThan(0.9));
          });
        },
      );

      testWidgets(
        'Kéo ảnh sang trái hết nửa khung → vùng cắt chỉ còn nửa xanh bên phải',
        (tester) async {
          await tester.runAsync(() async {
            // given — zoom 2 → ảnh 600×200 vẽ đúng 600×200 trong khung 300×100,
            // căn giữa lệch -150; kéo thêm -150 → khung bắt đầu từ giữa ảnh.
            final source = await _halfRedHalfBlue(600, 200);
            const selection = CropSelection(
              zoom: 2,
              offset: Offset(-150, 0),
              viewport: Size(300, 100),
            );

            // when
            final png = await renderCroppedImage(
              source,
              selection,
              const Size(300, 100),
            );

            // then — zoom 2 + kéo -150 → khung phủ x ∈ [300, 600] của ảnh gốc
            expect((await _pixelAt(png, 10, 50)).b, greaterThan(0.9));
            expect((await _pixelAt(png, 290, 50)).b, greaterThan(0.9));
          });
        },
      );
    },
  );

  group('ImageCropView — khung cắt theo tỉ lệ và chỗ trống', () {
    Future<CropSelection?> confirmCrop(
      WidgetTester tester, {
      required double aspectRatio,
      required double maxViewportWidth,
      required CropMask mask,
      required double dialogWidth,
    }) async {
      final image = (await tester.runAsync(() => _halfRedHalfBlue(600, 200)))!;
      CropSelection? confirmed;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: dialogWidth,
                child: ImageCropView(
                  title: 'Cắt ảnh',
                  image: image,
                  busy: false,
                  onBack: () {},
                  onClose: () {},
                  onConfirm: (selection) async => confirmed = selection,
                  aspectRatio: aspectRatio,
                  maxViewportWidth: maxViewportWidth,
                  mask: mask,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Cập nhật'));
      await tester.pump();
      return confirmed;
    }

    testWidgets('Avatar trong hộp thoại 480px → khung vuông đúng 320×320', (
      tester,
    ) async {
      final selection = await confirmCrop(
        tester,
        aspectRatio: 1,
        maxViewportWidth: 320,
        mask: CropMask.circle,
        dialogWidth: 480,
      );

      expect(selection?.viewport, const Size(320, 320));
      expect(selection?.zoom, 1);
    });

    testWidgets(
      'Ảnh bìa trong hộp thoại hẹp 343px (điện thoại) → khung co lại 311×103.7, vẫn đúng 3:1',
      (tester) async {
        final selection = await confirmCrop(
          tester,
          aspectRatio: 3,
          maxViewportWidth: 448,
          mask: CropMask.rectangle,
          dialogWidth: 343,
        );

        expect(selection?.viewport.width, 311);
        expect(
          selection!.viewport.width / selection.viewport.height,
          closeTo(3, 0.001),
        );
      },
    );
  });
}
