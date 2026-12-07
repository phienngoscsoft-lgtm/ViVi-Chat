import 'package:chat_frontend/services/safe_file_name.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tên tệp đính kèm do **người gửi** đặt, nên phải coi là dữ liệu không tin
/// được trước khi đưa vào hộp thoại lưu của hệ điều hành.
///
/// Hai hỏng hóc thật mà bộ test này chặn:
/// - Windows: `file_picker` ném `IllegalCharacterInFileNameException` khi tên
///   chứa `< > : " / \ | ? *` → tệp không tải được chút nào.
/// - Mobile: `p.join` hiểu `/` là dấu ngăn thư mục → ghi tệp vào một thư mục
///   không tồn tại và ném lỗi.
void main() {
  group('toSafeFileName', () {
    test('Tên hợp lệ → giữ nguyên', () {
      expect(
        toSafeFileName('298-TB_Biểu mẫu LVĐA2026_B.docx'),
        '298-TB_Biểu mẫu LVĐA2026_B.docx',
      );
    });

    test('Ký tự Windows cấm → thay bằng gạch dưới, vẫn còn đuôi', () {
      expect(toSafeFileName('Báo cáo: quý 1.docx'), 'Báo cáo_ quý 1.docx');
      expect(toSafeFileName('a/b\\c*d?e.pdf'), 'a_b_c_d_e.pdf');
    });

    test(
      'Tên kết thúc bằng dấu chấm / khoảng trắng → cắt bỏ (Windows cấm)',
      () {
        expect(toSafeFileName('ghi chú...'), 'ghi chú');
        expect(toSafeFileName('ghi chú   '), 'ghi chú');
      },
    );

    test('Tên rỗng / toàn khoảng trắng → dùng tên dự phòng', () {
      expect(toSafeFileName(''), 'tep-tai-ve');
      expect(toSafeFileName('   '), 'tep-tai-ve');
    });

    test('Tên chỉ gồm ký tự cấm → thành gạch dưới, vẫn lưu được', () {
      expect(toSafeFileName('///'), '___');
    });

    test('Tên quá dài → cắt phần thân nhưng giữ nguyên đuôi', () {
      final longName = '${'a' * 300}.xlsx';

      final safe = toSafeFileName(longName);

      expect(
        safe.endsWith('.xlsx'),
        isTrue,
        reason: 'Mất đuôi thì không mở được tệp',
      );
      expect(safe.length, lessThan(140));
    });
  });

  group('fileExtensionOf', () {
    test('Lấy đuôi cuối cùng, không kèm dấu chấm', () {
      expect(fileExtensionOf('bao.cao.v2.pdf'), 'pdf');
    });

    test('Không có đuôi → chuỗi rỗng', () {
      expect(fileExtensionOf('README'), '');
      expect(fileExtensionOf('.gitignore'), '', reason: 'Tệp ẩn không có đuôi');
      expect(fileExtensionOf('ket-thuc-bang-cham.'), '');
    });
  });

  group('withExtension', () {
    test('Người dùng gõ đè tên mà quên đuôi → gắn lại', () {
      expect(
        withExtension(r'C:\Users\a\bao cao', 'docx'),
        r'C:\Users\a\bao cao.docx',
      );
    });

    test('Đã đúng đuôi (kể cả khác hoa thường) → giữ nguyên', () {
      expect(withExtension(r'C:\a\b.docx', 'docx'), r'C:\a\b.docx');
      expect(withExtension(r'C:\a\b.DOCX', 'docx'), r'C:\a\b.DOCX');
    });

    test('Tệp gốc vốn không có đuôi → không bịa ra đuôi', () {
      expect(withExtension(r'C:\a\README', ''), r'C:\a\README');
    });
  });
}
