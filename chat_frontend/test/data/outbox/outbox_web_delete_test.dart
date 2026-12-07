// Chạy trên IndexedDB thật của trình duyệt:
//   flutter test --platform chrome test/data/outbox/outbox_web_delete_test.dart
// `flutter test` thường (VM) tự bỏ qua file này.
@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:chat_frontend/data/outbox/outbox_blob_backend.dart';
import 'package:chat_frontend/data/outbox/outbox_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  const accountId = 'u_web_logout_test';
  // Xoá thật chỉ mất vài chục ms. Quá trần này nghĩa là trình duyệt đang chặn lệnh
  // xoá chờ một kết nối không bao giờ đóng — đúng lỗi làm đăng xuất đứng im.
  const hangLimit = Duration(seconds: 5);

  group('Đăng xuất trên web bỏ hàng đợi gửi tin', () {
    test('Box hàng đợi đang mở (giữa phiên đăng nhập) → xoá xong, không treo, '
        'dữ liệu mất thật', () async {
      // given — hàng đợi đang mở và đã ghi bộ đếm sequence
      final openStore = await HiveOutboxStore.open(accountId);
      await openStore.nextSequence();

      // when
      await HiveOutboxStore.deleteFromDisk(accountId).timeout(hangLimit);

      // then
      final reopened = await HiveOutboxStore.open(accountId);
      addTearDown(() => HiveOutboxStore.deleteFromDisk(accountId));
      expect(
        await reopened.nextSequence(),
        1,
        reason: 'bộ đếm bắt đầu lại từ 1 nghĩa là database cũ đã bị xoá',
      );
    });

    test(
      'Kho tệp chờ gửi đang mở → xoá xong, không treo, bytes mất thật',
      () async {
        // given
        final openBackend = await openOutboxBlobBackend(accountId);
        await openBackend.put('msg-1', Uint8List.fromList([1, 2, 3]));

        // when
        await deleteOutboxBlobBackend(accountId).timeout(hangLimit);

        // then
        final reopened = await openOutboxBlobBackend(accountId);
        addTearDown(() => deleteOutboxBlobBackend(accountId));
        expect(await reopened.get('msg-1'), isNull);
      },
    );

    test('Box chưa từng mở → xoá xong, không lỗi', () async {
      expect(Hive.isBoxOpen(HiveOutboxStore.boxNameFor(accountId)), isFalse);

      await HiveOutboxStore.deleteFromDisk(accountId).timeout(hangLimit);
    });
  });
}
