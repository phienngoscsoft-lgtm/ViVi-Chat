import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/widgets/message_context_menu.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 039 — mục "Lưu thành sticker" chỉ có ở tin ảnh tĩnh và tin sticker
/// cá nhân (FR-024). Getter trên model là nguồn sự thật cho cả menu chuột phải
/// lẫn lưới hành động mobile.
void main() {
  ChatMessage messageOf({
    required String contentType,
    Attachment? attachment,
    Sticker? sticker,
    bool isRecalled = false,
  }) => ChatMessage(
    id: 'm1',
    from: 'u1',
    to: 'u2',
    text: '',
    ts: 1700000000000,
    contentType: contentType,
    attachment: attachment,
    sticker: sticker,
    isRecalled: isRecalled,
  );

  Attachment attachmentOf(String mime) => Attachment(
    id: 'att-1',
    url: 'https://cdn.example.com/tep',
    mime: mime,
    size: 1024,
    name: 'tep',
  );

  Sticker stickerOf({required bool personal}) => Sticker(
    id: personal ? 'ps_1' : 'st_1',
    url: 'https://cdn.example.com/sticker.png',
    mime: 'image/png',
    width: 512,
    height: 512,
    personal: personal,
  );

  group('ChatMessage.isSavableAsSticker', () {
    test('Ảnh JPG → có', () {
      expect(
        messageOf(
          contentType: 'image',
          attachment: attachmentOf('image/jpeg'),
        ).isSavableAsSticker,
        isTrue,
      );
    });

    test('Sticker cá nhân → có', () {
      expect(
        messageOf(
          contentType: 'sticker',
          sticker: stickerOf(personal: true),
        ).isSavableAsSticker,
        isTrue,
      );
    });

    final notSavable = <String, ChatMessage>{
      'Sticker hệ thống': messageOf(
        contentType: 'sticker',
        sticker: stickerOf(personal: false),
      ),
      'Ảnh GIF': messageOf(
        contentType: 'image',
        attachment: attachmentOf('image/gif'),
      ),
      'Video': messageOf(
        contentType: 'video',
        attachment: attachmentOf('video/mp4'),
      ),
      'Tệp PDF': messageOf(
        contentType: 'file',
        attachment: attachmentOf('application/pdf'),
      ),
      'Ảnh đã thu hồi': messageOf(
        contentType: 'image',
        attachment: attachmentOf('image/png'),
        isRecalled: true,
      ),
      'Tin chữ': messageOf(contentType: 'text'),
    };
    notSavable.forEach((label, message) {
      test('$label → không có', () {
        expect(message.isSavableAsSticker, isFalse);
      });
    });
  });

  testWidgets('Menu chuột phải có "Lưu thành sticker" khi tin cho phép', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('vi'));
    final items = buildMessageMenuItems(
      l10n: l10n,
      isMe: false,
      isPinned: false,
      isBookmarked: false,
      isRecalled: false,
      canRecall: false,
      canForward: true,
      canSaveToMyDocuments: true,
      canCopyText: false,
      canCopyImage: true,
      canDownload: true,
      canRevealDownload: false,
      canPin: true,
      canSaveAsSticker: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Scaffold(
          body: Column(mainAxisSize: MainAxisSize.min, children: items),
        ),
      ),
    );

    expect(find.text('Lưu thành sticker'), findsOneWidget);
  });
}
