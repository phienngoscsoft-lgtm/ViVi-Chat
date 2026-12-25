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

  group('canStartAlbum — ảnh nào mở đầu được một cụm', () {
    test('Ảnh thuần, đã gửi xong → mở được cụm', () {
      expect(canStartAlbum(image()), isTrue);
    });

    test('Tin không phải ảnh → không mở được cụm', () {
      final text = ChatMessage(
        id: 'm2',
        from: 'alice',
        to: 'bob',
        text: 'chào',
        ts: DateTime(2026, 8, 5, 10).millisecondsSinceEpoch,
      );

      expect(canStartAlbum(text), isFalse);
    });

    test('Ảnh có lời nhắn kèm → vẫn mở được cụm, lời nhắn nằm trên lưới', () {
      expect(canStartAlbum(image(text: 'ảnh đẹp quá')), isTrue);
    });

    test('Ảnh đã thu hồi → giữ bong bóng riêng cho placeholder', () {
      expect(canStartAlbum(image(isRecalled: true)), isFalse);
    });

    test('Ảnh chuyển tiếp → giữ bong bóng riêng cho nhãn "Đã chuyển tiếp"', () {
      expect(canStartAlbum(image(isForwarded: true)), isFalse);
    });

    test('Ảnh trả lời một tin → vẫn mở được cụm, trích dẫn nằm trên lưới', () {
      expect(
        canStartAlbum(image(replyTo: const ReplyToRef(messageId: 'm0'))),
        isTrue,
      );
    });

    test('Ảnh đang gửi → vào lưới luôn, khỏi đợi gửi xong mới gom', () {
      expect(canStartAlbum(image(status: MessageStatus.sending)), isTrue);
    });

    test('Ảnh gửi lỗi → giữ bong bóng riêng cho nút thử lại', () {
      expect(canStartAlbum(image(status: MessageStatus.failed)), isFalse);
    });
  });

  group('albumNeedsHeader — khi nào có bong bóng chữ trên lưới', () {
    test('Ảnh thuần → không cần', () {
      expect(albumNeedsHeader(image()), isFalse);
    });

    test('Có lời nhắn → cần', () {
      expect(albumNeedsHeader(image(text: 'xem nè')), isTrue);
    });

    test('Trả lời một tin mà không gõ chữ → vẫn cần để hiện trích dẫn', () {
      expect(
        albumNeedsHeader(image(replyTo: const ReplyToRef(messageId: 'm0'))),
        isTrue,
      );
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

    test('Ảnh đầu kèm lời nhắn, ảnh sau là ảnh thuần → gộp', () {
      final captioned = image(
        id: 'm1',
        at: DateTime(2026, 8, 5, 10, 0),
        text: 'xem nè',
      );
      final next = image(id: 'm2', at: DateTime(2026, 8, 5, 10, 0, 5));

      expect(canJoinAlbum(captioned, next), isTrue);
    });

    test('Ảnh sau trả lời một tin khác → không gộp, để nó mở cụm mới', () {
      final reply = image(
        id: 'm2',
        at: DateTime(2026, 8, 5, 10, 0, 5),
        replyTo: const ReplyToRef(messageId: 'm0'),
      );

      expect(canJoinAlbum(first, reply), isFalse);
    });

    test('Ảnh sau có lời nhắn riêng → không gộp, để nó mở cụm mới', () {
      final captioned = image(
        id: 'm2',
        at: DateTime(2026, 8, 5, 10, 0, 5),
        text: 'xem nè',
      );

      expect(canJoinAlbum(first, captioned), isFalse);
    });
  });
}
