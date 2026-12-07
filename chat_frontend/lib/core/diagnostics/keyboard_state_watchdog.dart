import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../utils/diag_log.dart';

/// Giữ cho bàn phím không "chết" khi trạng thái phím của framework lệch khỏi
/// trạng thái thật của hệ điều hành.
///
/// **Triệu chứng:** đang gõ bình thường thì ô soạn tin ngừng nhận ký tự, console
/// lặp
/// `A KeyDownEvent is dispatched, but the state shows that the physical key is
/// already pressed` (`hardware_keyboard.dart:516`). Hot reload không chữa được.
///
/// **Cơ chế** (xác minh trên Flutter 3.41.9, `services/hardware_keyboard.dart`):
/// `HardwareKeyboard` giữ bản đồ phím đang nhấn `_pressedKeys` và assert rằng
/// mỗi sự kiện tới phải khớp: `KeyDownEvent` chỉ hợp lệ khi phím chưa nhấn,
/// `KeyUpEvent`/`KeyRepeatEvent` chỉ hợp lệ khi phím đang nhấn **đúng logical
/// key** đã ghi. Bản đồ này lệch được vì app không phải lúc nào cũng nhận đủ
/// cặp down/up: nếu cửa sổ mất first responder trong lúc một phím đang giữ
/// (native panel, thông báo hệ thống, khay hệ thống, máy ngủ rồi thức), sự kiện
/// nhả phím về cửa sổ khác và framework kẹt phím đó ở trạng thái "đang nhấn".
///
/// Lần lệch đầu tiên đủ để giết hẳn bàn phím, chứ không chỉ hỏng một phím:
/// `KeyEventManager.handleRawKeyMessage` dispatch cả lô sự kiện trong
/// `_keyEventsSinceLastMessage` rồi mới `clear()` nó. Assert ném ở giữa vòng lặp
/// nên lệnh `clear()` bị nhảy qua → lô cũ (kèm sự kiện gây lệch) được dispatch
/// lại ở **mọi** lần gõ tiếp theo → assert nổ lại, và phím không bao giờ tới
/// được `TextField`.
///
/// **Cách chặn:** đứng trước `ServicesBinding` ở `PlatformDispatcher.onKeyData`
/// — nơi sự kiện mới chỉ được xếp hàng, chưa dispatch — và đưa `_pressedKeys`
/// về đúng trạng thái mà sự kiện sắp tới kỳ vọng. Chỉ chạm vào khi đã lệch;
/// luồng gõ bình thường đi thẳng qua.
///
/// Cài ở cả bản release: assert bị strip nên release không chết bàn phím, nhưng
/// phím kẹt vẫn làm `isShiftPressed` sai (Shift+Enter xuống dòng khi không giữ
/// Shift) — cùng một cách chữa.
class KeyboardStateWatchdog {
  const KeyboardStateWatchdog._();

  static var _installed = false;

  static void install() {
    if (_installed) return;
    _installed = true;

    final dispatcher = ui.PlatformDispatcher.instance;
    final ui.KeyDataCallback? forwardToFramework = dispatcher.onKeyData;

    dispatcher.onKeyData = (ui.KeyData data) {
      if (!_reconcile(data)) {
        // Sự kiện không thể khớp trạng thái nào hợp lệ (nhả một phím framework
        // đã coi là nhả rồi). Bỏ đi, báo engine là đã xử lý.
        return true;
      }
      return forwardToFramework?.call(data) ?? false;
    };
  }

  /// Sửa `_pressedKeys` cho khớp kỳ vọng của [data]. Trả về `false` nếu sự kiện
  /// phải bị bỏ thay vì chuyển tiếp.
  static bool _reconcile(ui.KeyData data) {
    final physicalKey = PhysicalKeyboardKey(data.physical);
    final logicalKey = LogicalKeyboardKey(data.logical);
    final recordedLogicalKey = HardwareKeyboard.instance.lookUpLayout(
      physicalKey,
    );

    if (data.type == ui.KeyEventType.down) {
      // Nhấn xuống thì phím phải đang nhả.
      if (recordedLogicalKey == null) return true;
      _releaseStuckKey(physicalKey, recordedLogicalKey, data.timeStamp);
      return true;
    }

    // Nhả / lặp thì phím phải đang nhấn, đúng logical key đã ghi.
    if (recordedLogicalKey == logicalKey) return true;

    if (recordedLogicalKey != null) {
      _releaseStuckKey(physicalKey, recordedLogicalKey, data.timeStamp);
    }

    if (data.type == ui.KeyEventType.repeat) {
      // Mất sự kiện nhấn xuống: dựng lại để phím còn tự lặp được.
      HardwareKeyboard.instance.handleKeyEvent(
        KeyDownEvent(
          physicalKey: physicalKey,
          logicalKey: logicalKey,
          character: data.character,
          timeStamp: data.timeStamp,
          synthesized: true,
        ),
      );
      return true;
    }

    return false;
  }

  static void _releaseStuckKey(
    PhysicalKeyboardKey physicalKey,
    LogicalKeyboardKey logicalKey,
    Duration timeStamp,
  ) {
    DiagLog.log(
      '[KEYBOARD] nhả phím kẹt ${logicalKey.debugName ?? logicalKey.keyId} '
      '(${physicalKey.debugName ?? physicalKey.usbHidUsage}) — '
      'thiếu sự kiện nhả từ hệ điều hành',
    );
    HardwareKeyboard.instance.handleKeyEvent(
      KeyUpEvent(
        physicalKey: physicalKey,
        logicalKey: logicalKey,
        timeStamp: timeStamp,
        synthesized: true,
      ),
    );
  }
}
