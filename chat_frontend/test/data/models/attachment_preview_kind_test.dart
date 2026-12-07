import 'package:chat_frontend/data/models/attachment.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 019 — Phân loại khả năng xem nhanh của attachment.
/// Đối chiếu contract dispatch C1–C8 (specs/019-document-quick-preview/
/// contracts/preview-dispatch.md).
void main() {
  Attachment att({required String mime, String? name}) => Attachment(
    url: 'https://example/file',
    mime: mime,
    size: 100,
    name: name,
  );

  group('Attachment.previewKind', () {
    test('C1: mime image/* → image', () {
      expect(att(mime: 'image/png').previewKind, PreviewKind.image);
      expect(
        att(mime: 'image/jpeg', name: 'a.jpg').previewKind,
        PreviewKind.image,
      );
    });

    test('C2: mime video/* → video', () {
      expect(att(mime: 'video/mp4').previewKind, PreviewKind.video);
    });

    test('C3: mime application/pdf → pdf (bất kể tên)', () {
      expect(att(mime: 'application/pdf').previewKind, PreviewKind.pdf);
      expect(
        att(mime: 'application/pdf', name: 'khong-co-duoi').previewKind,
        PreviewKind.pdf,
      );
    });

    test('C4: mime generic + đuôi .pdf → pdf', () {
      expect(
        att(mime: 'application/octet-stream', name: 'hop-dong.PDF').previewKind,
        PreviewKind.pdf,
      );
      expect(att(mime: '', name: 'tai-lieu.pdf').previewKind, PreviewKind.pdf);
    });

    test('C5: docx/xlsx/pptx → office (Feature 020, viewer online)', () {
      const docx =
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      const xlsx =
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      const pptx =
          'application/vnd.openxmlformats-officedocument.presentationml.presentation';
      expect(att(mime: docx, name: 'a.docx').previewKind, PreviewKind.office);
      expect(att(mime: xlsx, name: 'a.xlsx').previewKind, PreviewKind.office);
      expect(att(mime: pptx, name: 'a.pptx').previewKind, PreviewKind.office);
    });

    test('Office mime cũ (doc/xls/ppt) + đuôi khi mime generic → office', () {
      expect(
        att(mime: 'application/msword', name: 'a.doc').previewKind,
        PreviewKind.office,
      );
      expect(
        att(mime: 'application/octet-stream', name: 'bao-cao.XLSX').previewKind,
        PreviewKind.office,
      );
    });

    test('C6: zip → downloadOnly', () {
      expect(
        att(mime: 'application/zip', name: 'a.zip').previewKind,
        PreviewKind.downloadOnly,
      );
    });

    test('C7: văn bản thuần → text (Feature 021, xem nhanh in-app)', () {
      // text/* bắt bằng prefix.
      expect(
        att(mime: 'text/plain', name: 'a.txt').previewKind,
        PreviewKind.text,
      );
      expect(
        att(mime: 'text/markdown', name: 'ghi-chu.md').previewKind,
        PreviewKind.text,
      );
      expect(
        att(mime: 'text/csv', name: 'du-lieu.csv').previewKind,
        PreviewKind.text,
      );
      // application/* văn bản liệt kê tường minh.
      expect(
        att(mime: 'application/json', name: 'config.json').previewKind,
        PreviewKind.text,
      );
      expect(
        att(mime: 'application/xml', name: 'a.xml').previewKind,
        PreviewKind.text,
      );
      expect(
        att(mime: 'application/x-yaml', name: 'a.yaml').previewKind,
        PreviewKind.text,
      );
    });

    test('C7b: mime generic + đuôi văn bản → text (lưới đỡ)', () {
      for (final name in [
        'nhat-ky.LOG',
        'setup.ini',
        'data.tsv',
        'notes.markdown',
      ]) {
        expect(
          att(mime: 'application/octet-stream', name: name).previewKind,
          PreviewKind.text,
          reason: '$name (mime generic) phải suy ra text theo đuôi',
        );
      }
    });

    test('C8: mime rỗng, không đuôi → downloadOnly', () {
      expect(att(mime: '', name: null).previewKind, PreviewKind.downloadOnly);
      expect(
        att(mime: 'application/octet-stream', name: 'noext').previewKind,
        PreviewKind.downloadOnly,
      );
    });

    test('docx mime + đuôi .pdf → office (mime thắng, không nhầm sang pdf)', () {
      const docx =
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      expect(att(mime: docx, name: 'fake.pdf').previewKind, PreviewKind.office);
    });
  });
}
