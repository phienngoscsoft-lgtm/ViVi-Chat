import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/widgets/text_viewer.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 021 — Các hàm thuần của TextViewer (không cần mạng): suy loại hiển
/// thị, tô JSON, parse CSV.
void main() {
  Attachment att({required String mime, String? name}) => Attachment(
    url: 'https://example/file',
    mime: mime,
    size: 100,
    name: name,
  );

  group('resolveTextViewKind — chọn cách hiển thị', () {
    test('Đuôi .json (hoặc mime application/json) → json', () {
      expect(
        resolveTextViewKind(att(mime: 'text/plain', name: 'a.json')),
        TextViewKind.json,
      );
      expect(
        resolveTextViewKind(att(mime: 'application/json', name: 'khong-duoi')),
        TextViewKind.json,
      );
    });

    test('Đuôi .csv/.tsv (hoặc mime text/csv) → csv', () {
      expect(
        resolveTextViewKind(
          att(mime: 'application/octet-stream', name: 'd.csv'),
        ),
        TextViewKind.csv,
      );
      expect(
        resolveTextViewKind(att(mime: 'text/plain', name: 'd.tsv')),
        TextViewKind.csv,
      );
    });

    test('txt/md/log/xml... → plain', () {
      for (final name in ['a.txt', 'b.md', 'c.log', 'd.xml']) {
        expect(
          resolveTextViewKind(att(mime: 'text/plain', name: name)),
          TextViewKind.plain,
          reason: '$name phải là plain',
        );
      }
    });
  });

  group('prettyJsonOrRaw — tô thụt lề JSON', () {
    test('JSON hợp lệ → thụt lề 2 space', () {
      expect(
        prettyJsonOrRaw('{"a":1,"b":[2,3]}'),
        '{\n  "a": 1,\n  "b": [\n    2,\n    3\n  ]\n}',
      );
    });

    test('JSON hỏng → trả nguyên văn bản thô (không ném lỗi)', () {
      expect(prettyJsonOrRaw('khong phai json {'), 'khong phai json {');
    });
  });

  group('parseDelimitedText — parse CSV', () {
    test('CSV cơ bản → lưới hàng/cột', () {
      expect(parseDelimitedText('a,b,c\n1,2,3'), [
        ['a', 'b', 'c'],
        ['1', '2', '3'],
      ]);
    });

    test('Trường bọc dấu ", có dấu phẩy và " escape đôi bên trong', () {
      expect(parseDelimitedText('name,note\n"Doe, John","say ""hi"""'), [
        ['name', 'note'],
        ['Doe, John', 'say "hi"'],
      ]);
    });

    test('Xuống dòng trong trường bọc không tách dòng mới', () {
      expect(parseDelimitedText('a,"dòng 1\ndòng 2",c'), [
        ['a', 'dòng 1\ndòng 2', 'c'],
      ]);
    });

    test('CRLF và dòng cuối không có newline', () {
      expect(parseDelimitedText('a,b\r\n1,2'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
    });

    test('Chuỗi rỗng → lưới rỗng', () {
      expect(parseDelimitedText(''), isEmpty);
    });
  });
}
