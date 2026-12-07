import 'package:chat_frontend/data/bookmark_repository.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Menu chuột phải trong trình xem ảnh (kiểu Zalo PC).
///
/// Mỗi mục chỉ có mặt khi ngữ cảnh làm được: mở từ kho lưu trữ thì không có
/// hội thoại để nhảy về hay để xoá, ảnh của người khác thì không thu hồi được.
class _MockMessageRepository extends Mock implements MessageRepository {}

class _MockBookmarkRepository extends Mock implements BookmarkRepository {}

void main() {
  const channel = 'chat:dm:me_peer';
  const myId = 'me';

  MediaGalleryItem itemOf({
    required String senderId,
    String messageId = 'm1',
    DateTime? ts,
  }) => MediaGalleryItem(
    messageId: messageId,
    senderId: senderId,
    senderName: 'Chú Thường',
    attachment: const Attachment(
      id: 'att-1',
      url: 'https://cdn.test/1.png',
      mime: 'image/png',
      size: 1024,
    ),
    ts: ts ?? DateTime.now(),
  );

  /// Mở viewer rồi chuột phải vào giữa ảnh; trả về nhãn các mục của menu.
  Future<List<String>> openMenu(
    WidgetTester tester, {
    required List<MediaGalleryItem> items,
    bool withConversation = true,
    bool withJumpToMessage = true,
  }) async {
    final container = ProviderContainer(
      overrides: [
        messageRepositoryProvider.overrideWithValue(_MockMessageRepository()),
        bookmarkRepositoryProvider.overrideWithValue(_MockBookmarkRepository()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => MediaViewer.openGallery(
                  context,
                  items: items,
                  initialIndex: 0,
                  reactions: withConversation
                      ? MediaViewerReactions(
                          channel: channel,
                          myUserId: myId,
                          usersOf: (_) => const [],
                        )
                      : null,
                  onViewOriginalMessage: withJumpToMessage ? (_) {} : null,
                ),
                child: const Text('mở ảnh'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở ảnh'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pump();

    return tester
        .widgetList<Text>(find.byType(Text))
        .map((text) => text.data ?? '')
        .where((label) => label != 'mở ảnh')
        .toList();
  }

  testWidgets('Ảnh của mình, còn trong 24 giờ → menu đủ 6 mục kiểu Zalo', (
    tester,
  ) async {
    final labels = await openMenu(
      tester,
      items: [
        itemOf(senderId: myId),
        itemOf(senderId: myId, messageId: 'm2'),
      ],
    );

    expect(
      labels,
      containsAll([
        'Copy hình ảnh',
        'Chia sẻ',
        'Xem tin nhắn gốc',
        'Lưu về máy',
        'Xoá chỉ ở phía tôi',
        'Thu hồi',
      ]),
    );
  });

  testWidgets('Ảnh của người khác → không có mục thu hồi', (tester) async {
    final labels = await openMenu(
      tester,
      items: [
        itemOf(senderId: 'peer'),
        itemOf(senderId: 'peer', messageId: 'm2'),
      ],
    );

    expect(labels, contains('Xoá chỉ ở phía tôi'));
    expect(labels, isNot(contains('Thu hồi')));
  });

  testWidgets('Ảnh của mình nhưng đã quá 24 giờ → không thu hồi được nữa', (
    tester,
  ) async {
    final labels = await openMenu(
      tester,
      items: [
        itemOf(
          senderId: myId,
          ts: DateTime.now().subtract(const Duration(hours: 25)),
        ),
        itemOf(senderId: myId, messageId: 'm2'),
      ],
    );

    expect(labels, isNot(contains('Thu hồi')));
  });

  testWidgets('Mở ngoài ngữ cảnh hội thoại → không có mục xoá / tin gốc', (
    tester,
  ) async {
    final labels = await openMenu(
      tester,
      items: [
        itemOf(senderId: myId),
        itemOf(senderId: myId, messageId: 'm2'),
      ],
      withConversation: false,
      withJumpToMessage: false,
    );

    expect(labels, containsAll(['Chia sẻ', 'Lưu về máy']));
    expect(labels, isNot(contains('Xoá chỉ ở phía tôi')));
    expect(labels, isNot(contains('Thu hồi')));
    expect(labels, isNot(contains('Xem tin nhắn gốc')));
  });
}
