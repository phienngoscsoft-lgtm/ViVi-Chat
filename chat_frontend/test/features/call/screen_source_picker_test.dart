import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/call/widgets/screen_source_picker.dart';
import 'package:chat_frontend/services/screen_source_picker_service.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Service giả — trả danh sách nguồn cố định, không đụng desktopCapturer.
/// [thumbnailChanges] rỗng và [refreshThumbnails] no-op để test không cần
/// platform channel; picker chỉ hiển thị danh sách ban đầu.
class _FakeSourceService extends ScreenSourcePickerService {
  final List<ScreenSource> sources;
  const _FakeSourceService(this.sources);

  @override
  Future<List<ScreenSource>> listSources() async => sources;

  @override
  Stream<ScreenSource> thumbnailChanges() => const Stream.empty();

  @override
  Future<void> refreshThumbnails() async {}
}

/// Feature 023 — UI chọn nguồn chia sẻ trên desktop (FR-002, US2-AC2/AC4).
void main() {
  const sources = [
    ScreenSource(
      id: 'screen:0',
      name: 'Screen 1',
      thumbnail: null,
      isScreen: true,
    ),
    ScreenSource(
      id: 'window:12',
      name: 'Trình chiếu.pdf',
      thumbnail: null,
      isScreen: false,
    ),
  ];

  /// Mở picker; [result] là holder một phần tử nhận sourceId khi dialog đóng.
  Future<void> openPicker(
    WidgetTester tester,
    ScreenSourcePickerService service,
    List<String?> result,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result.add(
                  await showScreenSourcePicker(context, service: service),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('liệt kê nguồn kèm tên → chọn một nguồn trả đúng sourceId', (
    tester,
  ) async {
    final result = <String?>[];
    await openPicker(tester, const _FakeSourceService(sources), result);

    // Danh sách hiển thị cả hai nguồn; nguồn màn hình có tiền tố "Toàn màn hình"
    // để người dùng nhận ra đây là nguồn chia sẻ tất cả.
    expect(find.text('Toàn màn hình · Screen 1'), findsOneWidget);
    expect(find.text('Trình chiếu.pdf'), findsOneWidget);

    // when — chọn cửa sổ pdf
    await tester.tap(find.byKey(const Key('screen-source-window:12')));
    await tester.pumpAndSettle();

    // then
    expect(result.single, 'window:12');
  });

  testWidgets('đóng picker không chọn → trả null (US2-AC4)', (tester) async {
    final result = <String?>[];
    await openPicker(tester, const _FakeSourceService(sources), result);

    await tester.tap(find.byKey(const Key('screen-source-cancel')));
    await tester.pumpAndSettle();

    expect(result.single, isNull);
  });

  testWidgets('không có nguồn nào → hiện thông báo rỗng', (tester) async {
    final result = <String?>[];
    await openPicker(tester, const _FakeSourceService([]), result);

    expect(find.text('Không có nguồn nào để chia sẻ'), findsOneWidget);
  });
}
