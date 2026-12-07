import 'package:chat_frontend/core/text/vietnamese_fold.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Bỏ dấu, đ→d và chuyển chữ thường', () {
    expect(foldVietnamese('Hợp Đồng Mua Bán.pdf'), 'hop dong mua ban.pdf');
  });

  test('Đủ các nguyên âm có dấu', () {
    expect(
      foldVietnamese('ẤẦẨẪẬ ỚỜỞỠỢ ỨỪỬỮỰ ÝỲỶỸỴ'),
      'aaaaa ooooo uuuuu yyyyy',
    );
  });

  test('Chuỗi ASCII giữ nguyên (chỉ hạ chữ thường)', () {
    expect(foldVietnamese('Report_2026-Q3.xlsx'), 'report_2026-q3.xlsx');
  });

  test('Chuỗi rỗng → rỗng', () {
    expect(foldVietnamese(''), '');
  });
}
