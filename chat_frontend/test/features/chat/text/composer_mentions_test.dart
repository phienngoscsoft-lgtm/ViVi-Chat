import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/features/chat/text/composer_mentions.dart';
import 'package:flutter_test/flutter_test.dart';

RoomMember _member(String userId, String username, String displayName) =>
    RoomMember(
      userId: userId,
      username: username,
      displayName: displayName,
      avatar: null,
      role: 'MEMBER',
      joinedAt: DateTime(2026),
    );

final _huongA = _member('u_huong_a', 'huong.a', 'Hoàng Thị Hương');
final _huongB = _member('u_huong_b', 'huong.b', 'Hoàng Thị Hương');
final _an = _member('u_an', 'an', 'An');
final _anh = _member('u_anh', 'anh', 'Anh');
final _kien = _member('u_kien', 'kien', 'Phạm Thái Kiên');

MentionSpan _picked(String text, String label, String userId, {int from = 0}) =>
    MentionSpan(start: text.indexOf(label, from), userId: userId, label: label);

void main() {
  group('resolveOutgoingMentions — chuẩn bị tin để gửi', () {
    test(
      'Chọn 2 người trùng tên từ gợi ý → nhắc đúng cả 2 người, theo thứ tự',
      () {
        // given — chọn Hương A rồi Hương B, cùng hiện "@Hoàng Thị Hương"
        const text = '@Hoàng Thị Hương và @Hoàng Thị Hương ơi';
        final picked = [
          _picked(text, '@Hoàng Thị Hương', 'u_huong_a'),
          _picked(text, '@Hoàng Thị Hương', 'u_huong_b', from: 1),
        ];

        // when
        final result = resolveOutgoingMentions(
          text,
          picked: picked,
          members: [_huongA, _huongB],
        );

        // then
        expect(result.text, '<@u_huong_a> và <@u_huong_b> ơi');
        expect(result.mentionedUserIds, ['u_huong_a', 'u_huong_b']);
      },
    );

    test('Gõ tay tên bị trùng → không nhắc ai, chữ giữ nguyên', () {
      final result = resolveOutgoingMentions(
        '@Hoàng Thị Hương họp nhé',
        picked: const [],
        members: [_huongA, _huongB],
      );

      expect(result.text, '@Hoàng Thị Hương họp nhé');
      expect(
        result.mentionedUserIds,
        isEmpty,
        reason: 'Không biết là Hương nào thì không được nhắc nhầm cả hai',
      );
    });

    test('Gõ tay tên chỉ một người có → vẫn nhắc người đó', () {
      final result = resolveOutgoingMentions(
        'chào @Phạm Thái Kiên',
        picked: const [],
        members: [_kien, _huongA, _huongB],
      );

      expect(result.text, 'chào <@u_kien>');
      expect(result.mentionedUserIds, ['u_kien']);
    });

    test(
      'Gõ tay @username → nhắc đúng người kể cả khi tên hiển thị bị trùng',
      () {
        final result = resolveOutgoingMentions(
          '@huong.b ơi',
          picked: const [],
          members: [_huongA, _huongB],
        );

        expect(result.text, '<@u_huong_b> ơi');
        expect(result.mentionedUserIds, ['u_huong_b']);
      },
    );

    test('Tên này là tiền tố tên kia ("@An @Anh") → chữ không bị hỏng', () {
      final result = resolveOutgoingMentions(
        '@An @Anh đi họp',
        picked: const [],
        members: [_an, _anh],
      );

      expect(result.text, '<@u_an> <@u_anh> đi họp');
      expect(result.mentionedUserIds, ['u_an', 'u_anh']);
    });

    test('Gõ tay tên viết thường → vẫn đổi thành mention', () {
      final result = resolveOutgoingMentions(
        '@phạm thái kiên ơi',
        picked: const [],
        members: [_kien],
      );

      expect(result.text, '<@u_kien> ơi');
    });

    test('Cùng một người bị tag 2 lần liền nhau → gộp còn 1', () {
      const text = '@Phạm Thái Kiên @Phạm Thái Kiên trưa nay họp';
      final result = resolveOutgoingMentions(
        text,
        picked: [_picked(text, '@Phạm Thái Kiên', 'u_kien')],
        members: [_kien],
      );

      expect(result.text, '<@u_kien> trưa nay họp');
      expect(result.mentionedUserIds, ['u_kien']);
    });

    test('Hai người trùng tên tag liền nhau → KHÔNG gộp', () {
      const text = '@Hoàng Thị Hương @Hoàng Thị Hương họp';
      final result = resolveOutgoingMentions(
        text,
        picked: [
          _picked(text, '@Hoàng Thị Hương', 'u_huong_a'),
          _picked(text, '@Hoàng Thị Hương', 'u_huong_b', from: 1),
        ],
        members: [_huongA, _huongB],
      );

      expect(result.text, '<@u_huong_a> <@u_huong_b> họp');
    });

    test('Nhắc lại cùng người ở chỗ khác trong câu → giữ nguyên cả hai', () {
      final result = resolveOutgoingMentions(
        '@An làm phần A, còn @An nhớ gửi báo cáo',
        picked: const [],
        members: [_an],
      );

      expect(result.text, '<@u_an> làm phần A, còn <@u_an> nhớ gửi báo cáo');
      expect(result.mentionedUserIds, ['u_an']);
    });

    test(
      'Mention đã chọn bị sửa dở (gõ dính chữ vào sau) → coi là chữ thường',
      () {
        const text = '@Hoàng Thị Hươngg ơi';
        final result = resolveOutgoingMentions(
          text,
          picked: const [
            MentionSpan(
              start: 0,
              userId: 'u_huong_a',
              label: '@Hoàng Thị Hương',
            ),
          ],
          members: [_huongA, _huongB],
        );

        expect(result.text, text);
        expect(result.mentionedUserIds, isEmpty);
      },
    );

    test('Phần chữ thường được biến đổi, mention thì không', () {
      final result = resolveOutgoingMentions(
        '@An :)',
        picked: const [],
        members: [_an],
        transformPlainText: (plain) => plain.replaceAll(':)', '🙂'),
      );

      expect(result.text, '<@u_an> 🙂');
    });

    test('@All trong nhóm → bật cờ nhắc cả nhóm; trong DM thì không', () {
      final inRoom = resolveOutgoingMentions(
        '@All họp',
        picked: const [],
        members: [_an],
      );
      final inDm = resolveOutgoingMentions(
        '@All họp',
        picked: const [],
        members: const [],
      );

      expect(inRoom.mentionsAll, isTrue);
      expect(inDm.mentionsAll, isFalse);
    });
  });

  group('shiftPickedMentions — giữ mention đã chọn khi sửa chữ', () {
    const label = '@An';
    const mention = MentionSpan(start: 5, userId: 'u_an', label: label);

    test('Gõ thêm chữ phía trước → mention dời theo', () {
      final shifted = shiftPickedMentions('chào @An nhé', 'ơi chào @An nhé', [
        mention,
      ]);

      expect(shifted.single.start, 8);
    });

    test('Gõ thêm chữ phía sau → mention giữ nguyên vị trí', () {
      final shifted = shiftPickedMentions('chào @An', 'chào @An nhé', [
        mention,
      ]);

      expect(shifted.single.start, 5);
    });

    test('Xoá một ký tự giữa tên → mention bị bỏ', () {
      final shifted = shiftPickedMentions('chào @An nhé', 'chào @A nhé', [
        mention,
      ]);

      expect(shifted, isEmpty);
    });

    test('Gõ "@" ngay trước mention (chữ lặp) → mention vẫn được giữ', () {
      const atStart = MentionSpan(start: 0, userId: 'u_an', label: label);

      final shifted = shiftPickedMentions('@An', '@@An', [atStart]);

      expect(shifted.single.start, 1);
    });

    test('Xoá hết ô soạn → không còn mention nào', () {
      expect(shiftPickedMentions('chào @An nhé', '', [mention]), isEmpty);
    });
  });

  group('isAmbiguousMentionName', () {
    test('Tên có 2 người mang → mơ hồ; tên 1 người → không', () {
      final members = [_huongA, _huongB, _kien];

      expect(isAmbiguousMentionName('Hoàng Thị Hương', members), isTrue);
      expect(isAmbiguousMentionName('Phạm Thái Kiên', members), isFalse);
    });
  });
}
