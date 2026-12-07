import 'dart:convert';
import 'dart:io';

import 'package:chat_frontend/services/downloaded_files_registry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sổ ghi "tệp đính kèm nào đã nằm sẵn trên máy này" — nguồn quyết định nút
/// 📁 trên bubble tệp có hiện hay không.
///
/// Hợp đồng quan trọng nhất: **chỉ nhớ tệp còn thật sự tồn tại**. Nhớ một
/// đường dẫn đã chết thì nút mở thư mục dẫn người dùng tới hư không.
void main() {
  /// Khoá dùng chung của bản cũ — nay chỉ còn là điểm xuất phát để di trú.
  const legacyStorageKey = 'downloaded_attachment_paths_v1';
  const accountId = 'u_me';

  /// Khoá thật sự đang được ghi: sổ thuộc về một tài khoản, không thuộc về máy.
  const storageKey = '${legacyStorageKey}_$accountId';

  late Directory tempDir;
  late File existingFile;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('downloaded_files_test');
    existingFile = File('${tempDir.path}/bao-cao.pdf');
    await existingFile.writeAsString('nội dung giả lập');
  });

  tearDown(() async {
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  /// Chờ registry nạp xong bản ghi cũ (constructor chạy bất đồng bộ).
  ///
  /// [accountId] là chủ của bản ghi — registry lưu theo từng tài khoản để máy
  /// dùng chung không lộ danh sách tệp đã tải của người trước.
  Future<DownloadedFilesRegistry> restoredRegistry({
    String accountId = 'u_me',
  }) async {
    final registry = DownloadedFilesRegistry(accountId);
    await Future<void>.delayed(Duration.zero);
    return registry;
  }

  group('Ghi nhớ và quên', () {
    test('remember → tra được đường dẫn theo attachmentId', () async {
      SharedPreferences.setMockInitialValues({});
      final registry = await restoredRegistry();

      await registry.remember(attachmentId: 'att-1', path: existingFile.path);

      expect(registry.pathOf('att-1'), existingFile.path);
    });

    test('forget → mất khỏi sổ', () async {
      SharedPreferences.setMockInitialValues({});
      final registry = await restoredRegistry();
      await registry.remember(attachmentId: 'att-1', path: existingFile.path);

      await registry.forget('att-1');

      expect(registry.pathOf('att-1'), isNull);
    });

    test('attachmentId null (tin cũ không có id) → không tra gì cả', () async {
      SharedPreferences.setMockInitialValues({});
      final registry = await restoredRegistry();

      expect(registry.pathOf(null), isNull);
    });
  });

  group('Nạp lại sau khi mở app', () {
    test('Tệp còn trên đĩa → giữ lại bản ghi', () async {
      // given — phiên trước đã lưu tệp này
      SharedPreferences.setMockInitialValues({
        storageKey: jsonEncode({'att-1': existingFile.path}),
      });

      // when
      final registry = await restoredRegistry();

      // then
      expect(registry.pathOf('att-1'), existingFile.path);
    });

    test('Tệp đã bị xoá/chuyển đi → bỏ bản ghi và dọn cả bộ nhớ bền', () async {
      // given — đường dẫn trỏ tới tệp không còn tồn tại
      final goneePath = '${tempDir.path}/da-xoa.docx';
      SharedPreferences.setMockInitialValues({
        storageKey: jsonEncode({'att-1': goneePath}),
      });

      // when
      final registry = await restoredRegistry();

      // then — cả state lẫn bản lưu trên đĩa đều sạch
      expect(registry.pathOf('att-1'), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString(storageKey)!), isEmpty);
    });

    test(
      'Sổ ghi từ bản cũ → về tay tài khoản đang đăng nhập, tài khoản khác không thấy',
      () async {
        // given — bản trước lưu chung cho cả máy, không gắn id người dùng
        SharedPreferences.setMockInitialValues({
          legacyStorageKey: jsonEncode({'att-1': existingFile.path}),
        });

        // when
        final mine = await restoredRegistry();
        final other = await restoredRegistry(accountId: 'u_nguoi_khac');

        // then
        expect(mine.pathOf('att-1'), existingFile.path);
        expect(other.pathOf('att-1'), isNull);
      },
    );

    test('Dữ liệu lưu hỏng (không phải map) → coi như sổ rỗng', () async {
      SharedPreferences.setMockInitialValues({storageKey: 'không-phải-json'});

      final registry = await restoredRegistry();

      expect(registry.state, isEmpty);
    });
  });
}
