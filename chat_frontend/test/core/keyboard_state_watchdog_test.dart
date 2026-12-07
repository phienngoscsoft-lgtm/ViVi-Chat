import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/core/diagnostics/keyboard_state_watchdog.dart';

/// Bàn phím chết khi `_pressedKeys` của `HardwareKeyboard` lệch khỏi trạng thái
/// thật (mất sự kiện nhả phím lúc cửa sổ mất focus). Các test dưới đây dựng
/// đúng thế lệch đó rồi kiểm tra watchdog gỡ được, tức sự kiện tiếp theo
/// dispatch mà không ném assert.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const enterPhysical = PhysicalKeyboardKey.enter;
  const enterLogical = LogicalKeyboardKey.enter;

  late ui.KeyDataCallback handleKeyData;

  setUpAll(() {
    KeyboardStateWatchdog.install();
    handleKeyData = ui.PlatformDispatcher.instance.onKeyData!;
  });

  tearDown(() {
    // Trả bàn phím về trạng thái sạch cho test sau — `clearState()` không dùng
    // được vì nó gỡ luôn handler của ServicesBinding.
    for (final physicalKey in HardwareKeyboard.instance.physicalKeysPressed) {
      HardwareKeyboard.instance.handleKeyEvent(
        KeyUpEvent(
          physicalKey: physicalKey,
          logicalKey: HardwareKeyboard.instance.lookUpLayout(physicalKey)!,
          timeStamp: Duration.zero,
          synthesized: true,
        ),
      );
    }
  });

  ui.KeyData keyData(ui.KeyEventType type, {String? character}) => ui.KeyData(
    timeStamp: const Duration(seconds: 1),
    type: type,
    physical: enterPhysical.usbHidUsage,
    logical: enterLogical.keyId,
    character: character,
    synthesized: false,
    deviceType: ui.KeyEventDeviceType.keyboard,
  );

  void pressEnter() {
    HardwareKeyboard.instance.handleKeyEvent(
      const KeyDownEvent(
        physicalKey: enterPhysical,
        logicalKey: enterLogical,
        timeStamp: Duration.zero,
      ),
    );
  }

  group('Phím kẹt ở trạng thái đang nhấn', () {
    test(
      'Nhấn xuống lần nữa → nhả phím kẹt trước, sự kiện được chuyển tiếp',
      () {
        // given — framework tưởng Enter vẫn đang giữ (đã mất sự kiện nhả)
        pressEnter();
        expect(
          HardwareKeyboard.instance.physicalKeysPressed,
          contains(enterPhysical),
        );

        // when — engine gửi tiếp một lần nhấn xuống
        handleKeyData(keyData(ui.KeyEventType.down, character: '\n'));

        // then — phím kẹt đã được nhả nên lần nhấn này dispatch hợp lệ
        expect(
          HardwareKeyboard.instance.physicalKeysPressed,
          isNot(contains(enterPhysical)),
          reason:
              'watchdog phải nhả phím kẹt trước khi KeyDownEvent được dispatch',
        );
        expect(
          () => HardwareKeyboard.instance.handleKeyEvent(
            const KeyDownEvent(
              physicalKey: enterPhysical,
              logicalKey: enterLogical,
              timeStamp: Duration.zero,
            ),
          ),
          returnsNormally,
        );
      },
    );
  });

  group('Phím kẹt ở trạng thái đã nhả', () {
    test('Nhả phím mà framework tin là đã nhả → bỏ sự kiện, không ném', () {
      // given — không phím nào đang nhấn

      // when / then — sự kiện nhả bị nuốt và báo engine là đã xử lý
      expect(handleKeyData(keyData(ui.KeyEventType.up)), isTrue);
      expect(HardwareKeyboard.instance.physicalKeysPressed, isEmpty);
    });

    test('Lặp phím mà framework tin là đã nhả → dựng lại lần nhấn xuống', () {
      // when
      handleKeyData(keyData(ui.KeyEventType.repeat, character: '\n'));

      // then — phím trở lại trạng thái đang nhấn nên KeyRepeatEvent hợp lệ
      expect(
        HardwareKeyboard.instance.physicalKeysPressed,
        contains(enterPhysical),
      );
      expect(
        () => HardwareKeyboard.instance.handleKeyEvent(
          const KeyRepeatEvent(
            physicalKey: enterPhysical,
            logicalKey: enterLogical,
            timeStamp: Duration.zero,
          ),
        ),
        returnsNormally,
      );
    });
  });

  group('Luồng gõ bình thường', () {
    test('Nhấn rồi nhả đúng thứ tự → watchdog không đụng vào trạng thái', () {
      // given — phím đang nhấn đúng logical key
      pressEnter();

      // when — engine gửi sự kiện nhả khớp trạng thái
      handleKeyData(keyData(ui.KeyEventType.up));

      // then — watchdog không tự nhả trước, phím vẫn do luồng chuẩn xử lý
      expect(
        HardwareKeyboard.instance.physicalKeysPressed,
        contains(enterPhysical),
        reason: 'sự kiện nhả chỉ được xếp hàng, chưa dispatch ở bước này',
      );
    });
  });
}
