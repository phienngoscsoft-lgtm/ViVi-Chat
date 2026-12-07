import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

/// Bản debug — phát hiện "chuột chết" của Flutter, in đúng nghi phạm và dựng
/// lại `MouseTracker` để app dùng tiếp được thay vì phải hot restart.
///
/// **Triệu chứng:** app vẫn vẽ frame nhưng không click, không hover, không kéo
/// được; console lặp vô hạn
/// `mouse_tracker.dart:199 '!_debugDuringDeviceUpdate': is not true`.
///
/// **Cơ chế** (xác minh trên Flutter 3.41.9,
/// `rendering/mouse_tracker.dart` `_deviceUpdatePhase`): pha cập nhật thiết bị
/// bật cờ debug `_debugDuringDeviceUpdate` **trước** khi chạy task và chỉ tắt
/// **sau** khi task trả về. Một ngoại lệ bất kỳ thoát ra khỏi task sẽ nhảy qua
/// chỗ tắt cờ → cờ dính `true` vĩnh viễn trên chính instance `MouseTracker` đó.
/// Từ lần đó trở đi `RendererBinding.dispatchEvent` ném ngay ở dòng 199, tức
/// **trước** khi sự kiện tới được widget → mọi thao tác chuột chết.
///
/// Ngoại lệ gốc có thể đến từ hai nguồn, và loại thứ hai thì
/// `SafeHoverRegion` không đỡ được:
///
/// 1. Callback `onEnter` / `onExit` của một `MouseRegion` (của app hoặc của
///    framework: `Tooltip`, `InkWell`, `Scrollbar`…).
/// 2. **Hit test chạy bên trong pha đó.** `updateAllDevices()` chạy ở post-frame
///    và hit test lại vị trí con trỏ; một `RenderBox` ném khi hit test (chưa
///    layout, `debugNeedsLayout`, transform suy biến…) cũng làm dính cờ.
///
/// Vì cờ nằm trong binding chứ không trong cây widget, **hot reload không chữa
/// được**. Nhưng `RendererBinding.initMouseTracker()` thay hẳn instance
/// `MouseTracker` — cờ dính biến mất cùng instance cũ. Đó là cách hồi sinh ở
/// đây: chuột sống lại tại chỗ, giữ nguyên trạng thái app đang dựng để còn kiểm
/// thử tiếp.
///
/// Chỉ hoạt động ở bản debug. Bản release strip assert nên không bao giờ dính.
class MouseTrackerWatchdog {
  const MouseTrackerWatchdog._();

  /// Dấu hiệu nhận biết assertion cờ dính trong thông điệp ngoại lệ.
  static const _frozenMarker = '_debugDuringDeviceUpdate';

  /// Trần số lần dựng lại tracker. Nếu ngoại lệ gốc lặp lại mỗi frame (thường
  /// là hit test hỏng) thì hồi sinh chỉ đẻ ra vòng lặp — dừng lại và báo người
  /// dùng hot restart còn hơn ngập log.
  static const _maxRecoveries = 5;

  static var _installed = false;

  static void install() {
    if (!kDebugMode || _installed) return;
    _installed = true;

    _installGuardedHitTest();
    _installErrorInterceptor();
  }

