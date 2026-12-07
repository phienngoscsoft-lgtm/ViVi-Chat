import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/core/widgets/safe_hover_region.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Dựng một [SafeHoverRegion] cỡ 100x100 giữa màn hình.
Future<void> pumpRegion(
  WidgetTester tester, {
  required ValueChanged<bool> onHoverChanged,
  bool enabled = true,
}) {
  return tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Center(
        child: SafeHoverRegion(
          enabled: enabled,
          onHoverChanged: onHoverChanged,
          child: const SizedBox(width: 100, height: 100),
        ),
      ),
    ),
  );
}

/// Phát sự kiện chuột **đồng bộ**, không pump: dùng để quan sát xem callback có
/// chạy ngay trong lúc framework đang xử lý sự kiện hay không.
void sendHoverSync(WidgetTester tester, Offset position) {
  tester.binding.handlePointerEvent(
    PointerHoverEvent(position: position, kind: PointerDeviceKind.mouse),
  );
}

void main() {
  group('SafeHoverRegion', () {
    testWidgets(
      'Callback KHÔNG chạy trong lúc xử lý sự kiện chuột, chạy ngay sau đó',
      (tester) async {
        final calls = <bool>[];
        await pumpRegion(tester, onHoverChanged: calls.add);

        // when — con trỏ vào vùng, chưa nhường quyền cho microtask queue
        sendHoverSync(tester, tester.getCenter(find.byType(SizedBox)));

        // then — callback chưa chạy: nếu chạy ở đây tức là nó nằm trong pha
        // device-update của MouseTracker, đúng chỗ gây đóng băng.
        expect(
          calls,
          isEmpty,
          reason: 'callback hover phải được hoãn ra ngoài pha device-update',
        );

        await tester.pump();
        expect(calls, [true]);
      },
    );

    testWidgets(
      'Ngoại lệ từ callback được báo qua FlutterError, không thoát ra',
      (tester) async {
        var hoverCalls = 0;
        await pumpRegion(
          tester,
          onHoverChanged: (_) {
            hoverCalls++;
            if (hoverCalls == 1) {
              throw StateError('lỗi trong callback hover');
            }
          },
        );

        final center = tester.getCenter(find.byType(SizedBox));
        sendHoverSync(tester, center);
        await tester.pump();

        expect(tester.takeException(), isA<StateError>());

        // Sự kiện chuột SAU ĐÓ vẫn phải tới được callback — đây là điểm cốt
        // lõi: pha device-update không bị bỏ dở nên chuột không chết cứng.
        sendHoverSync(tester, const Offset(5, 5)); // rời vùng
        await tester.pump();
        sendHoverSync(tester, center); // vào lại
        await tester.pump();

        expect(hoverCalls, 3);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Vào rồi ra ngay trong cùng một nhịp → không phát cờ nào', (
      tester,
    ) async {
      final calls = <bool>[];
      await pumpRegion(tester, onHoverChanged: calls.add);
      final center = tester.getCenter(find.byType(SizedBox));

      // when — vào rồi ra trước khi microtask kịp chạy
      sendHoverSync(tester, center);
      sendHoverSync(tester, const Offset(5, 5));
      await tester.pump();

      // then — trạng thái cuối trùng trạng thái đã phát (false) → im lặng,
      // không có cặp true/false nhấp nháy làm overlay loé lên rồi tắt.
      expect(calls, isEmpty);
    });

    testWidgets('Tắt enabled khi con trỏ đang trong vùng → phát false đóng cờ', (
      tester,
    ) async {
      final calls = <bool>[];
      await pumpRegion(tester, onHoverChanged: calls.add);
      sendHoverSync(tester, tester.getCenter(find.byType(SizedBox)));
      await tester.pump();
      expect(calls, [true]);

      // when — vùng bị tắt (vd tin nhắn chuyển sang trạng thái không tương tác)
      await pumpRegion(tester, onHoverChanged: calls.add, enabled: false);
      await tester.pump();

      // then — chỗ dùng không bị giữ cờ hover treo mãi
      expect(calls, [true, false]);
    });
  });
}
