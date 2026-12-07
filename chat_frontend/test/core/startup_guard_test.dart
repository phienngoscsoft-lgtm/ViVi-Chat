import 'dart:io' as io;

import 'package:chat_frontend/core/utils/diag_log.dart';
import 'package:chat_frontend/core/utils/startup_guard.dart';
import 'package:flutter_test/flutter_test.dart';

/// [StartupGuard] tồn tại để một bước khởi tạo native đổ vỡ không nhốt người
/// dùng vĩnh viễn ở màn hình trắng. Toàn bộ giá trị của nó nằm ở hành vi **qua
/// hai lần khởi động**, thứ không thể kiểm bằng tay trên máy dev — nên phải có
/// test mô phỏng lần chạy trước bị chết giữa chừng.
void main() {
  late io.Directory tempDir;

  setUp(() {
    tempDir = io.Directory.systemTemp.createTempSync('startup_guard_test');
    DiagLog.overrideDirectoryForTesting(tempDir.path);
    StartupGuard.resetForTesting();
  });

  tearDown(() {
    DiagLog.overrideDirectoryForTesting(null);
    StartupGuard.resetForTesting();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  io.File stateFile() =>
      io.File('${tempDir.path}${io.Platform.pathSeparator}startup_state.txt');

  group('Bước chạy trót lọt', () {
    test('chạy action và không đánh dấu bước là hỏng', () async {
      var ran = false;

      final ok = await StartupGuard.run('tray', () async {
        ran = true;
      });

      expect(ok, isTrue);
      expect(ran, isTrue);
      expect(StartupGuard.knownBadSteps, isEmpty);
    });

    test(
      'kết thúc thì xoá dấu "đang chạy" để bước sau không bị đổ oan',
      () async {
        await StartupGuard.run('tray', () async {});

        // Không còn tên bước nào trong file = lần chạy này thoát sạch. Nếu tên
        // bước còn nằm lại, lần khởi động sau sẽ tưởng nhầm app đã chết giữa
        // bước đó và cấm nó vĩnh viễn.
        expect(stateFile().readAsStringSync(), isNot(contains('tray')));
      },
    );

    test('ngoại lệ Dart bị nuốt, không chặn các bước khởi động sau', () async {
      final ok = await StartupGuard.run('tray', () async {
        throw StateError('plugin lỗi');
      });

      expect(ok, isFalse);
      // Ngoại lệ Dart KHÁC đổ vỡ native: app còn sống nên bước này vẫn được thử
      // lại lần sau, không bị cấm vĩnh viễn.
      expect(StartupGuard.knownBadSteps, isEmpty);
    });
  });

  group('Lần khởi động trước chết giữa chừng', () {
    /// Mô phỏng: app ghi "đang chạy bước X" rồi tiến trình bị giết ngay lập tức,
    /// nên dấu đó không bao giờ được xoá.
    void simulateCrashDuring(String step) {
      stateFile().writeAsStringSync(step, flush: true);
      StartupGuard.resetForTesting();
    }

    test('bỏ qua đúng bước đã làm app chết', () async {
      simulateCrashDuring('windows_notifications');
      var ran = false;

      final ok = await StartupGuard.run('windows_notifications', () async {
        ran = true;
      });

      expect(ok, isFalse);
      expect(
        ran,
        isFalse,
        reason: 'chạy lại bước này là app chết tiếp — người dùng mắc kẹt',
      );
    });

    test('các bước khác vẫn chạy bình thường', () async {
      simulateCrashDuring('windows_notifications');
      var trayRan = false;

      final ok = await StartupGuard.run('tray', () async {
        trayRan = true;
      });

      expect(ok, isTrue);
      expect(trayRan, isTrue, reason: 'chỉ bước gây chết mới bị cấm');
    });

    test('nhớ qua nhiều lần khởi động tiếp theo', () async {
      simulateCrashDuring('windows_notifications');
      await StartupGuard.run('windows_notifications', () async {});

      // Lần khởi động thứ ba: dấu "đang chạy" đã sạch, nhưng danh sách bước hỏng
      // phải còn nguyên trên đĩa.
      StartupGuard.resetForTesting();
      var ran = false;
      final ok = await StartupGuard.run('windows_notifications', () async {
        ran = true;
      });

      expect(ok, isFalse);
      expect(ran, isFalse);
    });

    test('xoá file trạng thái → bước bị cấm được thử lại', () async {
      simulateCrashDuring('windows_notifications');
      await StartupGuard.run('windows_notifications', () async {});

      // Đây là đường thoát cho người dùng sau khi đã sửa máy (cập nhật driver,
      // gỡ phần mềm chặn) — đường dẫn file được in trong nhật ký chẩn đoán.
      stateFile().deleteSync();
      StartupGuard.resetForTesting();

      var ran = false;
      final ok = await StartupGuard.run('windows_notifications', () async {
        ran = true;
      });

      expect(ok, isTrue);
      expect(ran, isTrue);
    });
  });
}
