import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

import 'package:chat_frontend/features/chat/info/widgets/mute_duration_sheet.dart';

/// Wrapper widget mở dialog mute và lưu kết quả khi user xác nhận.
Widget _wrap({required bool isMuted, ValueChanged<MuteSelection?>? onResult}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('vi'),
    home: Scaffold(
      body: Builder(
        builder: (context) {
          return ElevatedButton(
            onPressed: () async {
              final r = await showMuteDurationSheet(context, isMuted: isMuted);
              onResult?.call(r);
            },
            child: const Text('Open'),
          );
        },
      ),
    ),
  );
}

void main() {
  group('mute_duration_dialog — Feature 013', () {
    testWidgets('Hiển thị title "Xác nhận" + 4 option cố định khi chưa mute', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(800, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_wrap(isMuted: false));

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Xác nhận'), findsOneWidget);
      expect(
        find.text('Bạn có chắc muốn tắt thông báo hội thoại này:'),
        findsOneWidget,
      );
      expect(find.text('Trong 1 giờ'), findsOneWidget);
      expect(find.text('Trong 4 giờ'), findsOneWidget);
      expect(find.text('Cho đến 8:00 AM'), findsOneWidget);
      expect(find.text('Cho đến khi được mở lại'), findsOneWidget);
      // FR-011: "Bỏ tắt thông báo" chỉ hiện khi đang mute.
      expect(find.text('Bỏ tắt thông báo'), findsNothing);
      // 2 nút Hủy / Đồng ý.
      expect(find.text('Hủy'), findsOneWidget);
      expect(find.text('Đồng ý'), findsOneWidget);
    });

    testWidgets(
      'Khi đang mute hiển thị thêm option "Bỏ tắt thông báo" ở cuối (FR-011)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(_wrap(isMuted: true));

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.text('Trong 1 giờ'), findsOneWidget);
        expect(find.text('Bỏ tắt thông báo'), findsOneWidget);
      },
    );

    testWidgets(
      'Chọn "Trong 1 giờ" + tap "Đồng ý" → trả durationMinutes = 60',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        int? captured;
        await tester.pumpWidget(
          _wrap(isMuted: false, onResult: (r) => captured = r?.durationMinutes),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        // Mặc định "Trong 1 giờ" đã được chọn → tap "Đồng ý" luôn.
        await tester.tap(find.text('Đồng ý'));
        await tester.pumpAndSettle();

        expect(captured, 60);
      },
    );

    testWidgets(
      'Chọn "Cho đến khi được mở lại" + tap "Đồng ý" → trả -1 (vĩnh viễn)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        int? captured;
        await tester.pumpWidget(
          _wrap(isMuted: false, onResult: (r) => captured = r?.durationMinutes),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cho đến khi được mở lại'));
        await tester.pump();
        await tester.tap(find.text('Đồng ý'));
        await tester.pumpAndSettle();

        expect(captured, -1);
      },
    );

    testWidgets(
      'Khi mute, chọn "Bỏ tắt thông báo" + "Đồng ý" → durationMinutes = null',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        MuteSelection? captured;
        await tester.pumpWidget(
          _wrap(isMuted: true, onResult: (r) => captured = r),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bỏ tắt thông báo'));
        await tester.pump();
        await tester.tap(find.text('Đồng ý'));
        await tester.pumpAndSettle();

        expect(captured, isNotNull);
        expect(captured!.durationMinutes, isNull);
      },
    );

    testWidgets('Tap "Hủy" → trả null (không apply)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      bool callbackCalled = false;
      MuteSelection? captured;
      await tester.pumpWidget(
        _wrap(
          isMuted: false,
          onResult: (r) {
            callbackCalled = true;
            captured = r;
          },
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();

      expect(callbackCalled, isTrue);
      expect(captured, isNull);
    });
  });
}
