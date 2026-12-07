import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/message_album.dart';
import 'package:flutter_test/flutter_test.dart';

/// Quy tắc gom nhiều ảnh gửi liên tiếp thành một cụm lưới kiểu Zalo.
///
/// Mỗi ảnh là một tin nhắn riêng, nên "gộp hay không" quyết định hoàn toàn ở
/// hai hàm thuần này — phần còn lại chỉ là vẽ.
void main() {
  const attachment = Attachment(
    url: 'https://cdn.test/a.png',
    mime: 'image/png',
    size: 1024,
    width: 800,
    height: 600,
  );

  ChatMessage image({
    String id = 'm1',
    String from = 'alice',
    DateTime? at,
    String text = '',
    bool isRecalled = false,
    bool isForwarded = false,
    ReplyToRef? replyTo,
    MessageStatus status = MessageStatus.sent,
  }) => ChatMessage(
    id: id,
    from: from,
    to: 'bob',
    text: text,
    ts: (at ?? DateTime(2026, 8, 5, 10)).millisecondsSinceEpoch,
    contentType: 'image',
    attachment: attachment,
    isRecalled: isRecalled,
    isForwarded: isForwarded,
    replyTo: replyTo,
    status: status,
  );

  group('isAlbumImage — ảnh nào được vào lưới', () {
    test('Ảnh thuần, đã gửi xong → vào được lưới', () {
      expect(isAlbumImage(image()), isTrue);
    });

    test('Tin không phải ảnh → không vào lưới', () {
      final text = ChatMessage(
        id: 'm2',
        from: 'alice',
        to: 'bob',
        text: 'chào',
        ts: DateTime(2026, 8, 5, 10).millisecondsSinceEpoch,
      );

      expect(isAlbumImage(text), isFalse);
    });

    test(
      'Ảnh có lời nhắn kèm → giữ bong bóng riêng để còn chỗ hiện caption',
      () {
        expect(isAlbumImage(image(text: 'ảnh đẹp quá')), isFalse);
      },
    );

    test('Ảnh đã thu hồi → giữ bong bóng riêng cho placeholder', () {
      expect(isAlbumImage(image(isRecalled: true)), isFalse);
    });

    test('Ảnh chuyển tiếp → giữ bong bóng riêng cho nhãn "Đã chuyển tiếp"', () {
      expect(isAlbumImage(image(isForwarded: true)), isFalse);
    });

    test('Ảnh trả lời một tin → giữ bong bóng riêng cho khối trích dẫn', () {
      expect(
        isAlbumImage(image(replyTo: const ReplyToRef(messageId: 'm0'))),
        isFalse,
      );
    });

    test('Ảnh gửi lỗi → giữ bong bóng riêng cho nút thử lại', () {
      expect(isAlbumImage(image(status: MessageStatus.failed)), isFalse);
    });
  });

  group('canJoinAlbum — hai ảnh liền nhau có gộp được không', () {
    final first = image(id: 'm1', at: DateTime(2026, 8, 5, 10, 0));

    test('Cùng người gửi, cách nhau vài giây → gộp', () {
      final next = image(id: 'm2', at: DateTime(2026, 8, 5, 10, 0, 5));

      expect(canJoinAlbum(first, next), isTrue);
    });

    test('Khác người gửi → không gộp', () {
      final next = image(
        id: 'm2',
        from: 'bob',
        at: DateTime(2026, 8, 5, 10, 0, 5),
      );

      expect(canJoinAlbum(first, next), isFalse);
    });

    test('Cách nhau quá ${kAlbumGap.inMinutes} phút → không gộp', () {
      final next = image(id: 'm2', at: DateTime(2026, 8, 5, 10, 3, 1));

      expect(canJoinAlbum(first, next), isFalse);
    });

    test('Khác ngày → không gộp, dù cách nhau chưa tới khoảng cho phép', () {
      // 23:59 hôm trước và 00:00 hôm sau chỉ cách 1 phút nhưng nằm hai bên
      // vạch ngăn ngày — gộp lại là nuốt mất vạch đó.
      final lateNight = image(id: 'm1', at: DateTime(2026, 8, 5, 23, 59));
      final afterMidnight = image(id: 'm2', at: DateTime(2026, 8, 6, 0, 0));

      expect(canJoinAlbum(lateNight, afterMidnight), isFalse);
    });

    test('Ảnh kèm lời nhắn xen giữa → không gộp', () {
      final captioned = image(
        id: 'm2',
        at: DateTime(2026, 8, 5, 10, 0, 5),
        text: 'xem nè',
      );

      expect(canJoinAlbum(first, captioned), isFalse);
    });
  });
}
