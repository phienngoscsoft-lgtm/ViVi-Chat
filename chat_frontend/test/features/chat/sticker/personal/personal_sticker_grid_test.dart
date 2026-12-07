import 'package:chat_frontend/data/models/personal_sticker_collection.dart';
import 'package:chat_frontend/data/models/sticker.dart';
import 'package:chat_frontend/data/personal_sticker_repository.dart';
import 'package:chat_frontend/features/chat/sticker/personal/personal_sticker_grid.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockPersonalStickerRepository extends Mock
    implements PersonalStickerRepository {}

/// Feature 039 — mục "Của tôi" trong bảng chọn (FR-002/003/033).
void main() {
  late _MockPersonalStickerRepository repository;

  const quota = PersonalStickerQuota(
    maxActive: 100,
    activeCount: 2,
    dailyLimit: 30,
    usedToday: 2,
  );

  Sticker sticker(String id) => Sticker(
    id: id,
    url: 'https://cdn.test/$id.png',
    mime: 'image/png',
    width: 512,
    height: 512,
    personal: true,
  );

  setUp(() {
    repository = _MockPersonalStickerRepository();
  });

  Future<void> pumpGrid(
    WidgetTester tester, {
    ValueChanged<Sticker>? onPick,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          personalStickerRepositoryProvider.overrideWithValue(repository),
          currentAccountIdProvider.overrideWith((ref) => 'u_alice'),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 400,
              child: PersonalStickerGrid(
                onPickSticker: onPick ?? (_) {},
                cellMaxExtent: 180,
                spacing: 10,
              ),
            ),
          ),
        ),
      ),
    );
    // Ô sticker có placeholder quay vòng — pumpAndSettle sẽ treo.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('Chưa có sticker → lời mời tạo + nút "Tạo sticker" (FR-003)', (
    tester,
  ) async {
    when(() => repository.listMine()).thenAnswer(
      (_) async => const PersonalStickerCollection(
        items: [],
        quota: PersonalStickerQuota(
          maxActive: 100,
          activeCount: 0,
          dailyLimit: 30,
          usedToday: 0,
        ),
      ),
    );

    await pumpGrid(tester);

    expect(find.text('Chưa có sticker nào'), findsOneWidget);
    expect(find.text('Tạo sticker'), findsOneWidget);
  });

  testWidgets('Có sticker → ô "+" đứng đầu, bấm sticker để gửi', (
    tester,
  ) async {
    when(() => repository.listMine()).thenAnswer(
      (_) async => PersonalStickerCollection(
        items: [sticker('ps_1'), sticker('ps_2')],
        quota: quota,
      ),
    );
    Sticker? picked;

    await pumpGrid(tester, onPick: (s) => picked = s);

    expect(find.byIcon(Icons.add), findsOneWidget);
    await tester.tap(find.byType(InkWell).at(1));
    expect(picked?.id, 'ps_1');
  });

  testWidgets(
    'Chuột phải → "Xoá khỏi Sticker của tôi" → xác nhận → gọi xoá, ô biến mất',
    (tester) async {
      // FR-033
      when(() => repository.listMine()).thenAnswer(
        (_) async => PersonalStickerCollection(
          items: [sticker('ps_1'), sticker('ps_2')],
          quota: quota,
        ),
      );
      when(() => repository.delete(any())).thenAnswer((_) async {});
      await pumpGrid(tester);

      final firstSticker = find.byType(InkWell).at(1);
      await tester.tap(firstSticker, buttons: kSecondaryButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Xoá khỏi Sticker của tôi'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Hộp xác nhận cũng có nút "Xoá khỏi Sticker của tôi"
      await tester.tap(find.text('Xoá khỏi Sticker của tôi').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      verify(() => repository.delete('ps_1')).called(1);
      expect(
        find.byType(InkWell),
        findsNWidgets(2),
        reason: 'còn ô "+" và ps_2',
      );
      expect(find.text('Đã xoá sticker'), findsOneWidget);
      // Toast tự ẩn sau vài giây — chạy hết timer trước khi test đóng cây widget.
      await tester.pump(const Duration(seconds: 5));
    },
  );
}
