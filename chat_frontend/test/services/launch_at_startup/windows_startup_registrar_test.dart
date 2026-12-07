import 'dart:typed_data';

import 'package:chat_frontend/services/launch_at_startup/launch_at_startup_registrar.dart';
import 'package:flutter_test/flutter_test.dart';

const _entry = WindowsStartupRegistrar.entryName;

/// Thư mục cài theo người dùng của Inno Setup — có dấu cách ở cả tên người dùng
/// lẫn tên app, đúng ca mà đường dẫn thiếu ngoặc kép dễ vỡ.
const _currentExe =
    r'C:\Users\Nguyen Van A\AppData\Local\Programs\NovaChat\NovaChat.exe';
const _quotedCurrentExe = '"$_currentExe"';

/// Byte đầu 2 = được chạy, 3 = người dùng đã tắt trong Task Manager.
Uint8List _approval(int firstByte) => Uint8List(12)..[0] = firstByte;

/// Hai khoá HKCU\...\Run và StartupApproved\Run, giữ trong bộ nhớ.
class _InMemoryRegistry implements StartupRegistry {
  final commands = <String, String>{};
  final approvals = <String, Uint8List>{};

  @override
  String? readCommand(String entryName) => commands[entryName];

  @override
  void writeCommand(String entryName, String command) =>
      commands[entryName] = command;

  @override
  Uint8List? readApproval(String entryName) => approvals[entryName];

  @override
  void writeApproval(String entryName, Uint8List approval) =>
      approvals[entryName] = approval;

  @override
  void remove(String entryName) {
    commands.remove(entryName);
    approvals.remove(entryName);
  }
}

void main() {
  late _InMemoryRegistry registry;
  late WindowsStartupRegistrar registrar;

  setUp(() {
    registry = _InMemoryRegistry();
    registrar = WindowsStartupRegistrar(
      registry: registry,
      executablePath: _currentExe,
    );
  });

  group('Mở app — đọc trạng thái thật từ Windows', () {
    test('Chưa từng bật → báo tắt và không ghi gì vào registry', () async {
      final enabled = await registrar.reconcile(savedPreference: false);

      expect(enabled, isFalse);
      expect(registry.commands, isEmpty);
      expect(registry.approvals, isEmpty);
    });

    test(
      'Người dùng đã tắt ở Task Manager → báo tắt, KHÔNG tự bật lại dù app đang lưu là bật',
      () async {
        // given
        registry.commands[_entry] = _quotedCurrentExe;
        registry.approvals[_entry] = _approval(3);

        // when
        final enabled = await registrar.reconcile(savedPreference: true);

        // then
        expect(enabled, isFalse);
        expect(
          registry.approvals[_entry]!.first,
          3,
          reason: 'lựa chọn trong Task Manager phải được giữ nguyên',
        );
      },
    );

    test(
      'Mục do bản cũ ghi, đường dẫn chưa có ngoặc kép → trỏ lại có ngoặc kép, vẫn bật',
      () async {
        // given — launch_at_startup ghi thẳng đường dẫn, không bọc ngoặc
        registry.commands[_entry] = _currentExe;
        registry.approvals[_entry] = _approval(2);

        // when
        final enabled = await registrar.reconcile(savedPreference: true);

        // then
        expect(enabled, isTrue);
        expect(registry.commands[_entry], _quotedCurrentExe);
      },
    );

    test(
      'Mục còn trỏ tới SYNC.exe đã bị bộ cài xoá → trỏ sang exe hiện tại',
      () async {
        // given
        registry.commands[_entry] =
            r'C:\Users\Nguyen Van A\AppData\Local\Programs\NovaChat\SYNC.exe';

        // when
        final enabled = await registrar.reconcile(savedPreference: true);

        // then
        expect(
          enabled,
          isTrue,
          reason: 'không có cờ StartupApproved = chưa ai tắt',
        );
        expect(registry.commands[_entry], _quotedCurrentExe);
      },
    );

    test(
      'Mục "SYNC" của phần mềm khác → không coi là của app, không sửa',
      () async {
        // given
        const otherAppCommand =
            r'"C:\Program Files\OtherSync\othersync.exe" --tray';
        registry.commands[_entry] = otherAppCommand;

        // when
        final enabled = await registrar.reconcile(savedPreference: true);

        // then
        expect(enabled, isFalse);
        expect(registry.commands[_entry], otherAppCommand);
      },
    );
  });

  group('Người dùng bật/tắt trong Cài đặt', () {
    test(
      'Bật → ghi đường dẫn có ngoặc kép và gỡ dấu "đã tắt" của Task Manager',
      () async {
        // given — trước đó người dùng đã tắt ở Task Manager
        registry.commands[_entry] = _quotedCurrentExe;
        registry.approvals[_entry] = _approval(3);

        // when
        await registrar.setEnabled(true);

        // then
        expect(registry.commands[_entry], _quotedCurrentExe);
        expect(registry.approvals[_entry]!.first, 2);
        expect(await registrar.reconcile(savedPreference: true), isTrue);
      },
    );

    test('Tắt → xoá cả lệnh chạy lẫn cờ Task Manager', () async {
      // given
      registry.commands[_entry] = _quotedCurrentExe;
      registry.approvals[_entry] = _approval(2);

      // when
      await registrar.setEnabled(false);

      // then
      expect(registry.commands, isEmpty);
      expect(registry.approvals, isEmpty);
    });

    test('Tắt khi mục "SYNC" là của phần mềm khác → để yên mục đó', () async {
      // given
      const otherAppCommand = r'"C:\Program Files\OtherSync\othersync.exe"';
      registry.commands[_entry] = otherAppCommand;

      // when
      await registrar.setEnabled(false);

      // then
      expect(registry.commands[_entry], otherAppCommand);
    });
  });
}
