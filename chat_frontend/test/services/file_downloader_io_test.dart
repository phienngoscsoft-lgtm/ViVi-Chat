import 'package:chat_frontend/services/file_downloader_io.dart';
import 'package:flutter_test/flutter_test.dart';

/// Nút "Mở thư mục" sau khi lưu tệp trên Windows.
///
/// Hỏng hóc thật mà bộ test này chặn: lưu tệp vào chỗ có dấu cách trong
/// đường dẫn (tên tệp "… (8).zip", thư mục "OneDrive - Công ty"…) rồi bấm
/// "Mở thư mục" → Explorer mở Documents thay vì thư mục chứa tệp, vì
/// `Process.run` bọc ngoặc kép cả cụm `"/select,<đường dẫn>"`.
void main() {
  group('explorerSelectArguments', () {
    test(
      'Đường dẫn có dấu cách → "/select," đứng riêng, đường dẫn là tham số sau',
      () {
        const savedPath =
            r'C:\Users\Duc\OneDrive - Cong ty\Desktop\ViViChat-Windows-Installer (8).zip';

        final args = explorerSelectArguments(savedPath);

        expect(
          args,
          ['/select,', savedPath],
          reason:
              'Gộp chung một tham số thì bị bọc ngoặc kép cả cụm, Explorer '
              'bỏ qua lệnh chọn tệp',
        );
      },
    );

    test('Đường dẫn không dấu cách → vẫn tách hai tham số như trên', () {
      const savedPath = r'C:\Users\Duc\Desktop\ViViChat-1.0.2-10.dmg';

      expect(explorerSelectArguments(savedPath), ['/select,', savedPath]);
    });
  });
}
