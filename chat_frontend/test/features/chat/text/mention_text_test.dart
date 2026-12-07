// Dòng xem trước trong danh sách hội thoại phải hiện TÊN GỢI NHỚ mà người xem
// tự đặt. Server dựng `previewText` bằng tên hiển thị toàn cục (payload realtime
// phát chung cho cả kênh nên không cá nhân hoá được), nên client dịch lại từ
// danh sách thành viên — danh sách này server đã áp tên gợi nhớ.

import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/features/chat/text/mention_text.dart';
import 'package:flutter_test/flutter_test.dart';

RoomMember _member(String userId, String displayName) => RoomMember(
  userId: userId,
  username: userId,
  displayName: displayName,
  avatar: null,
  role: 'member',
  joinedAt: DateTime(2026, 8, 9),
);

void main() {
  test('Dịch `<@id>` thành tên gợi nhớ trong danh sách thành viên', () {
    final resolved = resolveMentionsWithMembers('<@u_a> có rảnh không', [
      _member('u_a', 'Sếp'),
    ]);

    expect(resolved, '@Sếp có rảnh không');
  });

  test('Văn bản không có lượt nhắc → trả nguyên văn', () {
    expect(
      resolveMentionsWithMembers('xin chào', [_member('u_a', 'Sếp')]),
      'xin chào',
    );
  });

  test(
    'Thiếu người trong danh sách → null để caller lùi về bản của server',
    () {
      expect(
        resolveMentionsWithMembers('<@u_la> xin chào', [_member('u_a', 'Sếp')]),
        isNull,
      );
      expect(resolveMentionsWithMembers('<@u_a> xin chào', const []), isNull);
    },
  );

  test('Nhiều lượt nhắc trong một tin → dịch hết', () {
    final resolved = resolveMentionsWithMembers('<@u_a> và <@u_b> họp nhé', [
      _member('u_a', 'Sếp'),
      _member('u_b', 'Chị Kế toán'),
    ]);

    expect(resolved, '@Sếp và @Chị Kế toán họp nhé');
  });

  group('resolveMentionsToPlainText — khung "đang trả lời" trên ô soạn', () {
    test('Dịch `<@id>` thành tên thành viên', () {
      expect(
        resolveMentionsToPlainText('<@u_a> xem giúp nhé', [
          _member('u_a', 'Ngô Văn Thắng'),
        ]),
        '@Ngô Văn Thắng xem giúp nhé',
      );
    });

    test('Không tra được người → "@Người dùng", KHÔNG để lọt id thô', () {
      final resolved = resolveMentionsToPlainText(
        '<@u_x> xem giúp nhé',
        const [],
      );

      expect(resolved, '@$unknownMentionName xem giúp nhé');
      expect(resolved, isNot(contains('<@')));
    });

    test('Văn bản không có lượt nhắc → trả nguyên văn', () {
      expect(
        resolveMentionsToPlainText('xin chào', [_member('u_a', 'Sếp')]),
        'xin chào',
      );
    });
  });
}
