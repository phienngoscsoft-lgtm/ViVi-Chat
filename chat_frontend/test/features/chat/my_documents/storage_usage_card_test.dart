import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/my_documents_storage.dart';
import 'package:chat_frontend/features/chat/my_documents/storage_usage_card.dart';
import 'package:chat_frontend/features/chat/my_documents/temporary_badge.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature 031 — Thẻ dung lượng và nhãn lưu tạm.
///
/// Ba trạng thái phải nhìn khác nhau rõ ràng: người dùng ở mức OK không cần đọc
/// chữ, còn ở mức đã vượt trần thì phải hiểu ngay là nội dung mới sẽ tự xoá.
void main() {
  MyDocumentsStorage storage({
    required int used,
    required String state,
    List<StorageBreakdownEntry> breakdown = const [],
    TemporarySummary temporary = const TemporarySummary(count: 0, bytes: 0),
  }) {
    return MyDocumentsStorage(
      usedBytes: used,
      quotaBytes: 100 * 1024 * 1024,
      warnPercent: 80,
      state: StorageState.parse(state),
      breakdown: breakdown,
      temporary: temporary,
    );
  }

  Widget wrap(MyDocumentsStorage data) {
    return ProviderScope(
      overrides: [myDocumentsStorageProvider.overrideWith((ref) async => data)],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(body: StorageUsageCard()),
      ),
    );
  }

  group('StorageUsageCard', () {
    testWidgets('Kho còn rộng → hiện mức đã dùng, không có cảnh báo', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(storage(used: 20 * 1024 * 1024, state: 'OK')),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('20,0 MB'), findsOneWidget);
      expect(find.textContaining('100,0 MB'), findsOneWidget);
      expect(find.text('20%'), findsOneWidget);
      expect(find.textContaining('sắp đầy'), findsNothing);
      expect(find.textContaining('đã đầy'), findsNothing);
    });

    testWidgets('Gần đầy → hiện cảnh báo sắp đầy kèm lối vào dọn dẹp', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(storage(used: 85 * 1024 * 1024, state: 'NEAR_FULL')),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('sắp đầy'), findsOneWidget);
      expect(find.text('Dọn dẹp'), findsOneWidget);
    });

    testWidgets('Vượt trần → cảnh báo nội dung mới sẽ tự xoá', (tester) async {
      await tester.pumpWidget(
        wrap(
          storage(
            used: 120 * 1024 * 1024,
            state: 'OVER_QUOTA',
            temporary: const TemporarySummary(count: 3, bytes: 5 * 1024 * 1024),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('đã đầy'), findsOneWidget);
      expect(find.textContaining('3 mục đang lưu tạm'), findsOneWidget);
    });

    testWidgets('Có phân rã theo loại → hiện từng nhóm với dung lượng', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          storage(
            used: 30 * 1024 * 1024,
            state: 'OK',
            breakdown: const [
              StorageBreakdownEntry(
                kind: 'image',
                bytes: 20 * 1024 * 1024,
                count: 4,
              ),
              StorageBreakdownEntry(
                kind: 'file',
                bytes: 10 * 1024 * 1024,
                count: 1,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Ảnh · 20,0 MB'), findsOneWidget);
      expect(find.textContaining('Tệp · 10,0 MB'), findsOneWidget);
    });
  });

  group('TemporaryBadge', () {
    Widget badge(int? expiresAt, {bool compact = false}) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(
        body: TemporaryBadge(expiresAt: expiresAt, compact: compact),
      ),
    );

    testWidgets('Còn nhiều ngày → hiện đúng số ngày còn lại', (tester) async {
      final at = DateTime.now().add(const Duration(days: 25, hours: 1));
      await tester.pumpWidget(badge(at.millisecondsSinceEpoch));

      expect(find.text('Còn 25 ngày'), findsOneWidget);
    });

    testWidgets('Hết hạn trong hôm nay → nói rõ là hôm nay', (tester) async {
      final at = DateTime.now().add(const Duration(hours: 3));
      await tester.pumpWidget(badge(at.millisecondsSinceEpoch));

      expect(find.text('Hết hạn hôm nay'), findsOneWidget);
    });

    testWidgets('Mục dài hạn (không có mốc hết hạn) → không vẽ nhãn', (
      tester,
    ) async {
      await tester.pumpWidget(badge(null));

      expect(find.byIcon(Icons.schedule), findsNothing);
    });
  });

  group('formatBytes', () {
    test('Đổi đơn vị theo ngưỡng quen thuộc với người đọc', () {
      expect(formatBytes(512), '512 B');
      expect(formatBytes(2048), '2 KB');
      expect(formatBytes(3 * 1024 * 1024), '3,0 MB');
      expect(formatBytes(2 * 1024 * 1024 * 1024), '2,0 GB');
    });
  });
}
