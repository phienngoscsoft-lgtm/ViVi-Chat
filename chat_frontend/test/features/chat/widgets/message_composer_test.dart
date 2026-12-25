import 'package:chat_frontend/core/theme/app_icons.dart';
import 'dart:io';

import 'package:chat_frontend/core/chat/message_limits.dart';
import 'package:chat_frontend/data/gif_repository.dart';
import 'package:chat_frontend/data/models/gif_item.dart';
import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/features/chat/emoji/chomp_emoticon.dart';
import 'package:chat_frontend/features/chat/widgets/composer_draft.dart';
import 'package:chat_frontend/features/chat/widgets/draft_attachments_preview.dart';
import 'package:chat_frontend/features/chat/widgets/gif_inline_bar.dart';
import 'package:chat_frontend/features/chat/widgets/inline_image_picker.dart';
import 'package:chat_frontend/features/chat/widgets/mention_suggestions.dart';
import 'package:chat_frontend/features/chat/widgets/message_composer.dart';
import 'package:chat_frontend/features/chat/widgets/unified_composer_picker.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/clipboard_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

/// Các nền tảng app thực sự chạy bằng bàn phím mềm. Không dùng
/// `TargetPlatformVariant.mobile()` vì nó gồm cả Fuchsia — nền tảng app không
/// build tới.
final _softKeyboardPlatforms = TargetPlatformVariant(<TargetPlatform>{
  TargetPlatform.android,
  TargetPlatform.iOS,
});

