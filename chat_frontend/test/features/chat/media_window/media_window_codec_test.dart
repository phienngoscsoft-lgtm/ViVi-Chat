import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/avatar.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/media_window/media_viewer_session.dart';
import 'package:chat_frontend/features/chat/media_window/media_window_codec.dart';
import 'package:chat_frontend/features/chat/widgets/media_gallery_models.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer_actions.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_users_sheet.dart';

const _avatar = Avatar(
  smallUrl: 'https://cdn.test/a64.jpg',
  mediumUrl: 'https://cdn.test/a128.jpg',
  largeUrl: 'https://cdn.test/a256.jpg',
  xlargeUrl: 'https://cdn.test/a512.jpg',
);

MediaGalleryItem _photoFromAlice() => MediaGalleryItem(
  messageId: 'm1',
  senderId: 'alice',
  senderName: 'Alice',
  senderAvatar: _avatar,
  attachment: const Attachment(
    id: 'att-1',
    url: 'https://files.test/m1.jpg',
    mime: 'image/jpeg',
    size: 2048,
    width: 800,
    height: 600,
  ),
  ts: DateTime.utc(2026, 9, 28, 8, 30).toLocal(),
);

/// Mô phỏng đường đi thật: `StandardMessageCodec` trả map có khoá `Object?`.
Object? _throughChannel(Object? value) => switch (value) {
  Map() => <Object?, Object?>{
    for (final entry in value.entries) entry.key: _throughChannel(entry.value),
  },
  List() => value.map(_throughChannel).toList(),
  _ => value,
};

void main() {
  group('MediaWindowCodec — mã hoá phiên xem ảnh qua IPC', () {
    test('Ảnh chưa gửi đi qua kênh thật → giữ nguyên nội dung ảnh', () {
      final bytes = Uint8List.fromList([137, 80, 78, 71]);
      final encoded = MediaWindowCodec.encodeItem(
        MediaGalleryItem.unsent(id: 'draft-0', bytes: bytes, mime: 'image/png'),
      );

      const channelCodec = StandardMessageCodec();
      final decoded = MediaWindowCodec.decodeItem(
        channelCodec.decodeMessage(channelCodec.encodeMessage(encoded)),
      );

      expect(decoded.isUnsent, isTrue);
      expect(decoded.unsentBytes, bytes);
    });

    test('Phiên đầy đủ đi qua kênh rồi giải mã → giữ nguyên mọi trường', () {
      // given — phiên mở từ khung chat, có cảm xúc
      final session = MediaViewerSession(
        sessionId: 'viewer-7',
        items: [_photoFromAlice()],
        initialIndex: 0,
        headerTitle: 'Nhóm dự án',
        capabilities: const MediaViewerCapabilities(
          myUserId: 'me',
          canReact: true,
          canViewOriginalMessage: true,
          canLoadMore: true,
        ),
        reactions: const MediaViewerReactionSnapshot(
          messageReactions: {
            'm1': {'me': '👍', 'alice': '❤️'},
          },
          usersByMessage: {
            'm1': [
              ReactionUser(
                userId: 'me',
                displayName: 'Bạn',
                emoji: '👍',
                isMe: true,
              ),
              ReactionUser(
                userId: 'alice',
                displayName: 'Alice',
                emoji: '❤️',
                avatar: _avatar,
              ),
            ],
          },
        ),
      );

      // when
      final decoded = MediaWindowCodec.decodeSession(
        _throughChannel(MediaWindowCodec.encodeSession(session)),
      );

      // then
      expect(decoded.sessionId, 'viewer-7');
      expect(decoded.headerTitle, 'Nhóm dự án');
      expect(decoded.capabilities.myUserId, 'me');
      expect(decoded.capabilities.canReact, isTrue);
      expect(decoded.capabilities.canViewOriginalMessage, isTrue);
      expect(decoded.capabilities.canLoadMore, isTrue);
      final item = decoded.items.single;
      expect(item.messageId, 'm1');
      expect(item.senderName, 'Alice');
      expect(item.senderAvatar, _avatar);
      expect(item.attachment.id, 'att-1');
      expect(item.attachment.width, 800);
      expect(item.ts, _photoFromAlice().ts, reason: 'giờ gửi không lệch múi');
      expect(decoded.reactions.messageReactions['m1'], {
        'me': '👍',
        'alice': '❤️',
      });
      final users = decoded.reactions.usersByMessage['m1']!;
      expect(users.first.isMe, isTrue);
      expect(users.last.avatar, _avatar);
    });

    test(
      'Ảnh mở thẳng từ URL (không người gửi, không avatar) → giải mã được',
      () {
        final session = MediaViewerSession(
          sessionId: 'viewer-1',
          items: [
            MediaGalleryItem.standalone(
              'https://files.test/v.mp4',
              mime: 'video/mp4',
            ),
          ],
          initialIndex: 0,
          capabilities: MediaViewerCapabilities.viewOnly,
        );

        final decoded = MediaWindowCodec.decodeSession(
          _throughChannel(MediaWindowCodec.encodeSession(session)),
        );

        expect(decoded.items.single.senderId, isEmpty);
        expect(decoded.items.single.senderAvatar, isNull);
        expect(decoded.items.single.attachment.mime, 'video/mp4');
        expect(decoded.capabilities.canReact, isFalse);
        expect(decoded.reactions.messageReactions, isEmpty);
      },
    );

    test(
      'Trang kho ảnh: con trỏ nextBefore đi qua kênh không đổi mốc thời gian',
      () {
        final page = MediaGalleryPage(
          items: [_photoFromAlice()],
          nextBefore: DateTime.utc(2026, 9, 1, 12),
        );

        final decoded = MediaWindowCodec.decodePage(
          _throughChannel(MediaWindowCodec.encodePage(page)),
        );

        expect(decoded.items.single.messageId, 'm1');
        expect(decoded.nextBefore!.isAtSameMomentAs(page.nextBefore!), isTrue);
      },
    );

    test('Trang cuối (hết kho) → nextBefore null', () {
      const page = MediaGalleryPage(items: []);

      final decoded = MediaWindowCodec.decodePage(
        _throughChannel(MediaWindowCodec.encodePage(page)),
      );

      expect(decoded.items, isEmpty);
      expect(decoded.nextBefore, isNull);
    });
  });

  group('MediaViewerSession — ràng buộc', () {
    test('Phiên không có ảnh nào → báo lỗi ngay khi dựng', () {
      expect(
        () => MediaViewerSession(
          sessionId: 'viewer-1',
          items: const [],
          initialIndex: 0,
          capabilities: MediaViewerCapabilities.viewOnly,
        ),
        throwsArgumentError,
      );
    });

    test('initialIndex vượt danh sách → kẹp về ảnh cuối', () {
      final session = MediaViewerSession(
        sessionId: 'viewer-1',
        items: [_photoFromAlice()],
        initialIndex: 5,
        capabilities: MediaViewerCapabilities.viewOnly,
      );

      expect(session.initialIndex, 0);
    });
  });
}
