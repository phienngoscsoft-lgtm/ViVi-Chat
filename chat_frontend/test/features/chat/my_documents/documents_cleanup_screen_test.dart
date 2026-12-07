import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:chat_frontend/data/models/my_documents_storage.dart';
import 'package:chat_frontend/data/my_documents_repository.dart';
import 'package:chat_frontend/features/chat/my_documents/documents_cleanup_screen.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

class _FakeRepository extends Mock implements MyDocumentsRepository {}

/// Feature 031 — Màn dọn dẹp.
///
/// Kiểm ba thứ dễ vỡ nhất khi sửa sau này: thứ tự nặng-trước, xác nhận trước
/// khi xoá (thao tác không hoàn tác được), và hành động "về tin nhắn gốc" phải
/// tự vô hiệu khi nguồn đã mất.
void main() {
  late _FakeRepository repository;

  CleanupItem item({
    required String id,
    required int size,
    String kind = 'file',
    String? name,
    String storageClass = 'PERMANENT',
    String? sourceConversationId,
  }) {
    return CleanupItem(
      messageId: id,
      kind: kind,
      name: name ?? 'tep-$id.pdf',
      sizeBytes: size,
      storageClass: storageClass,
      createdAt: DateTime(2026, 8, 1).millisecondsSinceEpoch,
      sourceMessageId: sourceConversationId == null ? null : 'm_source',
      sourceConversationId: sourceConversationId,
    );
  }

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          myDocumentsRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: DocumentsCleanupScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    repository = _FakeRepository();
    when(() => repository.fetchStorage()).thenAnswer(
      (_) async => MyDocumentsStorage(
        usedBytes: 40 * 1024 * 1024,
        quotaBytes: 100 * 1024 * 1024,
        warnPercent: 80,
        state: StorageState.ok,
        breakdown: const [],
        temporary: const TemporarySummary(count: 0, bytes: 0),
      ),
    );
  });

  testWidgets(
    'Danh sách sắp theo kích thước giảm dần, mỗi mục hiện dung lượng',
    (tester) async {
      when(
        () => repository.fetchCleanupItems(
          kind: any(named: 'kind'),
          storageClass: any(named: 'storageClass'),
          cursor: any(named: 'cursor'),
        ),
      ).thenAnswer(
        (_) async => CleanupItemPage(
          items: [
            item(id: 'm_big', size: 30 * 1024 * 1024, name: 'video.mp4'),
            item(id: 'm_mid', size: 9 * 1024 * 1024, name: 'bao-cao.pdf'),
            item(id: 'm_small', size: 2 * 1024 * 1024, name: 'anh.png'),
          ],
        ),
      );

      await pumpScreen(tester);

      expect(find.text('video.mp4'), findsOneWidget);
      expect(find.textContaining('30,0 MB'), findsOneWidget);
      expect(find.textContaining('9,0 MB'), findsOneWidget);

      final positions = [
        'video.mp4',
        'bao-cao.pdf',
        'anh.png',
      ].map((name) => tester.getTopLeft(find.text(name)).dy).toList();
      expect(
        positions,
        orderedEquals(<double>[...positions]..sort()),
        reason: 'mục nặng nhất phải nằm trên cùng',
      );
    },
  );

  testWidgets(
    'Chọn mục rồi xác nhận → gọi xoá đúng id và báo dung lượng giải phóng',
    (tester) async {
      when(
        () => repository.fetchCleanupItems(
          kind: any(named: 'kind'),
          storageClass: any(named: 'storageClass'),
          cursor: any(named: 'cursor'),
        ),
      ).thenAnswer(
        (_) async => CleanupItemPage(
          items: [item(id: 'm_big', size: 30 * 1024 * 1024, name: 'video.mp4')],
        ),
      );
      when(() => repository.deleteItems(any())).thenAnswer(
        (_) async => const DeleteItemsResult(
          deletedCount: 1,
          freedBytes: 30 * 1024 * 1024,
          usedBytes: 10 * 1024 * 1024,
        ),
      );

      await pumpScreen(tester);

      await tester.longPress(find.text('video.mp4'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Đã chọn 1 mục'), findsOneWidget);

      await tester.tap(find.text('Xoá'));
      await tester.pumpAndSettle();

      // FR-022 — phải có bước xác nhận nêu rõ số mục và dung lượng.
      expect(find.text('Xoá khỏi kho?'), findsOneWidget);
      expect(find.textContaining('30,0 MB'), findsWidgets);

      await tester.tap(find.widgetWithText(TextButton, 'Xoá'));
      await tester.pumpAndSettle();

      verify(() => repository.deleteItems(['m_big'])).called(1);
      expect(find.text('video.mp4'), findsNothing);

      // Toast báo kết quả tự tắt sau vài giây — chờ hết để không còn timer treo
      // khi widget tree bị huỷ.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('Tin gốc không còn → hành động "về tin nhắn gốc" bị vô hiệu', (
    tester,
  ) async {
    when(
      () => repository.fetchCleanupItems(
        kind: any(named: 'kind'),
        storageClass: any(named: 'storageClass'),
        cursor: any(named: 'cursor'),
      ),
    ).thenAnswer(
      (_) async => CleanupItemPage(
        items: [
          item(id: 'm_orphan', size: 1024, name: 'mo-coi.pdf'),
          item(
            id: 'm_linked',
            size: 2048,
            name: 'con-nguon.pdf',
            sourceConversationId: 'c_dm',
          ),
        ],
      ),
    );

    await pumpScreen(tester);

    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await tester.pumpAndSettle();
    expect(find.text('Tin nhắn gốc không còn'), findsOneWidget);
  });
}
