import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/attachment_repository.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/widgets/document_viewer.dart';
import 'package:chat_frontend/core/widgets/download_progress_ring.dart';
import 'package:chat_frontend/features/chat/widgets/message_bubble_file.dart';
import 'package:chat_frontend/services/active_downloads.dart';
import 'package:chat_frontend/services/file_download_progress.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 019 — Dispatch khi chạm thẻ file: PDF → xem nhanh in-app; định dạng
/// khác → luồng tải về. Đối chiếu contracts/preview-dispatch.md.
class _FakeAttachmentRepository implements AttachmentRepository {
  final List<String> refreshCalls = [];

  /// Bubble file không xem nội dung văn bản — chỉ TextViewer dùng.
  @override
  Future<String> fetchTextContent(String url) async => '';

  @override
  Future<Attachment> refreshUrl(String attachmentId) async {
    refreshCalls.add(attachmentId);
    return Attachment(
      id: attachmentId,
      url: 'https://example/fresh?sig=new',
      mime: 'application/octet-stream',
      size: 0,
    );
  }

  @override
  Future<Attachment> upload(
    List<int> bytes, {
    required String filename,
    int? durationMs,
    void Function(double progress)? onProgress,
  }) => throw UnimplementedError();
}

Attachment _file({
  required String mime,
  required String name,
  int size = 2048,
}) => Attachment(
  id: 'att1',
  url: 'https://example/old?sig=old',
  mime: mime,
  size: size,
  name: name,
);

Widget _wrap(Attachment attachment, _FakeAttachmentRepository repo) {
  return ProviderScope(
    overrides: [attachmentRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: MessageBubbleFile(attachment: attachment, isMine: false),
      ),
    ),
  );
}