void main() {
  Future<void> pumpComposer(
    WidgetTester tester, {
    VoidCallback? onQuickLike,
    bool enabled = true,
    GlobalKey<MessageComposerState>? key,
  }) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: MessageComposer(
              key: key,
              onSend: (_, [_ = const [], _ = const [], _ = false, _]) async {},
              enabled: enabled,
              onQuickLike: onQuickLike,
              onPickSticker: (_) {},
            ),
          ),
        ),
      ),
    );
  }

  group('Nút tròn bên phải: Micro ↔ Gửi (kiểu Viber)', () {
    testWidgets('Ô rỗng → nút micro, không có nút gửi', (tester) async {
      await pumpComposer(tester, onQuickLike: () {});
      expect(find.byIcon(AppIcons.microphone), findsOneWidget);
      expect(find.byIcon(AppIcons.send), findsNothing);
    });

    testWidgets('Gõ text → micro đổi thành nút gửi', (tester) async {
      await pumpComposer(tester);
      await tester.enterText(find.byType(TextField), 'xin chào');
      await tester.pump();
      expect(find.byIcon(AppIcons.microphone), findsNothing);
      expect(find.byIcon(AppIcons.send), findsOneWidget);
    });

    testWidgets('Xoá text rỗng lại → micro trở về', (tester) async {
      await pumpComposer(tester);
      await tester.enterText(find.byType(TextField), 'xin chào');
      await tester.pump();
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(find.byIcon(AppIcons.microphone), findsOneWidget);
    });
  });

  group('Bảng chọn emoji', () {
    testWidgets('Tap emoji button -> show picker and log coordinates', (
      tester,
    ) async {
      await pumpComposer(tester, onQuickLike: () {});
      // Tap emoji button
      await tester.tap(find.byIcon(AppIcons.emoji));
      await tester.pumpAndSettle();
    });
  });

  group('Vị trí bảng chọn trên máy tính', () {
    Rect pickerRect(WidgetTester tester) =>
        tester.getRect(find.byType(UnifiedComposerPicker));

    testWidgets(
      'Mở từ nút emoji → bảng bung lên NGAY TRÊN nút, canh mép phải',
      (tester) async {
        // given — nút emoji nằm ở cuối ô soạn, sát mép phải composer
        await pumpComposer(tester, onQuickLike: () {});
        // Đo cả nút chứ không chỉ riêng glyph icon — bảng neo theo nút.
        final emojiButton = tester.getRect(
          find.ancestor(
            of: find.byIcon(AppIcons.emoji),
            matching: find.byType(IconButton),
          ),
        );

        // when
        await tester.tap(find.byIcon(AppIcons.emoji));
        await tester.pumpAndSettle();

        // then
        final picker = pickerRect(tester);
        expect(
          picker.bottom,
          lessThanOrEqualTo(emojiButton.top),
          reason: 'bảng phải nằm phía trên nút, không đè lên nút',
        );
        expect(
          picker.right,
          closeTo(emojiButton.right, 1),
          reason: 'mép phải bảng thẳng hàng với mép phải nút emoji',
        );
      },
    );

    testWidgets(
      'Mở từ nút sticker ở thanh trên → bảng canh mép trái composer',
      (tester) async {
        // Nút sticker nằm góc trên bên trái nên bảng vẫn phải bung ra bên trái
        // như cũ, không nhảy sang tận mép phải.
        await pumpComposer(tester, onQuickLike: () {});
        final composer = tester.getRect(find.byType(MessageComposer));

        await tester.tap(find.byIcon(AppIcons.sticker));
        // Không pumpAndSettle: tab sticker quay vòng chờ tải bộ sticker nên
        // khung hình không bao giờ đứng yên.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final picker = pickerRect(tester);
        expect(picker.left, closeTo(composer.left + 8, 1));
        expect(picker.bottom, lessThanOrEqualTo(composer.top));
      },
    );
  });

  group('insertReplyMention — tự tag khi trả lời trong nhóm (style Zalo)', () {
    String composerText(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    testWidgets('Ô rỗng → chèn "@Tên " và đặt con trỏ cuối', (tester) async {
      final key = GlobalKey<MessageComposerState>();
      await pumpComposer(tester, key: key);

      key.currentState!.insertReplyMention(
        userId: 'u_phien',
        displayName: 'Cháu Phiên',
      );
      await tester.pump();

      expect(composerText(tester), '@Cháu Phiên ');
      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      expect(controller.selection.baseOffset, '@Cháu Phiên '.length);
    });

    testWidgets('Ô đang có text → mention được chèn vào ĐẦU ô', (tester) async {
      final key = GlobalKey<MessageComposerState>();
      await pumpComposer(tester, key: key);
      await tester.enterText(find.byType(TextField), 'nội dung dở dang');

      key.currentState!.insertReplyMention(userId: 'u_an', displayName: 'An');
      await tester.pump();

      expect(composerText(tester), '@An nội dung dở dang');
    });

    testWidgets('Reply lại cùng người → không chèn mention trùng', (
      tester,
    ) async {
      final key = GlobalKey<MessageComposerState>();
      await pumpComposer(tester, key: key);

      key.currentState!.insertReplyMention(userId: 'u_an', displayName: 'An');
      key.currentState!.insertReplyMention(userId: 'u_an', displayName: 'An');
      await tester.pump();

      expect(composerText(tester), '@An ');
    });

    testWidgets('Đổi tin được trả lời sang người khác → thay mention auto cũ', (
      tester,
    ) async {
      final key = GlobalKey<MessageComposerState>();
      await pumpComposer(tester, key: key);

      key.currentState!.insertReplyMention(userId: 'u_an', displayName: 'An');
      key.currentState!.insertReplyMention(
        userId: 'u_binh',
        displayName: 'Bình',
      );
      await tester.pump();

      expect(composerText(tester), '@Bình ');
    });

    testWidgets('User đã tự gõ "@Tên" trong ô → không chèn thêm', (
      tester,
    ) async {
      final key = GlobalKey<MessageComposerState>();
      await pumpComposer(tester, key: key);
      await tester.enterText(find.byType(TextField), 'chào @An nhé');

      key.currentState!.insertReplyMention(userId: 'u_an', displayName: 'An');
      await tester.pump();

      expect(composerText(tester), 'chào @An nhé');
    });

    testWidgets('Tên chỉ là tiền tố tên khác ("@Ana") → vẫn chèn "@An "', (
      tester,
    ) async {
      final key = GlobalKey<MessageComposerState>();
      await pumpComposer(tester, key: key);
      await tester.enterText(find.byType(TextField), 'hỏi @Ana chưa');

      key.currentState!.insertReplyMention(userId: 'u_an', displayName: 'An');
      await tester.pump();

      expect(composerText(tester), '@An hỏi @Ana chưa');
    });
  });

  group('Gợi ý @ trong nhóm — nhận diện theo người, không theo tên', () {
    RoomMember member(String userId, String username, String displayName) =>
        RoomMember(
          userId: userId,
          username: username,
          displayName: displayName,
          avatar: null,
          role: 'MEMBER',
          joinedAt: DateTime(2026),
        );

    final kien = member('u_kien', 'kien', 'Phạm Thái Kiên');
    // Hai người khác nhau trùng tên hiển thị — chỉ phân biệt bằng username.
    final huongA = member('u_huong_a', 'huong.a', 'Hoàng Thị Hương');
    final huongB = member('u_huong_b', 'huong.b', 'Hoàng Thị Hương');

    late List<({String text, List<String> mentionedUserIds})> sent;

    setUp(() => sent = []);

    Future<GlobalKey<MessageComposerState>> pumpGroupComposer(
      WidgetTester tester, {
      required List<RoomMember> members,
    }) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey<MessageComposerState>();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: MessageComposer(
                  key: key,
                  onSend:
                      (
                        text, [
                        _ = const [],
                        mentionedUserIds = const [],
                        _ = false,
                        _,
                      ]) async {
                        sent.add((
                          text: text,
                          mentionedUserIds: mentionedUserIds,
                        ));
                      },
                  enabled: true,
                  roomMembers: members,
                ),
              ),
            ),
          ),
        ),
      );
      return key;
    }

    Finder suggestion(String text) => find.descendant(
      of: find.byType(MentionSuggestionsPopover),
      matching: find.text(text),
    );

    TextEditingController composer(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!;

    /// Gõ thêm [typed] vào cuối ô rồi chọn dòng gợi ý có username [username].
    Future<void> typeAndPick(
      WidgetTester tester,
      String typed,
      String username,
    ) async {
      await tester.enterText(
        find.byType(TextField),
        '${composer(tester).text}$typed',
      );
      await tester.pump();
      await tester.tap(suggestion('@$username'));
      await tester.pump();
    }

    Future<void> send(WidgetTester tester) async {
      // Nút gửi chỉ thay nút Like sau khi khung soạn vẽ lại với text mới.
      await tester.pump();
      await tester.tap(find.byIcon(AppIcons.send));
      await tester.pump();
    }

    testWidgets('Người đã được tag trong ô soạn → ẩn khỏi danh sách gợi ý', (
      tester,
    ) async {
      await pumpGroupComposer(tester, members: [kien, huongA]);

      await typeAndPick(tester, '@Hoàng', 'huong.a');
      await tester.enterText(
        find.byType(TextField),
        '${composer(tester).text}@',
      );
      await tester.pump();

      expect(suggestion('Phạm Thái Kiên'), findsOneWidget);
      expect(
        suggestion('@huong.a'),
        findsNothing,
        reason: 'Hương đã được tag ở đầu tin, chọn lại sẽ thành tag trùng',
      );
    });

    testWidgets('Đang gõ tay đủ tên một người → người đó vẫn còn trong gợi ý', (
      tester,
    ) async {
      await pumpGroupComposer(tester, members: [kien, huongA]);

      await tester.enterText(find.byType(TextField), '@Phạm Thái Kiên');
      await tester.pump();

      expect(suggestion('Phạm Thái Kiên'), findsOneWidget);
    });

    testWidgets('Dòng gợi ý hiện username để phân biệt hai người trùng tên', (
      tester,
    ) async {
      await pumpGroupComposer(tester, members: [huongA, huongB]);

      await tester.enterText(find.byType(TextField), '@Hoàng');
      await tester.pump();

      expect(suggestion('@huong.a'), findsOneWidget);
      expect(suggestion('@huong.b'), findsOneWidget);
    });

    testWidgets(
      'Tag Hương A → Hương B (trùng tên) vẫn còn trong gợi ý, gửi đi nhắc đúng cả 2',
      (tester) async {
        await pumpGroupComposer(tester, members: [huongA, huongB]);

        await typeAndPick(tester, '@Hoàng', 'huong.a');
        await tester.enterText(
          find.byType(TextField),
          '${composer(tester).text}@Hoàng',
        );
        await tester.pump();
        expect(suggestion('@huong.a'), findsNothing);
        expect(suggestion('@huong.b'), findsOneWidget);

        await tester.tap(suggestion('@huong.b'));
        await tester.pump();
        await send(tester);

        expect(sent.single.text, '<@u_huong_a> <@u_huong_b>');
        expect(sent.single.mentionedUserIds, ['u_huong_a', 'u_huong_b']);
      },
    );

    testWidgets(
      'Chọn Hương B từ gợi ý → chỉ Hương B được nhắc, không phải cả 2',
      (tester) async {
        await pumpGroupComposer(tester, members: [huongA, huongB]);

        await typeAndPick(tester, '@Hoàng', 'huong.b');
        await tester.enterText(
          find.byType(TextField),
          '${composer(tester).text}họp nhé',
        );
        await send(tester);

        expect(sent.single.mentionedUserIds, ['u_huong_b']);
        expect(sent.single.text, '<@u_huong_b> họp nhé');
      },
    );

    testWidgets(
      'Gõ thêm chữ phía trước mention đã chọn → vẫn nhắc đúng người',
      (tester) async {
        await pumpGroupComposer(tester, members: [huongA, huongB]);
        await typeAndPick(tester, '@Hoàng', 'huong.b');

        await tester.enterText(
          find.byType(TextField),
          'Chị ơi ${composer(tester).text}',
        );
        await send(tester);

        expect(sent.single.text, 'Chị ơi <@u_huong_b>');
        expect(sent.single.mentionedUserIds, ['u_huong_b']);
      },
    );

    testWidgets('Gõ tay tên bị trùng → gửi đi không nhắc ai', (tester) async {
      await pumpGroupComposer(tester, members: [huongA, huongB]);

      await tester.enterText(find.byType(TextField), '@Hoàng Thị Hương ơi');
      await send(tester);

      expect(sent.single.text, '@Hoàng Thị Hương ơi');
      expect(sent.single.mentionedUserIds, isEmpty);
    });

    testWidgets('Gõ tay tag cùng một người 2 lần liền nhau → gửi đi còn 1', (
      tester,
    ) async {
      await pumpGroupComposer(tester, members: [kien]);

      await tester.enterText(
        find.byType(TextField),
        '@Phạm Thái Kiên @Phạm Thái Kiên trưa nay họp',
      );
      await send(tester);

      expect(sent.single.text, '<@u_kien> trưa nay họp');
    });

    testWidgets(
      'Trả lời tin Hương B (có người trùng tên) → nhắc đúng Hương B',
      (tester) async {
        final key = await pumpGroupComposer(tester, members: [huongA, huongB]);

        key.currentState!.insertReplyMention(
          userId: 'u_huong_b',
          displayName: 'Hoàng Thị Hương',
        );
        await tester.pump();
        await send(tester);

        expect(sent.single.mentionedUserIds, ['u_huong_b']);
      },
    );

    testWidgets(
      'Đã gõ tay tên trùng rồi trả lời tin Hương B → vẫn chèn mention cho Hương B',
      (tester) async {
        final key = await pumpGroupComposer(tester, members: [huongA, huongB]);
        await tester.enterText(find.byType(TextField), '@Hoàng Thị Hương ơi');

        key.currentState!.insertReplyMention(
          userId: 'u_huong_b',
          displayName: 'Hoàng Thị Hương',
        );
        await tester.pump();

        expect(composer(tester).text, '@Hoàng Thị Hương @Hoàng Thị Hương ơi');
      },
    );
  });

  group('Chế độ tìm GIF bằng lệnh @GIF', () {
    late _MockGifRepository gifRepository;
    late List<String> sentTexts;

    setUp(() {
      gifRepository = _MockGifRepository();
      sentTexts = [];
      when(
        () => gifRepository.trending(page: any(named: 'page')),
      ).thenAnswer((_) async => GifPage.empty);
      when(
        () => gifRepository.search(any(), page: any(named: 'page')),
      ).thenAnswer((_) async => GifPage.empty);
    });

    /// Composer ở bố cục hẹp — dải GIF chỉ tồn tại ở đây.
    Future<void> pumpNarrowComposer(
      WidgetTester tester, {
      bool supportsGif = true,
    }) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [gifRepositoryProvider.overrideWithValue(gifRepository)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: MessageComposer(
                  onSend:
                      (text, [_ = const [], _ = const [], _ = false, _]) async {
                        sentTexts.add(text);
                      },
                  enabled: true,
                  onPickGif: supportsGif ? (_) {} : null,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('Gõ "@GIF " → hiện dải GIF và nút thoát thay cụm nút phải', (
      tester,
    ) async {
      await pumpNarrowComposer(tester);

      await tester.enterText(find.byType(TextField), '@GIF ');
      await tester.pump();

      expect(find.byType(GifInlineBar), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(find.byIcon(AppIcons.send), findsNothing);
    });

    testWidgets('Gõ "@gift" (từ thường bắt đầu bằng @gif) → vẫn là tin nhắn', (
      tester,
    ) async {
      await pumpNarrowComposer(tester);

      await tester.enterText(find.byType(TextField), '@gift');
      await tester.pump();

      expect(find.byType(GifInlineBar), findsNothing);
      expect(find.byIcon(AppIcons.send), findsOneWidget);
    });

    testWidgets('Gõ tiếp sau lệnh → dải GIF nhận đúng từ khoá tìm', (
      tester,
    ) async {
      await pumpNarrowComposer(tester);

      await tester.enterText(find.byType(TextField), '@GIF mèo cười');
      await tester.pump();

      final bar = tester.widget<GifInlineBar>(find.byType(GifInlineBar));
      expect(bar.query, 'mèo cười');
    });

    testWidgets('Bấm nút thoát → xoá lệnh và ẩn dải GIF', (tester) async {
      await pumpNarrowComposer(tester);
      await tester.enterText(find.byType(TextField), '@GIF hello');
      await tester.pump();

      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();

      expect(find.byType(GifInlineBar), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
    });

    testWidgets('Nhấn gửi khi đang ở chế độ GIF → không gửi lệnh thành tin', (
      tester,
    ) async {
      await pumpNarrowComposer(tester);
      await tester.enterText(find.byType(TextField), '@GIF hello');
      await tester.pump();

      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();

      expect(sentTexts, isEmpty);
    });

    testWidgets('Ngữ cảnh không hỗ trợ GIF → lệnh chỉ là văn bản thường', (
      tester,
    ) async {
      await pumpNarrowComposer(tester, supportsGif: false);

      await tester.enterText(find.byType(TextField), '@GIF hello');
      await tester.pump();

      expect(find.byType(GifInlineBar), findsNothing);
    });
  });

  group('Lưới chọn ảnh (mobile) — gửi kèm chữ đang gõ', () {
    const photoChannel = MethodChannel('com.fluttercandies/photo_manager');
    final photo = ClipboardFile(
      bytes: Uint8List.fromList([1, 2, 3]),
      name: 'a.jpg',
      mimeType: 'image/jpeg',
    );

    /// Mở lưới chọn ảnh sau khi gõ [text]; trả về các lượt gửi nhận được.
    Future<List<(String, List<ClipboardFile>)>> openPickerWithText(
      WidgetTester tester,
      String text,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(photoChannel, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(photoChannel, null));
      final sent = <(String, List<ClipboardFile>)>[];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: MessageComposer(
                  onSend:
                      (
                        text, [
                        files = const <ClipboardFile>[],
                        _ = const [],
                        _ = false,
                        _,
                      ]) async => sent.add((text, files)),
                  enabled: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await tester.tap(find.byIcon(AppIcons.image));
      await tester.pump();
      return sent;
    }

    Future<void> sendPhoto(WidgetTester tester) async {
      final picker = tester.widget<InlineImagePicker>(
        find.byType(InlineImagePicker),
      );
      await picker.onSendImages([photo]);
      await tester.pump();
    }

    testWidgets('Đã gõ chữ → chữ đi cùng ảnh trong một lượt, ô soạn trống', (
      tester,
    ) async {
      final sent = await openPickerWithText(tester, 'ảnh sáng nay');

      await sendPhoto(tester);

      expect(sent, hasLength(1));
      expect(sent.single.$1, 'ảnh sáng nay');
      expect(sent.single.$2, [photo]);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, isEmpty);
      expect(find.byType(InlineImagePicker), findsNothing);
    });

    testWidgets('Chưa gõ gì → gửi ảnh không kèm chữ', (tester) async {
      final sent = await openPickerWithText(tester, '');

      await sendPhoto(tester);

      expect(sent.single.$1, isEmpty);
      expect(sent.single.$2, [photo]);
    });
  });

  // Shift+Enter chỉ có nghĩa trên máy có bàn phím vật lý; mobile dùng Enter
  // để xuống dòng (xem group "Phím Enter"). flutter_test mặc định giả lập
  // Android nên các test dưới đây phải khai báo variant desktop.
  group('Lưới tiện ích (mobile) — nhãn ô gửi tệp và thư viện', () {
    testWidgets(
      'Ô gửi tệp ghi "File", ô thư viện ghi "Ảnh/Video" thay cho "Tài liệu"/"Gửi ảnh"',
      (tester) async {
        // Khách cần gửi video không nghĩ tới ô "Tài liệu", còn ô "Gửi ảnh"
        // trước đây không có video → nhãn phải nói đúng thứ chọn được.
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('vi'),
              home: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: MessageComposer(
                    onSend:
                        (
                          _, [
                          _ = const [],
                          _ = const [],
                          _ = false,
                          _,
                        ]) async {},
                    enabled: true,
                    onPickFile: () {},
                    onPickImages: () {},
                  ),
                ),
              ),
            ),
          ),
        );

        // when — mở lưới tiện ích
        await tester.tap(find.byIcon(AppIcons.more));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // then
        expect(find.text('File'), findsOneWidget);
        expect(find.text('Ảnh/Video'), findsOneWidget);
        expect(find.text('Tài liệu'), findsNothing);
        expect(find.text('Gửi ảnh'), findsNothing);
      },
    );
  });

  group('Shift+Enter — xuống dòng thay vì gửi', () {
    String composerText(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    Future<void> pressShiftEnter(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
    }

    testWidgets(
      'Shift+Enter → chèn xuống dòng vào ô soạn',
      (tester) async {
        await pumpComposer(tester);
        await tester.enterText(find.byType(TextField), 'dòng 1');
        await tester.showKeyboard(find.byType(TextField));

        await pressShiftEnter(tester);

        expect(composerText(tester), 'dòng 1\n');
      },
      variant: TargetPlatformVariant.desktop(),
    );

    testWidgets(
      'Shift+Enter giữa text → xuống dòng tại vị trí con trỏ',
      (tester) async {
        await pumpComposer(tester);
        await tester.enterText(find.byType(TextField), 'abcd');
        await tester.showKeyboard(find.byType(TextField));
        final controller = tester
            .widget<TextField>(find.byType(TextField))
            .controller!;
        controller.selection = const TextSelection.collapsed(offset: 2);
        await tester.pump();

        await pressShiftEnter(tester);

        expect(composerText(tester), 'ab\ncd');
        expect(controller.selection.baseOffset, 3);
      },
      variant: TargetPlatformVariant.desktop(),
    );
  });

  group('Phím Enter — bàn phím mềm xuống dòng, bàn phím vật lý gửi', () {
    late List<String> sentTexts;

    setUp(() => sentTexts = []);

    Future<void> pumpCapturingComposer(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: MessageComposer(
                onSend:
                    (text, [_ = const [], _ = const [], _ = false, _]) async {
                      sentTexts.add(text);
                    },
                enabled: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    TextInputAction? inputAction(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).textInputAction;

    testWidgets(
      'Mobile → phím Enter của bàn phím là xuống dòng, không phải gửi',
      (tester) async {
        await pumpCapturingComposer(tester);
        expect(inputAction(tester), TextInputAction.newline);
      },
      variant: _softKeyboardPlatforms,
    );

    testWidgets(
      'Mobile → nhấn Enter không gửi tin (gửi bằng nút gửi)',
      (tester) async {
        await pumpCapturingComposer(tester);
        await tester.enterText(find.byType(TextField), 'xin chào');
        await tester.showKeyboard(find.byType(TextField));

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();

        expect(sentTexts, isEmpty);
      },
      variant: _softKeyboardPlatforms,
    );

    testWidgets('Mobile → tap nút gửi vẫn gửi được tin', (tester) async {
      await pumpCapturingComposer(tester);
      await tester.enterText(find.byType(TextField), 'xin chào');
      await tester.pump();

      await tester.tap(find.byIcon(AppIcons.send));
      await tester.pump();

      expect(sentTexts, ['xin chào']);
    }, variant: _softKeyboardPlatforms);

    testWidgets(
      'Desktop → giữ Enter = gửi (không đổi thói quen cũ)',
      (tester) async {
        await pumpCapturingComposer(tester);
        await tester.enterText(find.byType(TextField), 'xin chào');
        await tester.showKeyboard(find.byType(TextField));

        expect(inputAction(tester), TextInputAction.send);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();

        expect(sentTexts, ['xin chào']);
      },
      variant: TargetPlatformVariant.desktop(),
    );
  });

  group('Emoticon → emoji khi gõ (style Zalo/Viber)', () {
    late List<String> sentTexts;

    setUp(() => sentTexts = []);

    String composerText(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    Future<void> pumpCapturingComposer(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: MessageComposer(
                onSend:
                    (text, [_ = const [], _ = const [], _ = false, _]) async {
                      sentTexts.add(text);
                    },
                enabled: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('Gõ `:D` → ô soạn hiện 😄 ngay', (tester) async {
      await pumpCapturingComposer(tester);

      await tester.enterText(find.byType(TextField), ':D');
      await tester.pump();

      expect(composerText(tester), '😄');
    });

    testWidgets('Gõ `:)` rồi dấu cách → chốt thành 🙂', (tester) async {
      await pumpCapturingComposer(tester);

      await tester.enterText(find.byType(TextField), 'chào :) ');
      await tester.pump();

      expect(composerText(tester), 'chào 🙂 ');
    });

    testWidgets('Gõ `:)` → ô soạn hiện 🙂 ngay, gửi đi cũng là 🙂', (
      tester,
    ) async {
      await pumpCapturingComposer(tester);
      await tester.enterText(find.byType(TextField), 'hí hí :)');
      await tester.pump();
      expect(composerText(tester), 'hí hí 🙂');

      await tester.tap(find.byIcon(AppIcons.send));
      await tester.pump();

      expect(sentTexts, ['hí hí 🙂']);
    });

    testWidgets('Gõ tiếp `)` sau 🙂 → nâng thành 😆 (`:))`)', (tester) async {
      await pumpCapturingComposer(tester);
      await tester.enterText(find.byType(TextField), 'vui :)');
      await tester.pump();
      expect(composerText(tester), 'vui 🙂');

      await tester.enterText(
        find.byType(TextField),
        '${composerText(tester)})',
      );
      await tester.pump();

      expect(composerText(tester), 'vui 😆');
    });

    testWidgets('Gõ `:v` → ô soạn vẽ biểu tượng, gửi đi vẫn là chữ `:v`', (
      tester,
    ) async {
      await pumpCapturingComposer(tester);
      await tester.enterText(find.byType(TextField), 'haha :v');
      await tester.pump();
      expect(find.byType(ChompEmoticon), findsOneWidget);

      await tester.tap(find.byIcon(AppIcons.send));
      await tester.pump();

      expect(sentTexts, ['haha :v']);
    });

    testWidgets('Đường link `http://` không bị đổi thành emoji', (
      tester,
    ) async {
      await pumpCapturingComposer(tester);

      await tester.enterText(find.byType(TextField), 'xem http://a.com nhé');
      await tester.pump();

      expect(composerText(tester), 'xem http://a.com nhé');
    });
  });

  group('Giới hạn độ dài tin nhắn', () {
    String composerText(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    /// Toast "chạm trần" tự tắt sau ~2s; xả timer để test không báo pending.
    Future<void> letToastExpire(WidgetTester tester) =>
        tester.pump(const Duration(seconds: 3));

    testWidgets('Dán text vượt 4000 ký tự → cắt còn đúng 4000', (tester) async {
      await pumpComposer(tester);

      await tester.enterText(
        find.byType(TextField),
        'a' * (kMessageTextMaxLength + 500),
      );
      await tester.pump();

      expect(composerText(tester).length, kMessageTextMaxLength);
      await letToastExpire(tester);
    });

    testWidgets('Chạm trần 4000 ký tự → hiện toast báo giới hạn', (
      tester,
    ) async {
      await pumpComposer(tester);

      await tester.enterText(
        find.byType(TextField),
        'a' * (kMessageTextMaxLength + 1),
      );
      await tester.pump();

      expect(find.text('Tin nhắn tối đa 4000 ký tự'), findsOneWidget);
      await letToastExpire(tester);
    });

    testWidgets('Text còn xa ngưỡng → không hiện bộ đếm ký tự', (tester) async {
      await pumpComposer(tester);

      await tester.enterText(find.byType(TextField), 'xin chào');
      await tester.pump();

      expect(find.textContaining('/$kMessageTextMaxLength'), findsNothing);
    });

    testWidgets('Text vào vùng cảnh báo (còn ≤ 200 ký tự) → hiện bộ đếm', (
      tester,
    ) async {
      await pumpComposer(tester);
      final nearLimitLength =
          kMessageTextMaxLength - kMessageTextCounterThreshold + 50;

      await tester.enterText(find.byType(TextField), 'a' * nearLimitLength);
      await tester.pump();

      expect(
        find.text('$nearLimitLength/$kMessageTextMaxLength'),
        findsOneWidget,
      );
    });
  });

  group(
    'Ctrl+V — dán ảnh/tệp copy từ hệ điều hành (desktop)',
    () {
      const pasteboardChannel = MethodChannel('pasteboard');
      late Directory tempDir;
      String? clipboardText;

      String composerText(WidgetTester tester) =>
          tester.widget<TextField>(find.byType(TextField)).controller!.text;

      List<ClipboardFile> draftFiles(WidgetTester tester) => tester
          .widget<DraftAttachmentsPreview>(find.byType(DraftAttachmentsPreview))
          .files;

      /// Giả lập clipboard hệ điều hành cho cả hai kênh mà composer đọc: tệp
      /// (plugin `pasteboard`) và text (kênh platform của Flutter).
      void mockSystemClipboard(
        WidgetTester tester, {
        List<String> filePaths = const [],
        String? text,
      }) {
        clipboardText = text;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          pasteboardChannel,
          (call) async => call.method == 'files' ? filePaths : null,
        );
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => call.method == 'Clipboard.getData'
              ? {'text': clipboardText}
              : null,
        );
      }

      /// Gõ Ctrl+V trong [WidgetTester.runAsync]: đọc tệp trong clipboard chạm
      /// đĩa thật, mà Future IO thật không bao giờ hoàn tất trong đồng hồ giả
      /// của `testWidgets`.
      Future<void> pressCtrlV(WidgetTester tester) async {
        await tester.tap(find.byType(TextField));
        await tester.pump();
        await tester.runAsync(() async {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();
      }

      setUp(() {
        tempDir = Directory.systemTemp.createTempSync('composer_paste_test');
      });

      tearDown(() {
        tempDir.deleteSync(recursive: true);
      });

      testWidgets(
        'Copy tệp ở Explorer/Finder → tệp vào dải đính kèm, ô soạn giữ nguyên',
        (tester) async {
          // given — người dùng đã copy một tệp PDF ngoài hệ điều hành
          final document = File('${tempDir.path}/bao-gia.pdf')
            ..writeAsBytesSync([1, 2, 3]);
          await pumpComposer(tester);
          mockSystemClipboard(tester, filePaths: [document.path]);

          // when
          await pressCtrlV(tester);

          // then
          expect(draftFiles(tester).single.name, 'bao-gia.pdf');
          expect(
            composerText(tester),
            isEmpty,
            reason: 'Đường dẫn tệp không được rơi vào ô soạn tin',
          );
        },
      );

      testWidgets(
        'Hội thoại khác mở chồng lên rồi đóng → dán tệp vào khung soạn bên '
        'dưới vẫn nhận',
        (tester) async {
          // given — bấm thông báo mở hội thoại B chồng lên A: hai khung soạn
          // cùng sống, khung của B dựng sau. Rồi B đóng, chỉ còn khung của A.
          // Tệp không phải ảnh: dải đính kèm không phải giải mã bytes giả.
          final document = File('${tempDir.path}/hop-dong.pdf')
            ..writeAsBytesSync([1, 2, 3]);
          await pumpComposer(tester);
          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator),
          );
          navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                body: MessageComposer(
                  onSend:
                      (_, [_ = const [], _ = const [], _ = false, _]) async {},
                  enabled: true,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          navigator.pop();
          await tester.pumpAndSettle();
          mockSystemClipboard(tester, filePaths: [document.path]);

          // when
          await pressCtrlV(tester);

          // then — tệp không được rơi vào khung soạn đã đóng
          expect(draftFiles(tester).single.name, 'hop-dong.pdf');
        },
      );

      testWidgets('Clipboard chỉ có text → dán text như bình thường', (
        tester,
      ) async {
        await pumpComposer(tester);
        mockSystemClipboard(tester, text: 'chào bạn');

        await pressCtrlV(tester);

        expect(composerText(tester), 'chào bạn');
        expect(find.byType(DraftAttachmentsPreview), findsNothing);
      });

      /// Bấm chuột phải vào ô soạn rồi chọn "Dán" (chạy với đồng hồ thật vì
      /// đọc tệp trong clipboard chạm đĩa, như [pressCtrlV]).
      Future<void> pasteFromContextMenu(WidgetTester tester) async {
        await tester.tap(find.byType(TextField), buttons: kSecondaryButton);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(find.text('Dán'));
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();
      }

      testWidgets(
        'Clipboard chỉ có tệp, ô soạn trống → chuột phải chọn "Dán" đưa tệp '
        'vào khung chờ gửi',
        (tester) async {
          final document = File('${tempDir.path}/bao-gia.pdf')
            ..writeAsBytesSync([1, 2, 3]);
          await pumpComposer(tester);
          mockSystemClipboard(tester, filePaths: [document.path]);

          await pasteFromContextMenu(tester);

          expect(draftFiles(tester).single.name, 'bao-gia.pdf');
          expect(find.text('Dán'), findsNothing, reason: 'Menu phải đóng lại');
        },
        variant: TargetPlatformVariant.desktop(),
      );

      testWidgets(
        'Clipboard chỉ có chữ → chuột phải chọn "Dán" chèn chữ',
        (tester) async {
          await pumpComposer(tester);
          mockSystemClipboard(tester, text: 'chào bạn');

          await pasteFromContextMenu(tester);

          expect(composerText(tester), 'chào bạn');
          expect(find.byType(DraftAttachmentsPreview), findsNothing);
        },
        variant: TargetPlatformVariant.desktop(),
      );

      testWidgets(
        'Dán text khi con trỏ đang ở cuối câu → chèn tiếp, không ghi đè',
        (tester) async {
          await pumpComposer(tester);
          await tester.enterText(find.byType(TextField), 'xin ');
          await tester.pump();
          mockSystemClipboard(tester, text: 'chào');

          await pressCtrlV(tester);

          expect(composerText(tester), 'xin chào');
        },
      );

      testWidgets('Dán text vượt trần 4000 ký tự → cắt đúng trần', (
        tester,
      ) async {
        await pumpComposer(tester);
        mockSystemClipboard(tester, text: 'a' * (kMessageTextMaxLength + 100));

        await pressCtrlV(tester);

        expect(composerText(tester).length, kMessageTextMaxLength);
        await tester.pump(const Duration(seconds: 3));
      });
    },
    skip: kIsWeb ? 'Web dán tệp qua sự kiện paste của trình duyệt' : null,
  );

  group('Nháp theo từng hội thoại', () {
    late ComposerDraftStore drafts;
    late List<String> sentTexts;
    late int typingSignals;

    setUp(() {
      drafts = ComposerDraftStore();
      sentTexts = [];
      typingSignals = 0;
    });

    String composerText(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    /// Dựng khung soạn của hội thoại [conversationId]. Gọi lại với hội thoại
    /// khác thì khung soạn cũ bị huỷ và khung mới được dựng — đúng như màn chat
    /// làm khi người dùng bấm sang hội thoại khác ở bố cục rộng.
    Future<void> openConversation(
      WidgetTester tester,
      String conversationId,
    ) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: Scaffold(
              body: MessageComposer(
                key: ValueKey(conversationId),
                draftStore: drafts,
                draftKey: conversationId,
                onSend:
                    (text, [_ = const [], _ = const [], _ = false, _]) async {
                      sentTexts.add(text);
                    },
                enabled: true,
                onTyping: () => typingSignals++,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('Đang gõ dở cho An rồi sang Bình → khung soạn của Bình trống', (
      tester,
    ) async {
      await openConversation(tester, 'u_an');
      await tester.enterText(find.byType(TextField), 'gửi riêng cho An');
      await tester.pump();

      await openConversation(tester, 'u_binh');

      expect(
        composerText(tester),
        isEmpty,
        reason: 'Chữ soạn cho An không được đi theo sang Bình',
      );
    });

    testWidgets('Quay lại An → chữ đang gõ dở được trả lại', (tester) async {
      await openConversation(tester, 'u_an');
      await tester.enterText(find.byType(TextField), 'gửi riêng cho An');
      await tester.pump();
      await openConversation(tester, 'u_binh');

      await openConversation(tester, 'u_an');

      expect(composerText(tester), 'gửi riêng cho An');
      expect(
        find.byIcon(AppIcons.send),
        findsOneWidget,
        reason: 'Có nháp thì nút gửi phải sẵn, không phải nút 👍',
      );
    });

    testWidgets('Tệp đính kèm chưa gửi cũng ở lại với hội thoại của nó', (
      tester,
    ) async {
      // given — An có một tệp đính kèm đang chờ gửi
      drafts.save(
        'u_an',
        ComposerDraft(
          text: '',
          files: [
            ClipboardFile(
              bytes: Uint8List.fromList([1, 2, 3]),
              name: 'hop-dong.pdf',
              mimeType: 'application/pdf',
            ),
          ],
          mentions: const [],
        ),
      );
      await openConversation(tester, 'u_an');
      expect(find.byType(DraftAttachmentsPreview), findsOneWidget);

      // when
      await openConversation(tester, 'u_binh');

      // then
      expect(find.byType(DraftAttachmentsPreview), findsNothing);
      await openConversation(tester, 'u_an');
      final restoredFiles = tester
          .widget<DraftAttachmentsPreview>(find.byType(DraftAttachmentsPreview))
          .files;
      expect(restoredFiles.single.name, 'hop-dong.pdf');
    });

    testWidgets('Trả lại nháp không báo "đang gõ" sang đối phương', (
      tester,
    ) async {
      await openConversation(tester, 'u_an');
      await tester.enterText(find.byType(TextField), 'gõ dở');
      await tester.pump();
      await openConversation(tester, 'u_binh');
      typingSignals = 0;

      await openConversation(tester, 'u_an');

      expect(composerText(tester), 'gõ dở');
      expect(typingSignals, 0);
    });

    testWidgets(
      'Đã gửi tin rồi mới rời hội thoại → quay lại khung soạn trống',
      (tester) async {
        await openConversation(tester, 'u_an');
        await tester.enterText(find.byType(TextField), 'đã gửi rồi');
        await tester.pump();
        await tester.tap(find.byIcon(AppIcons.send));
        await tester.pump();
        expect(sentTexts, ['đã gửi rồi']);

        await openConversation(tester, 'u_binh');
        await openConversation(tester, 'u_an');

        expect(composerText(tester), isEmpty);
      },
    );
  });
}

class _MockGifRepository extends Mock implements GifRepository {}
