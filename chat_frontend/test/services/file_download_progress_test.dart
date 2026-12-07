import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/services/file_download_progress.dart';

void main() {
  group('FileDownloadProgress', () {
    test('Biết tổng dung lượng → fraction là tỉ lệ đã nhận', () {
      const progress = FileDownloadProgress(
        receivedBytes: 512,
        totalBytes: 2048,
      );

      expect(progress.fraction, 0.25);
    });

    test('Máy chủ không gửi Content-Length → fraction null', () {
      const progress = FileDownloadProgress(receivedBytes: 512);

      expect(progress.fraction, isNull);
    });

    test('Nhận nhiều hơn tổng báo trước → fraction không vượt quá 1', () {
      const progress = FileDownloadProgress(
        receivedBytes: 3000,
        totalBytes: 2048,
      );

      expect(progress.fraction, 1.0);
    });
  });

  group('DownloadCancelToken', () {
    test('Huỷ → chạy mọi listener đã đăng ký và bật cờ isCancelled', () {
      final token = DownloadCancelToken();
      var stopped = 0;
      token.onCancel(() => stopped++);
      token.onCancel(() => stopped++);

      token.cancel();

      expect(token.isCancelled, isTrue);
      expect(stopped, 2);
    });

    test('Đăng ký sau khi đã huỷ → chạy ngay, không bị bỏ sót', () {
      final token = DownloadCancelToken()..cancel();
      var stopped = false;

      token.onCancel(() => stopped = true);

      expect(stopped, isTrue);
    });

    test('Huỷ hai lần → listener chỉ chạy một lần', () {
      final token = DownloadCancelToken();
      var stopped = 0;
      token.onCancel(() => stopped++);

      token
        ..cancel()
        ..cancel();

      expect(stopped, 1);
    });
  });
}
