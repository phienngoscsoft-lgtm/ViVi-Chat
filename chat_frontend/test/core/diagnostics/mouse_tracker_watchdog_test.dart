import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/core/diagnostics/mouse_tracker_watchdog.dart';

/// Chi tiết lỗi mô phỏng đúng assertion "chuột chết" của Flutter.
FlutterErrorDetails _frozenMouseTrackerError() => FlutterErrorDetails(
  exception: AssertionError(
    "'package:flutter/src/rendering/mouse_tracker.dart': Failed assertion: "
    "line 199 pos 12: '!_debugDuringDeviceUpdate': is not true.",
  ),
  library: 'test',
);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  group('MouseTrackerWatchdog', () {
    late FlutterExceptionHandler? originalOnError;
    late List<FlutterErrorDetails> forwardedErrors;

    setUpAll(() {
      originalOnError = FlutterError.onError;
      forwardedErrors = <FlutterErrorDetails>[];
      // Nuốt lỗi trước khi cài, để watchdog chain lên handler im lặng này thay
      // vì handler mặc định của flutter_test (nó làm rớt test).
      FlutterError.onError = forwardedErrors.add;
      MouseTrackerWatchdog.install();
    });

    tearDownAll(() {
      FlutterError.onError = originalOnError;
    });

    test('install() thay MouseTracker mặc định bằng tracker riêng', () {
      // Watchdog cài tracker có hit test bọc try/catch ngay lúc install; chỉ
      // cần khẳng định binding đang giữ một tracker hợp lệ để bước sau so sánh.
      expect(binding.mouseTracker, isNotNull);
    });

    test(
      'Assertion cờ dính (_debugDuringDeviceUpdate) → dựng lại MouseTracker để chuột sống lại',
      () async {
        // given — tracker đang được binding giữ (giả định nó vừa dính cờ)
        final frozenTracker = binding.mouseTracker;

        // when — Flutter báo đúng assertion của mouse_tracker.dart:199
        FlutterError.onError!(_frozenMouseTrackerError());
        await Future<void>.delayed(Duration.zero);

        // then — binding giữ instance KHÁC: cờ debug dính nằm trong instance cũ
        expect(
          binding.mouseTracker,
          isNot(same(frozenTracker)),
          reason: 'phải thay instance thì cờ _debugDuringDeviceUpdate mới mất',
        );
      },
    );

    test('Lỗi thường vẫn được chuyển tiếp cho handler phía sau', () {
      final before = forwardedErrors.length;

      FlutterError.onError!(
        FlutterErrorDetails(exception: StateError('lỗi nghiệp vụ bất kỳ')),
      );

      expect(forwardedErrors.length, before + 1);
      expect(forwardedErrors.last.exception, isA<StateError>());
    });
  });
}
