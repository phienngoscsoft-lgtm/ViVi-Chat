import 'package:chat_frontend/features/chat/widgets/message_context_menu.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Menu chuột phải chỉ bày ra những hành động tin nhắn thật sự làm được.
///
/// Hai mục copy là chỗ dễ sai nhất: ảnh gửi trần không có chữ nào để chép, còn
/// tin chữ thì không có ảnh — bày cả hai lúc nào cũng như nhau khiến người dùng
/// bấm vào một thao tác không xảy ra gì.
void main() {
  late AppLocalizations l10n;

  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('vi'));
  });

  /// Dựng menu rồi trả về danh sách nhãn đọc được, theo đúng thứ tự hiển thị.
  Future<List<String>> menuLabels(
    WidgetTester tester, {
    required bool canCopyText,
    required bool canCopyImage,
    bool canDownload = false,
  }) async {
    final items = buildMessageMenuItems(
      l10n: l10n,
      isMe: true,
      isPinned: false,
      isBookmarked: false,
      isRecalled: false,
      canRecall: false,
      canForward: true,
      canSaveToMyDocuments: true,
      canCopyText: canCopyText,
      canCopyImage: canCopyImage,
      canDownload: canDownload,
      canRevealDownload: false,
      canPin: true,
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

    return tester
        .widgetList<Text>(find.byType(Text))
        .map((text) => text.data ?? '')
        .toList();
  }

  testWidgets('Tin ảnh có lời nhắn kèm → có cả hai mục copy', (tester) async {
    final labels = await menuLabels(
      tester,
      canCopyText: true,
      canCopyImage: true,
      canDownload: true,
    );

    expect(labels, containsAll(['Copy hình ảnh', 'Copy tin nhắn']));
  });

  testWidgets('Ảnh gửi trần (không lời nhắn) → bỏ "Copy tin nhắn"', (
    tester,
  ) async {
    final labels = await menuLabels(
      tester,
      canCopyText: false,
      canCopyImage: true,
      canDownload: true,
    );

    expect(labels, contains('Copy hình ảnh'));
    expect(labels, isNot(contains('Copy tin nhắn')));
  });

  testWidgets('Tin chữ thuần → bỏ "Copy hình ảnh"', (tester) async {
    final labels = await menuLabels(
      tester,
      canCopyText: true,
      canCopyImage: false,
    );

    expect(labels, contains('Copy tin nhắn'));
    expect(labels, isNot(contains('Copy hình ảnh')));
  });

  testWidgets('Nhóm nội dung rỗng hẳn → không để lại hai kẻ chia liền nhau', (
    tester,
  ) async {
    // Sticker: không chữ, không ảnh copy được, không tệp để tải.
    final items = buildMessageMenuItems(
      l10n: l10n,
      isMe: true,
      isPinned: false,
      isBookmarked: false,
      isRecalled: false,
      canRecall: false,
      canForward: true,
      canSaveToMyDocuments: true,
      canCopyText: false,
      canCopyImage: false,
      canDownload: false,
      canRevealDownload: false,
      canPin: true,
    );

    for (int i = 1; i < items.length; i++) {
      expect(
        items[i] is Divider && items[i - 1] is Divider,
        isFalse,
        reason: 'Hai kẻ chia liền nhau ở vị trí ${i - 1}–$i',
      );
    }
  });
}
