import 'package:chat_frontend/data/gif_repository.dart';
import 'package:chat_frontend/data/models/gif_item.dart';
import 'package:chat_frontend/data/sticker_repository.dart';
import 'package:chat_frontend/features/chat/widgets/composer_picker_tab_strip.dart';
import 'package:chat_frontend/features/chat/widgets/emoji_grid_panel.dart';
import 'package:chat_frontend/features/chat/widgets/gif_picker_panel.dart';
import 'package:chat_frontend/features/chat/widgets/unified_composer_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

class _MockStickerRepository extends Mock implements StickerRepository {}

class _MockGifRepository extends Mock implements GifRepository {}

void main() {
  late _MockStickerRepository stickerRepository;
  late _MockGifRepository gifRepository;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    stickerRepository = _MockStickerRepository();
    gifRepository = _MockGifRepository();
    when(() => gifRepository.isEnabled()).thenAnswer((_) async => true);
    when(
      () => gifRepository.trending(page: any(named: 'page')),
    ).thenAnswer((_) async => GifPage.empty);
    // Không có bộ sticker nào → thanh nguồn chỉ còn GIF + Emoji, tránh tải ảnh
    // bìa qua mạng trong test.
    when(() => stickerRepository.listPacks()).thenAnswer((_) async => const []);
  });

  Future<void> pumpPicker(
    WidgetTester tester, {
    PickerTab initialTab = PickerTab.emoji,
    ComposerPickerVariant variant = ComposerPickerVariant.mobile,
    ValueChanged<String>? onPickEmoji,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          stickerRepositoryProvider.overrideWithValue(stickerRepository),
          gifRepositoryProvider.overrideWithValue(gifRepository),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: SizedBox(
              height: 300,
              child: UnifiedComposerPicker(
                initialTab: initialTab,
                userId: 'u_alice',
                variant: variant,
                isExpanded: false,
                onToggleExpand: () {},
                onPickEmoji: onPickEmoji ?? (_) {},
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

  group('Biến thể mobile — thanh nguồn kiểu Zalo', () {
    testWidgets('Thay tab chữ STICKER/EMOJI/GIF bằng hàng biểu tượng', (
      tester,
    ) async {
      await pumpPicker(tester);

      expect(find.byType(ComposerPickerTabStrip), findsOneWidget);
      expect(find.text('STICKER'), findsNothing);
      expect(find.text('EMOJI'), findsNothing);
    });

    testWidgets('Mở ở tab emoji → hiện lưới emoji chia nhóm', (tester) async {
      await pumpPicker(tester);

      expect(find.byType(EmojiGridPanel), findsOneWidget);
      expect(find.text('Cảm xúc'), findsOneWidget);
    });

    testWidgets('Emoji đã dùng gần đây được nạp lên đầu lưới', (tester) async {
      SharedPreferences.setMockInitialValues({
        'emoji_recent_u_alice': '["🎉"]',
      });

      await pumpPicker(tester);

      expect(find.text('Gần đây'), findsOneWidget);
      expect(find.text('🎉'), findsOneWidget);
    });

    testWidgets('Chạm emoji → chèn vào ô soạn và ghi vào danh sách gần đây', (
      tester,
    ) async {
      final picked = <String>[];
      await pumpPicker(tester, onPickEmoji: picked.add);

      await tester.tap(find.text('😀').first);
      await tester.pumpAndSettle();

      expect(picked, ['😀']);
      // Lưới không đảo chỗ ngay để không làm lệch ngón tay đang chọn; thứ tự
      // mới chỉ nằm ở storage, áp dụng cho lần mở sau.
      expect(find.text('Gần đây'), findsNothing);
      expect(
        await SharedPreferences.getInstance().then(
          (prefs) => prefs.getString('emoji_recent_u_alice'),
        ),
        contains('😀'),
      );
    });

    testWidgets('Chạm ô GIF trên thanh nguồn → chuyển sang tab GIF', (
      tester,
    ) async {
      await pumpPicker(tester);

      await tester.tap(find.text('GIF'));
      await tester.pump();

      expect(find.byType(EmojiGridPanel), findsNothing);
      expect(find.byType(GifPickerPanel), findsOneWidget);
      expect(find.text('Tìm ảnh GIF'), findsOneWidget);
    });
  });

  group('Biến thể desktop — giữ nguyên tab chữ', () {
    testWidgets('Vẫn hiện STICKER / EMOJI / GIF, không có thanh nguồn mobile', (
      tester,
    ) async {
      await pumpPicker(tester, variant: ComposerPickerVariant.desktop);

      expect(find.text('STICKER'), findsOneWidget);
      expect(find.text('EMOJI'), findsOneWidget);
      expect(find.byType(ComposerPickerTabStrip), findsNothing);
    });

    testWidgets('Tab EMOJI dùng chung lưới chia nhóm, thêm thanh nhóm ở đáy', (
      tester,
    ) async {
      await pumpPicker(tester, variant: ComposerPickerVariant.desktop);

      expect(find.byType(EmojiGridPanel), findsOneWidget);
      expect(find.text('Cảm xúc'), findsOneWidget);
      // Thanh nhóm ở đáy chỉ có ở bản desktop — mobile đã có thanh nguồn trên.
      expect(find.byIcon(Icons.flag_outlined), findsOneWidget);
    });
  });
}