void main() {
  group('MessageBubbleFile — nút xem trước & tải xuống', () {
    testWidgets('File xem được (PDF/Office) → có CẢ nút xem trước và nút tải', (
      tester,
    ) async {
      final previewable = [
        _file(mime: 'application/pdf', name: 'hop-dong.pdf'),
        _file(
          mime:
              'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          name: 'bao-cao.docx',
        ),
      ];

      for (final f in previewable) {
        await tester.pumpWidget(_wrap(f, _FakeAttachmentRepository()));
        expect(
          find.byIcon(Icons.visibility_outlined),
          findsOneWidget,
          reason: 'File xem được phải có nút xem trước',
        );
        expect(
          find.byIcon(Icons.download_rounded),
          findsOneWidget,
          reason: 'File nào cũng có nút tải',
        );
      }
    });

    testWidgets(
      'File văn bản (txt/json/csv) → có nút xem trước (Feature 021)',
      (tester) async {
        final textFiles = [
          _file(mime: 'text/plain', name: 'ghi-chu.txt'),
          _file(mime: 'application/json', name: 'config.json'),
          _file(mime: 'text/csv', name: 'du-lieu.csv'),
        ];

        for (final f in textFiles) {
          await tester.pumpWidget(_wrap(f, _FakeAttachmentRepository()));
          expect(
            find.byIcon(Icons.visibility_outlined),
            findsOneWidget,
            reason: '${f.name} phải có nút xem trước',
          );
        }
      },
    );

    testWidgets('File chỉ tải (zip) → chỉ nút tải, KHÔNG có nút xem trước', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          _file(mime: 'application/zip', name: 'goi.zip'),
          _FakeAttachmentRepository(),
        ),
      );

      expect(find.byIcon(Icons.visibility_outlined), findsNothing);
      expect(find.byIcon(Icons.download_rounded), findsOneWidget);
    });

    testWidgets(
      'File xem được nhưng vượt ngưỡng → nút xem trước bị vô hiệu, nút tải vẫn dùng được',
      (tester) async {
        // PPT 25MB > 10MB — Office Online không render nổi nên tắt nút xem trước.
        await tester.pumpWidget(
          _wrap(
            _file(
              mime:
                  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
              name: 'slide-lon.pptx',
              size: 25 * 1024 * 1024,
            ),
            _FakeAttachmentRepository(),
          ),
        );

        IconButton buttonFor(IconData icon) => tester.widget<IconButton>(
          find.ancestor(
            of: find.byIcon(icon),
            matching: find.byType(IconButton),
          ),
        );

        // Nút xem trước vẫn hiện nhưng onPressed == null (bị vô hiệu).
        expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
        expect(buttonFor(Icons.visibility_outlined).onPressed, isNull);
        // Nút tải vẫn bấm được.
        expect(buttonFor(Icons.download_rounded).onPressed, isNotNull);
      },
    );

    testWidgets('PDF 30MB → vẫn xem trước được (ngưỡng PDF 50MB)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          _file(
            mime: 'application/pdf',
            name: 'tai-lieu-lon.pdf',
            size: 30 * 1024 * 1024,
          ),
          _FakeAttachmentRepository(),
        ),
      );

      final previewButton = tester.widget<IconButton>(
        find.ancestor(
          of: find.byIcon(Icons.visibility_outlined),
          matching: find.byType(IconButton),
        ),
      );
      expect(previewButton.onPressed, isNotNull);
    });

    test('Ngưỡng xem trước theo loại file', () {
      int? maxMb(String mime, String name) =>
          MessageBubbleFile.previewMaxMbFor(_file(mime: mime, name: name));

      expect(maxMb('application/pdf', 'a.pdf'), 50);
      expect(
        maxMb(
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          'a.docx',
        ),
        10,
      );
      expect(maxMb('application/vnd.ms-powerpoint', 'a.ppt'), 10);
      expect(
        maxMb(
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          'a.xlsx',
        ),
        5,
      );
      expect(
        maxMb('application/octet-stream', 'a.xls'),
        5,
        reason: 'mime generic vẫn nhận ra Excel qua đuôi file',
      );
      expect(maxMb('text/plain', 'a.txt'), 2);
      expect(maxMb('application/zip', 'a.zip'), isNull);
    });
  });

  group('MessageBubbleFile — nhãn + màu đặc trưng theo loại file', () {
    test('Ánh xạ đuôi file → (nhãn, màu) đúng logo Office', () {
      // Office app → monogram 1 ký tự + màu thương hiệu.
      expect(MessageBubbleFile.fileBadgeFor('DanhSachSanPham.xlsx'), (
        label: 'X',
        color: const Color(0xFF107C41),
      ));
      expect(MessageBubbleFile.fileBadgeFor('bao-cao.docx'), (
        label: 'W',
        color: const Color(0xFF2B579A),
      ));
      expect(MessageBubbleFile.fileBadgeFor('slide.pptx'), (
        label: 'P',
        color: const Color(0xFFC43E1C),
      ));
      expect(MessageBubbleFile.fileBadgeFor('so-tay.one'), (
        label: 'N',
        color: const Color(0xFF7719AA),
      ));
      // Bảng tính khác (.csv) vẫn tông xanh lá Excel nhưng giữ nhãn CSV.
      expect(MessageBubbleFile.fileBadgeFor('du-lieu.csv'), (
        label: 'CSV',
        color: const Color(0xFF107C41),
      ));
      // Không phải app Office → nhãn ngắn.
      expect(MessageBubbleFile.fileBadgeFor('hop-dong.pdf'), (
        label: 'PDF',
        color: const Color(0xFFD93025),
      ));
      expect(MessageBubbleFile.fileBadgeFor('goi.zip'), (
        label: 'ZIP',
        color: const Color(0xFFB7791F),
      ));
    });

    test('Đuôi lạ → nhãn là đuôi viết hoa (≤4 ký tự); không đuôi → FILE', () {
      expect(MessageBubbleFile.fileBadgeFor('du-lieu.xyz').label, 'XYZ');
      expect(MessageBubbleFile.fileBadgeFor('data.heic').label, 'HEIC');
      expect(MessageBubbleFile.fileBadgeFor('archive.tarball').label, 'TARB');
      expect(MessageBubbleFile.fileBadgeFor('khong_duoi').label, 'FILE');
    });

    testWidgets('Render icon file tự vẽ (CustomPaint), không dùng icon Material', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          _file(
            mime:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            name: 'DanhSachSanPham.xlsx',
          ),
          _FakeAttachmentRepository(),
        ),
      );

      // Có ô icon file tự vẽ (không dùng icon Material của loại file); bên phải
      // là nút tải.
      expect(find.byType(CustomPaint), findsWidgets);
      expect(find.byIcon(Icons.table_chart), findsNothing);
      expect(find.byIcon(Icons.download_rounded), findsOneWidget);
    });
  });

  group('MessageBubbleFile — dispatch khi chạm', () {
    testWidgets('Chạm PDF → mở DocumentViewer in-app', (tester) async {
      final repo = _FakeAttachmentRepository();
      await tester.pumpWidget(
        _wrap(_file(mime: 'application/pdf', name: 'a.pdf'), repo),
      );

      // Chạm vào thân thẻ (tên file) — không phải nút tải — để mở xem trước.
      await tester.tap(find.text('a.pdf'));
      await tester.pump(); // push route
      await tester.pump(); // build DocumentViewer

      expect(find.byType(DocumentViewer), findsOneWidget);
    });
  });

  group('MessageBubbleFile — tiến trình tải ngay trên thẻ tệp', () {
    tearDown(ActiveDownloads.instance.clearForTest);

    testWidgets(
      'Đang tải → vòng tiến trình quanh icon, dung lượng thành phần trăm',
      (tester) async {
        final repo = _FakeAttachmentRepository();
        await tester.pumpWidget(
          _wrap(
            _file(
              mime: 'application/zip',
              name: 'cai-dat.zip',
              size: 2 * 1024 * 1024,
            ),
            repo,
          ),
        );
        expect(find.text('2.0 MB'), findsOneWidget);

        final task = ActiveDownloads.instance.start(
          key: 'att1',
          fileName: 'cai-dat.zip',
          onCancel: () {},
        );
        await tester.pump();
        task.update(
          const FileDownloadProgress(
            receivedBytes: 512 * 1024,
            totalBytes: 2 * 1024 * 1024,
          ),
        );
        await tester.pump();

        expect(find.byType(DownloadProgressRing), findsOneWidget);
        expect(find.text('512 KB / 2,0 MB · 25%'), findsOneWidget);
        expect(find.text('2.0 MB'), findsNothing);
      },
    );

    testWidgets('Số chạy từ 1% tới 99% → bề rộng nhãn tiến trình không đổi', (
      tester,
    ) async {
      final repo = _FakeAttachmentRepository();
      await tester.pumpWidget(
        _wrap(
          _file(
            mime: 'application/vnd.android.package-archive',
            name: 'app-release.apk',
            size: 132 * 1024 * 1024,
          ),
          repo,
        ),
      );
      final task = ActiveDownloads.instance.start(
        key: 'att1',
        fileName: 'app-release.apk',
        onCancel: () {},
      );

      final widths = <double>[];
      for (final receivedMb in [1, 9, 57, 99, 132]) {
        task.update(
          FileDownloadProgress(
            receivedBytes: receivedMb * 1024 * 1024,
            totalBytes: 132 * 1024 * 1024,
          ),
        );
        await tester.pump();
        widths.add(tester.getSize(find.byType(DownloadProgressLabel)).width);
      }

      expect(
        widths.toSet(),
        hasLength(1),
        reason:
            'Nhãn phải giữ nguyên bề rộng, nếu không bong bóng tệp co giãn '
            'liên tục suốt lượt tải',
      );
    });

    testWidgets('Chạm vòng tiến trình → huỷ lượt tải đang chạy', (
      tester,
    ) async {
      final repo = _FakeAttachmentRepository();
      await tester.pumpWidget(
        _wrap(_file(mime: 'application/zip', name: 'cai-dat.zip'), repo),
      );
      var cancelled = false;
      ActiveDownloads.instance.start(
        key: 'att1',
        fileName: 'cai-dat.zip',
        onCancel: () => cancelled = true,
      );
      await tester.pump();

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();

      expect(cancelled, isTrue);
    });

    testWidgets('Tải xong → thẻ trở lại icon tệp và dung lượng như cũ', (
      tester,
    ) async {
      final repo = _FakeAttachmentRepository();
      await tester.pumpWidget(
        _wrap(
          _file(
            mime: 'application/zip',
            name: 'cai-dat.zip',
            size: 2 * 1024 * 1024,
          ),
          repo,
        ),
      );
      final task = ActiveDownloads.instance.start(
        key: 'att1',
        fileName: 'cai-dat.zip',
        onCancel: () {},
      );
      await tester.pump();
      expect(find.byType(DownloadProgressRing), findsOneWidget);

      ActiveDownloads.instance.finish(task);
      await tester.pump();

      expect(find.byType(DownloadProgressRing), findsNothing);
      expect(find.text('2.0 MB'), findsOneWidget);
    });

    testWidgets('Tệp khác đang tải → thẻ này không đổi', (tester) async {
      final repo = _FakeAttachmentRepository();
      await tester.pumpWidget(
        _wrap(
          _file(
            mime: 'application/zip',
            name: 'cai-dat.zip',
            size: 2 * 1024 * 1024,
          ),
          repo,
        ),
      );

      ActiveDownloads.instance.start(
        key: 'att-khac',
        fileName: 'khac.zip',
        onCancel: () {},
      );
      await tester.pump();

      expect(find.byType(DownloadProgressRing), findsNothing);
      expect(find.text('2.0 MB'), findsOneWidget);
    });
  });
}
