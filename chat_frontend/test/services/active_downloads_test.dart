import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/services/active_downloads.dart';
import 'package:chat_frontend/services/file_download_progress.dart';

void main() {
  tearDown(ActiveDownloads.instance.clearForTest);

  group('ActiveDownloads', () {
    test('Bắt đầu tải → tra được theo khoá và báo cho người nghe', () {
      var notified = 0;
      ActiveDownloads.instance.addListener(() => notified++);

      final task = ActiveDownloads.instance.start(
        key: 'att1',
        fileName: 'a.zip',
        onCancel: () {},
      );

      expect(ActiveDownloads.instance.of('att1'), same(task));
      expect(notified, 1);
      ActiveDownloads.instance.removeListener(() => notified++);
    });

    test('Kết thúc → gỡ khỏi sổ', () {
      final task = ActiveDownloads.instance.start(
        key: 'att1',
        fileName: 'a.zip',
        onCancel: () {},
      );

      ActiveDownloads.instance.finish(task);

      expect(ActiveDownloads.instance.of('att1'), isNull);
      expect(ActiveDownloads.instance.isEmpty, isTrue);
    });

    test('Tải lại khi lượt cũ chưa xong → lượt mới thay chỗ lượt cũ', () {
      final first = ActiveDownloads.instance.start(
        key: 'att1',
        fileName: 'a.zip',
        onCancel: () {},
      );
      final second = ActiveDownloads.instance.start(
        key: 'att1',
        fileName: 'a.zip',
        onCancel: () {},
      );

      expect(ActiveDownloads.instance.of('att1'), same(second));

      // Lượt cũ kết thúc muộn không được cuốn theo lượt mới.
      ActiveDownloads.instance.finish(first);
      expect(ActiveDownloads.instance.of('att1'), same(second));
    });

    test('Cập nhật tiến trình → người nghe của chính lượt đó nhận được', () {
      final task = ActiveDownloads.instance.start(
        key: 'att1',
        fileName: 'a.zip',
        onCancel: () {},
      );
      final seen = <int>[];
      task.progress.addListener(
        () => seen.add(task.progress.value.receivedBytes),
      );

      task.update(
        const FileDownloadProgress(receivedBytes: 100, totalBytes: 400),
      );

      expect(seen, [100]);
      expect(task.progress.value.fraction, 0.25);
    });

    test('Huỷ → gọi đúng callback dừng lượt tải', () {
      var cancelled = false;
      final task = ActiveDownloads.instance.start(
        key: 'att1',
        fileName: 'a.zip',
        onCancel: () => cancelled = true,
      );

      task.cancel();

      expect(cancelled, isTrue);
    });
  });
}