  /// Thay `MouseTracker` mặc định bằng bản có hit test bọc `try/catch`.
  ///
  /// Đây là nguồn ngoại lệ số 2 ở trên và là nguồn duy nhất không chặn được ở
  /// tầng widget: hit test chạy **bên trong** pha device-update, nên một
  /// `RenderBox` ném ở đó làm dính cờ dù mọi callback hover của app đều sạch.
  /// Nuốt ngoại lệ ở đây chỉ mất kết quả hover của một lần đo (con trỏ coi như
  /// không nằm trên annotation nào), đổi lại chuột không chết.
  static void _installGuardedHitTest() {
    final binding = RendererBinding.instance;
    // ignore: invalid_use_of_visible_for_testing_member
    binding.initMouseTracker(
      MouseTracker((Offset position, int viewId) {
        final result = HitTestResult();
        try {
          binding.hitTestInView(result, position, viewId);
        } catch (error, stack) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stack,
              library: 'app-chat',
              context: ErrorDescription(
                'trong hit test của MouseTracker (đã chặn để chuột không chết)',
              ),
            ),
          );
        }
        return result;
      }),
    );
  }

  static void _installErrorInterceptor() {
    final chainedOnError = FlutterError.onError;
    // Ngoại lệ ngay TRƯỚC assertion đầu tiên chính là nghi phạm số một; ngoại lệ
    // đầu phiên giữ thêm để đối chiếu khi nghi phạm trông vô can.
    FlutterErrorDetails? firstError;
    FlutterErrorDetails? previousError;
    var frozenCount = 0;
    var recoveries = 0;
    var recoveryScheduled = false;

    FlutterError.onError = (details) {
      final isFrozen = details.exception.toString().contains(_frozenMarker);

      if (!isFrozen) {
        firstError ??= details;
        previousError = details;
        chainedOnError?.call(details);
        return;
      }

      frozenCount++;
      // Loạt assertion sau lần đầu chỉ là dư chấn của cùng một cờ dính — nuốt
      // để nghi phạm không bị đẩy khỏi màn hình.
      if (frozenCount > 1) return;

      _reportSuspects(
        suspect: previousError,
        firstError: firstError,
        assertionDetails: details,
      );
      chainedOnError?.call(details);

      if (recoveries >= _maxRecoveries) {
        debugPrint(
          '[MouseTrackerWatchdog] Đã dựng lại MouseTracker $_maxRecoveries lần '
          'mà vẫn hỏng → ngoại lệ gốc lặp lại mỗi frame. Hãy hot restart (R) và '
          'sửa ngoại lệ ở trên.',
        );
        return;
      }
      if (recoveryScheduled) return;
      recoveryScheduled = true;

      // Dựng lại ở microtask, không dựng ngay giữa stack đang xử lý sự kiện —
      // instance cũ vẫn đang nằm trên stack đó.
      scheduleMicrotask(() {
        recoveryScheduled = false;
        frozenCount = 0;
        previousError = null;
        recoveries++;
        // Tracker mới cũng phải là bản có hit test bọc — cờ dính nằm trong
        // instance cũ, vứt instance đi là chuột sống lại.
        _installGuardedHitTest();
        debugPrint(
          '[MouseTrackerWatchdog] Đã dựng lại MouseTracker (lần $recoveries) — '
          'chuột dùng lại được. Ngoại lệ gốc ở trên vẫn cần sửa.',
        );
      });
    };
  }

  static void _reportSuspects({
    required FlutterErrorDetails? suspect,
    required FlutterErrorDetails? firstError,
    required FlutterErrorDetails assertionDetails,
  }) {
    debugPrint(
      '╔═══ CHUỘT ĐÃ CHẾT (mouse_tracker.dart:199) ═══\n'
      '║ Cờ _debugDuringDeviceUpdate dính true → mọi sự kiện chuột bị chặn.\n'
      '║ Assertion này chỉ là hậu quả; nguyên nhân là ngoại lệ NGAY TRƯỚC nó.\n'
      '╚══════════════════════════════════════════════',
    );

    if (suspect == null) {
      debugPrint(
        '[MouseTrackerWatchdog] Không có ngoại lệ nào trước assertion → nguyên '
        'nhân nằm ngay trong pha device-update (hit test ném, hoặc onEnter/'
        'onExit gây device-update lồng nhau). Xem stack trace của assertion.',
      );
      return;
    }

    debugPrint('[MouseTrackerWatchdog] ↓ NGHI PHẠM (ngoại lệ ngay trước):');
    FlutterError.dumpErrorToConsole(suspect, forceReport: true);

    if (firstError != null && firstError != suspect) {
      debugPrint(
        '[MouseTrackerWatchdog] ↓ Ngoại lệ đầu phiên (đối chiếu nếu nghi phạm '
        'trông vô can):',
      );
      FlutterError.dumpErrorToConsole(firstError, forceReport: true);
    }
  }
}
