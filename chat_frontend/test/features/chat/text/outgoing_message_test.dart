import 'package:chat_frontend/data/models/message_text_format.dart';
import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/features/chat/text/composer_mentions.dart';
import 'package:chat_frontend/features/chat/text/rich_composer/composer_format_state.dart';
import 'package:chat_frontend/features/chat/text/rich_composer/outgoing_message.dart';
import 'package:flutter_test/flutter_test.dart';

const _bold = InlineStyle(bold: true);

RoomMember member(String id, String name) => RoomMember(
  userId: id,
  username: id,
  displayName: name,
  avatar: null,
  role: 'member',
  joinedAt: DateTime(2026),
);

void main() {
  group('buildOutgoingMessage — vị trí định dạng khớp chữ gửi đi', () {
    test('tin chữ thường → không kèm format, chữ y như trước', () {
      // FR-023
      final outgoing = buildOutgoingMessage(
        '  chào bạn  ',
        ComposerFormatState.empty,
        picked: const [],
        members: const [],
      );

      expect(outgoing.text, 'chào bạn');
      expect(outgoing.format, isNull);
    });

    test('@Tên đổi thành <@userId> dài hơn → đoạn đậm phía sau dời theo', () {
      final members = [member('u_lan', 'Lan')];
      const text = '@Lan họp gấp';
      const state = ComposerFormatState(spans: [TextSpanFormat(5, 12, _bold)]);

      final outgoing = buildOutgoingMessage(
        text,
        state,
        picked: const [MentionSpan(start: 0, userId: 'u_lan', label: '@Lan')],
        members: members,
      );

      expect(outgoing.text, '<@u_lan> họp gấp');
      final span = outgoing.format!.spans.single;
      expect(outgoing.text.substring(span.start, span.end), 'họp gấp');
      expect(outgoing.mentionedUserIds, ['u_lan']);
    });

    test('mention nằm trong đoạn đậm → token <@userId> mang kiểu đậm', () {
      final outgoing = buildOutgoingMessage(
        'Gọi @Lan nhé',
        const ComposerFormatState(spans: [TextSpanFormat(0, 12, _bold)]),
        picked: const [MentionSpan(start: 4, userId: 'u_lan', label: '@Lan')],
        members: [member('u_lan', 'Lan')],
      );

      expect(outgoing.format!.spans, [
        TextSpanFormat(0, outgoing.text.length, _bold),
      ]);
    });

    test('emoticon đổi độ dài (ký tự giữ chỗ → :v) → đoạn sau dời đúng', () {
      final outgoing = buildOutgoingMessage(
        'x*y',
        const ComposerFormatState(spans: [TextSpanFormat(2, 3, _bold)]),
        picked: const [],
        members: const [],
        transformPlainText: (text) => text.replaceAll('*', '::'),
      );

      expect(outgoing.text, 'x::y');
      final span = outgoing.format!.spans.single;
      expect(outgoing.text.substring(span.start, span.end), 'y');
    });

    test('cắt dòng trống đầu tin → dòng danh sách và đoạn kiểu dời lên', () {
      const text = '\n\n• Báo cáo';
      final outgoing = buildOutgoingMessage(
        text,
        const ComposerFormatState(
          spans: [TextSpanFormat(4, 11, _bold)],
          lists: {2: ListLineFormat(2, ListType.bullet, 1)},
        ),
        picked: const [],
        members: const [],
      );

      expect(outgoing.text, '• Báo cáo');
      expect(outgoing.format!.lists.single.line, 0);
      expect(outgoing.format!.spans.single.start, 2);
    });

    test('mục danh sách cấp 2 ở dòng đầu giữ nguyên thụt lề', () {
      final outgoing = buildOutgoingMessage(
        '    ◦ A',
        const ComposerFormatState(
          lists: {0: ListLineFormat(0, ListType.bullet, 2)},
        ),
        picked: const [],
        members: const [],
      );

      expect(outgoing.text, '    ◦ A');
    });

    test('mục danh sách trống cuối tin bị bỏ khi gửi', () {
      final outgoing = buildOutgoingMessage(
        '• A\n• ',
        const ComposerFormatState(
          lists: {
            0: ListLineFormat(0, ListType.bullet, 1),
            1: ListLineFormat(1, ListType.bullet, 1),
          },
        ),
        picked: const [],
        members: const [],
      );

      expect(outgoing.text, '• A');
      expect(outgoing.format!.lists.length, 1);
    });

    test('chữ có cặp dấu cố ý giữ → kèm format rỗng (FR-022)', () {
      final outgoing = buildOutgoingMessage(
        'Gõ *abc* để in đậm',
        ComposerFormatState.empty,
        picked: const [],
        members: const [],
      );

      expect(outgoing.format, isNotNull);
      expect(outgoing.format!.isEmpty, isTrue);
    });
  });
}
