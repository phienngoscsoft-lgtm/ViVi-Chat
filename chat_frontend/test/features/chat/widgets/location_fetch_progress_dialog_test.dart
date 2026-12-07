import 'dart:async';

import 'package:chat_frontend/features/chat/widgets/location_fetch_progress_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

void main() {
  late BuildContext hostContext;

  Future<void> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Builder(
          builder: (context) {
            hostContext = context;
            return const Scaffold();
          },
        ),
      ),
    );
  }

  testWidgets('Đang chờ vị trí → hiện vòng quay và chữ "Đang lấy vị trí"', (
    tester,
  ) async {
    await pumpHost(tester);
    final pendingPosition = Completer<String>();

    unawaited(showLocationFetchProgress(hostContext, pendingPosition.future));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Đang lấy vị trí hiện tại…'), findsOneWidget);
  });

  testWidgets('Lấy được vị trí → đóng hộp thoại và trả kết quả', (
    tester,
  ) async {
    await pumpHost(tester);
    final pendingPosition = Completer<String>();

    final result = showLocationFetchProgress(
      hostContext,
      pendingPosition.future,
    );
    await tester.pump();
    pendingPosition.complete('21.02,105.83');
    await tester.pumpAndSettle();

    expect(await result, '21.02,105.83');
    expect(find.text('Đang lấy vị trí hiện tại…'), findsNothing);
  });

  testWidgets('Bấm Huỷ → trả null, kết quả về sau bị bỏ qua', (tester) async {
    await pumpHost(tester);
    final pendingPosition = Completer<String>();

    final result = showLocationFetchProgress(
      hostContext,
      pendingPosition.future,
    );
    await tester.pump();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();

    expect(await result, isNull);
    pendingPosition.complete('21.02,105.83');
    await tester.pumpAndSettle();
    expect(
      find.byType(Scaffold),
      findsOneWidget,
      reason: 'màn nền không bị pop',
    );
  });

  testWidgets('Lấy vị trí lỗi → đóng hộp thoại và ném lại lỗi', (tester) async {
    await pumpHost(tester);
    final pendingPosition = Completer<String>();

    final result = showLocationFetchProgress(
      hostContext,
      pendingPosition.future,
    );
    // Gắn kỳ vọng trước khi lỗi xảy ra, tránh lỗi "unhandled" trong zone test.
    final expectation = expectLater(result, throwsA(isA<TimeoutException>()));
    await tester.pump();
    pendingPosition.completeError(TimeoutException('gps'));
    await tester.pumpAndSettle();

    await expectation;
    expect(find.text('Đang lấy vị trí hiện tại…'), findsNothing);
  });
}
