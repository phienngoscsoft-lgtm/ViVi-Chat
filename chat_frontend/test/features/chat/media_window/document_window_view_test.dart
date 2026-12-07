import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/media_window/document_window_view.dart';
import 'package:chat_frontend/features/chat/widgets/document_source.dart';
import 'package:chat_frontend/features/chat/widgets/document_viewer.dart';
import 'package:chat_frontend/features/chat/widgets/text_viewer.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Nguồn giả của cửa sổ xem riêng: link không đổi, nội dung văn bản cố định.
class _FakeDocumentSource implements DocumentSource {
  @override
  Future<String> freshUrl() async => 'https://files.test/fresh';

  @override
  Future<String> fetchText(String url) async => 'nội dung ghi chú';
}

const _pdf = Attachment(
  id: 'att-pdf',
  url: 'https://files.test/report.pdf',
  mime: 'application/pdf',
  size: 1024,
  name: 'report.pdf',
);

const _note = Attachment(
  id: 'att-txt',
  url: 'https://files.test/note.txt',
  mime: 'text/plain',
  size: 64,
  name: 'note.txt',
);

Widget _windowWith(Attachment attachment, {VoidCallback? onClose}) =>
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: DocumentWindowView(
        attachment: attachment,
        source: _FakeDocumentSource(),
        onClose: onClose ?? () {},
      ),
    );

void main() {
  group('DocumentWindowView — tài liệu trong cửa sổ xem riêng', () {
    testWidgets('Tệp PDF → trình xem PDF', (tester) async {
      await tester.pumpWidget(_windowWith(_pdf));

      expect(find.byType(DocumentViewer), findsOneWidget);
    });

    testWidgets('Tệp văn bản → trình xem văn bản, nội dung tải qua nguồn', (
      tester,
    ) async {
      await tester.pumpWidget(_windowWith(_note));
      await tester.pumpAndSettle();

      expect(find.byType(TextViewer), findsOneWidget);
      expect(
        find.text('nội dung ghi chú'),
        findsOneWidget,
        reason: 'cửa sổ riêng không có token — nội dung phải đi qua nguồn',
      );
    });

    testWidgets('Esc → đóng cửa sổ, như trình xem ảnh', (tester) async {
      var closed = 0;
      await tester.pumpWidget(_windowWith(_note, onClose: () => closed++));
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);

      expect(closed, 1);
    });

    testWidgets('Nút X của trình xem → đóng cửa sổ', (tester) async {
      var closed = 0;
      await tester.pumpWidget(_windowWith(_note, onClose: () => closed++));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.close));

      expect(closed, 1);
    });
  });
}
