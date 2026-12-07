import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/core/widgets/download_progress_overlay.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/file_download_progress.dart';

/// Dựng một màn hình tối giản rồi trả về context để gọi overlay.
Future<BuildContext> pumpHost(WidgetTester tester) async {
  late BuildContext hostContext;
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('vi'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) {
          hostContext = context;
          return const Scaffold(body: SizedBox.shrink());
        },
      ),
    ),
  );
  return hostContext;
}

void main() {
  group('DownloadProgressOverlay', () {
    testWidgets('Tải lâu → hiện thẻ kèm tên tệp, phần trăm và dung lượng', (
      tester,
    ) async {
      final context = await pumpHost(tester);

      final card = DownloadProgressOverlay.show(
        context,
        fileName: 'bao-cao.pdf',
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Đang tải bao-cao.pdf'), findsOneWidget);

      card!.update(
        const FileDownloadProgress(
          receivedBytes: 512 * 1024,
          totalBytes: 2 * 1024 * 1024,
        ),
      );
      await tester.pump();

      expect(find.text('512 KB / 2,0 MB · 25%'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.25,
      );

      card.close();
      await tester.pump();
      expect(find.text('Đang tải bao-cao.pdf'), findsNothing);
    });

    testWidgets('Tệp nhỏ xong trước 250ms → không kịp nháy thẻ lên màn hình', (
      tester,
    ) async {
      final context = await pumpHost(tester);

      final card = DownloadProgressOverlay.show(context, fileName: 'nho.txt');
      await tester.pump(const Duration(milliseconds: 100));
      card!.close();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Đang tải nho.txt'), findsNothing);
    });

    testWidgets(
      'Không biết tổng dung lượng → thanh chạy vô định, chỉ hiện số byte đã nhận',
      (tester) async {
        final context = await pumpHost(tester);

        final card = DownloadProgressOverlay.show(
          context,
          fileName: 'video.mp4',
        );
        await tester.pump(const Duration(milliseconds: 300));
        card!.update(const FileDownloadProgress(receivedBytes: 1024));
        await tester.pump();

        expect(find.text('1 KB'), findsOneWidget);
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          isNull,
        );

        card.close();
        await tester.pump();
      },
    );

    testWidgets('Bấm nút huỷ → gọi callback huỷ của lượt tải', (tester) async {
      final context = await pumpHost(tester);
      var cancelled = false;

      final card = DownloadProgressOverlay.show(
        context,
        fileName: 'lon.zip',
        onCancel: () => cancelled = true,
      );
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();

      expect(cancelled, isTrue);

      card!.close();
      await tester.pump();
    });

    testWidgets(
      'Hai lượt tải cùng lúc → hai thẻ xếp chồng, đóng một vẫn còn một',
      (tester) async {
        final context = await pumpHost(tester);

        final first = DownloadProgressOverlay.show(context, fileName: 'a.pdf');
        final second = DownloadProgressOverlay.show(context, fileName: 'b.pdf');
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Đang tải a.pdf'), findsOneWidget);
        expect(find.text('Đang tải b.pdf'), findsOneWidget);

        first!.close();
        await tester.pump();

        expect(find.text('Đang tải a.pdf'), findsNothing);
        expect(find.text('Đang tải b.pdf'), findsOneWidget);

        second!.close();
        await tester.pump();
      },
    );
  });
}
