/// Làm sạch tên tệp trước khi đưa vào hộp thoại lưu của hệ điều hành.
///
/// Tên tệp đính kèm do **người gửi** đặt nên có thể chứa bất cứ thứ gì. Windows
/// cấm hẳn `< > : " / \ | ? *` trong tên tệp và `file_picker` ném
/// `IllegalCharacterInFileNameException` ngay khi thấy chúng — nghĩa là một tin
/// nhắn tên `Báo cáo: quý 1.docx` sẽ không tải được chút nào. Dấu `/` còn nguy
/// hiểm hơn trên nhánh mobile: `p.join` hiểu nó là dấu ngăn thư mục và tạo ra
/// đường dẫn tới một thư mục không tồn tại.
library;

/// Ký tự Windows cấm, cộng nhóm điều khiển C0 (cấm trên mọi hệ).
final RegExp _forbiddenCharacters = RegExp(r'[<>:"/\\|?*\x00-\x1F]');

/// Tên tệp tối đa của hầu hết hệ tệp là 255 byte. Cắt sâu hơn (120) để chừa
/// chỗ cho đường dẫn thư mục — Windows giới hạn cả đường dẫn ở 260 ký tự.
const int _maxBaseNameLength = 120;

const String _fallbackName = 'tep-tai-ve';

/// Tên tệp an toàn để lưu trên mọi hệ điều hành, **giữ nguyên phần đuôi**.
String toSafeFileName(String rawName) {
  final sanitized = rawName.replaceAll(_forbiddenCharacters, '_').trim();
  // Windows cũng không cho tên kết thúc bằng dấu chấm hoặc khoảng trắng.
  final trimmed = sanitized.replaceAll(RegExp(r'[. ]+$'), '');
  if (trimmed.isEmpty) return _fallbackName;

  final extension = fileExtensionOf(trimmed);
  if (extension.isEmpty) {
    return trimmed.length <= _maxBaseNameLength
        ? trimmed
        : trimmed.substring(0, _maxBaseNameLength);
  }

  // Cắt phần thân, không cắt đuôi: mất đuôi thì hệ điều hành không biết mở
  // tệp bằng ứng dụng nào.
  final base = trimmed.substring(0, trimmed.length - extension.length - 1);
  if (base.length <= _maxBaseNameLength) return trimmed;
  return '${base.substring(0, _maxBaseNameLength)}.$extension';
}

/// Đuôi tệp (không kèm dấu chấm), rỗng nếu không có.
String fileExtensionOf(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot <= 0 || dot == fileName.length - 1) return '';
  return fileName.substring(dot + 1);
}

/// Gắn lại đuôi [expectedExtension] nếu đường dẫn người dùng vừa đặt bị thiếu.
///
/// Hộp thoại lưu của Windows **không** tự thêm đuôi (`file_picker` không set
/// `lpstrDefExt`), nên người dùng gõ đè tên mà quên đuôi là tạo ra một tệp
/// không ứng dụng nào mở được.
String withExtension(String savePath, String expectedExtension) {
  if (expectedExtension.isEmpty) return savePath;
  final current = fileExtensionOf(savePath);
  if (current.toLowerCase() == expectedExtension.toLowerCase()) return savePath;
  return '$savePath.$expectedExtension';
}
