import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/chat_item.dart';
import 'package:chat_frontend/features/chat/message_album.dart';
import 'package:flutter_test/flutter_test.dart';

/// Một cụm ảnh là MỘT item trong khung chat nhưng chứa NHIỀU tin nhắn. Các
/// đường đi tra theo id (nhảy tới tin được ghim, dò item đang dựng) vì thế
/// không thể chỉ nhìn vào một tin đại diện.
void main() {
  const attachment = Attachment(
    url: 'https://cdn.test/a.png',
    mime: 'image/png',
    size: 1024,
  );

  ChatMessage image(int index) => ChatMessage(
    id: 'm$index',
    from: 'alice',
    to: 'bob',
    text: '',
    ts: DateTime(2026, 8, 5, 10, 0, index).millisecondsSinceEpoch,
    contentType: 'image',
    attachment: attachment,
  );

  ChatItem albumOf(int count) => ChatItem.album(
    [for (int i = 0; i < count; i++) image(i)],
    isClusterHead: true,
    isClusterTail: true,
    isLastFromMe: false,
  );

  group('containsMessage', () {
    test('Tin nằm giữa cụm vẫn được nhận là thuộc item này', () {
      expect(albumOf(4).containsMessage('m2'), isTrue);
    });

    test('Tin không thuộc cụm → false', () {
      expect(albumOf(4).containsMessage('m9'), isFalse);
    });
  });

  group('Bong bóng lời nhắn trên cụm', () {
    final header = ChatItem.albumHeader(image(0), isClusterHead: true);

    test(
      'Tra tin mở đầu cụm → trỏ về cụm ảnh, không về bong bóng lời nhắn',
      () {
        final items = [header, albumOf(4)];

        expect(items.indexWhere((item) => item.containsMessage('m0')), 1);
      },
    );

    test('Không nhận làm mốc dò cuộn vì GlobalKey của tin nằm ở ô ảnh', () {
      expect(header.renderedMessageId, isNull);
    });
  });

  group('Neo cuộn tới một ảnh trong cụm', () {
    test('Ảnh còn nằm trong phần lưới vẽ được → neo vào chính nó', () {
      expect(albumOf(4).visibleAnchorIdFor('m2'), 'm2');
    });

    test('Ảnh nằm sau nhãn "+N" → neo vào ô cuối cùng còn hiện', () {
      // Ảnh cuối vượt số ô lưới vẽ được → không có widget nào để bám vào.
      const count = kAlbumMaxVisibleImages + 3;
      final anchorId = albumOf(count).visibleAnchorIdFor('m${count - 1}');

      expect(anchorId, 'm${kAlbumMaxVisibleImages - 1}');
    });

    test('Cụm ngắn → tin đại diện để dò là ảnh cuối', () {
      expect(albumOf(4).renderedMessageId, 'm3');
    });

    test('Cụm dài hơn số ô vẽ được → tin đại diện là ô cuối CÒN HIỆN', () {
      expect(
        albumOf(kAlbumMaxVisibleImages + 3).renderedMessageId,
        'm${kAlbumMaxVisibleImages - 1}',
      );
    });
  });
}
