import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/core/errors/user_facing_error.dart';
import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/features/chat/media_window/media_viewer_session.dart';
import 'package:chat_frontend/features/chat/media_window/media_window_codec.dart';
import 'package:chat_frontend/features/chat/media_window/media_window_protocol.dart';
import 'package:chat_frontend/features/chat/media_window/remote_media_viewer_actions.dart';
import 'package:chat_frontend/features/chat/widgets/media_gallery_models.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer_actions.dart';

MediaViewerSession _chatSession() => MediaViewerSession(
  sessionId: 'viewer-3',
  items: [MediaGalleryItem.standalone('https://files.test/a.jpg')],
  initialIndex: 0,
  capabilities: const MediaViewerCapabilities(myUserId: 'me', canReact: true),
);

void main() {
  late List<({MediaWindowMethod method, Map<String, Object?> args})> calls;
  late Object? Function(MediaWindowMethod method) respond;

  RemoteMediaViewerActions actionsFor(MediaViewerSession session) =>
      RemoteMediaViewerActions(
        session: session,
        call: (method, args) async {
          calls.add((method: method, args: args));
          return respond(method);
        },
      );

  setUp(() {
    calls = [];
    respond = (_) => null;
  });

  group('RemoteMediaViewerActions — nhờ cửa sổ chính qua IPC', () {
    test('Thả cảm xúc → gửi toggleReaction kèm phiên, tin và emoji', () async {
      final actions = actionsFor(_chatSession());

      await actions.toggleReaction('m1', '👍');

      expect(calls.single.method, MediaWindowMethod.toggleReaction);
      expect(calls.single.args, {
        MediaWindowArg.sessionId: 'viewer-3',
        MediaWindowArg.messageId: 'm1',
        MediaWindowArg.emoji: '👍',
      });
    });

    test('Xoá ở phía tôi / thu hồi → gửi đúng phương thức', () async {
      final actions = actionsFor(_chatSession());

      await actions.deleteForMe('m1');
      await actions.recall('m2');

      expect(
        [for (final c in calls) c.method],
        [MediaWindowMethod.deleteForMe, MediaWindowMethod.recall],
      );
      expect(calls.last.args[MediaWindowArg.messageId], 'm2');
    });

    test(
      'Nạp trang cũ hơn → gửi mốc thời gian UTC, giải mã trang trả về',
      () async {
        final older = MediaGalleryItem.standalone('https://files.test/old.jpg');
        respond = (_) =>
            MediaWindowCodec.encodePage(MediaGalleryPage(items: [older]));
        final actions = actionsFor(_chatSession());
        final before = DateTime.utc(2026, 9, 1);

        final page = await actions.loadPage(before);

        expect(
          calls.single.args[MediaWindowArg.beforeMillis],
          before.millisecondsSinceEpoch,
        );
        expect(page.items.single.messageId, older.messageId);
      },
    );

    test(
      'Cửa sổ chính báo hành động hỏng → ném lỗi mang câu thân thiện',
      () async {
        respond = (_) => throw WindowChannelException(
          MediaWindowError.actionFailed,
          'Không kết nối được máy chủ',
        );
        final actions = actionsFor(_chatSession());

        await expectLater(
          actions.deleteForMe('m1'),
          throwsA(
            isA<SanitizedErrorMessage>().having(
              (e) => friendlyErrorMessage(e),
              'câu hiện cho người dùng',
              'Không kết nối được máy chủ',
            ),
          ),
        );
      },
    );

    test('Phiên đã bị thay → lỗi im lặng (không toast)', () async {
      respond = (_) =>
          throw WindowChannelException(MediaWindowError.staleViewerSession, '');
      final actions = actionsFor(_chatSession());

      await expectLater(
        actions.recall('m1'),
        throwsA(isA<StaleSessionException>()),
      );
    });

    test('Cửa sổ chính không trả lời (lỗi kênh lạ) → câu lỗi chung', () async {
      respond = (_) => throw WindowChannelException('NO_HANDLER', 'x');
      final actions = actionsFor(_chatSession());

      await expectLater(
        actions.toggleReaction('m1', '😆'),
        throwsA(
          isA<SanitizedErrorMessage>().having(
            (e) => e.message,
            'message',
            defaultErrorMessage,
          ),
        ),
      );
    });
  });

  group('RemoteMediaViewerActions — nhận cập nhật từ cửa sổ chính', () {
    test('Cảm xúc mới → báo trình xem vẽ lại với số liệu mới', () {
      final actions = actionsFor(_chatSession());
      var notified = 0;
      actions.reactionsChanged.addListener(() => notified++);

      actions.applyReactions(
        const MediaViewerReactionSnapshot(
          messageReactions: {
            'm1': {'me': '👍', 'alice': '👍'},
          },
        ),
      );

      expect(notified, 1);
      expect(actions.reactionState.countOf('m1'), 2);
      expect(actions.reactionState.reactionOf('m1', 'me'), '👍');
    });

    test('Tin bị gỡ ở nơi khác → phát id cho trình xem', () async {
      final actions = actionsFor(_chatSession());
      final removed = <String>[];
      actions.removedMessageIds.listen(removed.add);

      actions.removeItems(['m1', 'm2']);
      await Future<void>.delayed(Duration.zero);

      expect(removed, ['m1', 'm2']);
    });
  });
}
