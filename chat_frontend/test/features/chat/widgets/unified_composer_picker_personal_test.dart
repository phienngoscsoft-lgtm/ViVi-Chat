import 'package:chat_frontend/data/gif_repository.dart';
import 'package:chat_frontend/data/models/gif_item.dart';
import 'package:chat_frontend/data/models/personal_sticker_collection.dart';
import 'package:chat_frontend/data/personal_sticker_repository.dart';
import 'package:chat_frontend/data/sticker_repository.dart';
import 'package:chat_frontend/features/chat/sticker/personal/personal_sticker_feature.dart';
import 'package:chat_frontend/features/chat/sticker/personal/personal_sticker_grid.dart';
import 'package:chat_frontend/features/chat/widgets/unified_composer_picker.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockStickerRepository extends Mock implements StickerRepository {}

class _MockGifRepository extends Mock implements GifRepository {}

class _MockPersonalStickerRepository extends Mock
    implements PersonalStickerRepository {}

/// Feature 039 — mục "Của tôi" có mặt ở cả bảng chọn mobile lẫn desktop (FR-002),
/// và bảng chọn hỏi lại máy chủ mỗi lần mở (FR-004). Công tắc
/// [personalStickersEnabledProvider] tắt thì không còn lối vào nào.
void main() {
  late _MockStickerRepository stickerRepository;
  late _MockGifRepository gifRepository;
  late _MockPersonalStickerRepository personalRepository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stickerRepository = _MockStickerRepository();
    gifRepository = _MockGifRepository();
    personalRepository = _MockPersonalStickerRepository();
    when(() => gifRepository.isEnabled()).thenAnswer((_) async => true);
    when(
      () => gifRepository.trending(page: any(named: 'page')),
    ).thenAnswer((_) async => GifPage.empty);
    when(() => stickerRepository.listPacks()).thenAnswer((_) async => const []);
    when(() => personalRepository.listMine()).thenAnswer(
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
  });

  Future<void> pumpPicker(
    WidgetTester tester, {
    required ComposerPickerVariant variant,
    bool personalStickersEnabled = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          stickerRepositoryProvider.overrideWithValue(stickerRepository),
          gifRepositoryProvider.overrideWithValue(gifRepository),
          personalStickerRepositoryProvider.overrideWithValue(
            personalRepository,
          ),
          currentAccountIdProvider.overrideWith((ref) => 'u_alice'),
          personalStickersEnabledProvider.overrideWithValue(
            personalStickersEnabled,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: SizedBox(
              width: 360,
              height: 380,
              child: UnifiedComposerPicker(
                initialTab: PickerTab.sticker,
                userId: 'u_alice',
                variant: variant,
                isExpanded: false,
                onToggleExpand: () {},
                onPickEmoji: (_) {},
                onPickSticker: (_) {},
                onPickGif: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final variant in ComposerPickerVariant.values) {
    testWidgets('${variant.name}: bấm "Của tôi" → hiện lưới sticker cá nhân', (
      tester,
    ) async {
      await pumpPicker(tester, variant: variant);
      expect(find.byType(PersonalStickerGrid), findsNothing);

      await tester.tap(find.byIcon(Icons.person_outline));
      await tester.pumpAndSettle();

      expect(find.byType(PersonalStickerGrid), findsOneWidget);
      expect(find.text('Chưa có sticker nào'), findsOneWidget);
    });

    testWidgets('${variant.name}: cờ tắt → không có mục "Của tôi"', (
      tester,
    ) async {
      await pumpPicker(
        tester,
        variant: variant,
        personalStickersEnabled: false,
      );

      expect(find.byIcon(Icons.person_outline), findsNothing);
      verifyNever(() => personalRepository.listMine());
    });

    testWidgets(
      '${variant.name}: cờ tắt, mở vào "Gần đây" → không gọi API "Của tôi"',
      (tester) async {
        // "Gần đây" tra sticker trong cả "Của tôi" — server chưa có API này
        // thì gọi tới là 404.
        SharedPreferences.setMockInitialValues({
          'sticker_recent_u_alice': '["st_1"]',
        });

        await pumpPicker(
          tester,
          variant: variant,
          personalStickersEnabled: false,
        );

        verifyNever(() => personalRepository.listMine());
      },
    );
  }

  testWidgets('desktop, cờ tắt → nút "+" báo sắp có, không mở luồng tạo', (
    tester,
  ) async {
    await pumpPicker(
      tester,
      variant: ComposerPickerVariant.desktop,
      personalStickersEnabled: false,
    );

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();

    expect(find.text('Tính năng Kho sticker sẽ sớm ra mắt'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
