import 'package:chat_frontend/data/models/add_members_result.dart';
import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/features/chat/room/add_members_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

RoomMember _member(String id) => RoomMember(
  userId: id,
  username: id,
  displayName: id,
  avatar: null,
  role: 'member',
  joinedAt: DateTime(2026, 9, 25),
);

void main() {
  group(
    'describeAddMembersResult — câu báo sau khi thêm thành viên (FR-008b)',
    () {
      test('Tất cả vào thẳng → "Đã thêm N thành viên"', () {
        final result = AddMembersResult(added: [_member('a'), _member('b')]);

        expect(describeAddMembersResult(result), 'Đã thêm 2 thành viên');
      });

      test('Một người vào hàng chờ → báo đang chờ trưởng/phó nhóm duyệt', () {
        const result = AddMembersResult(pendingUserIds: ['a']);

        expect(
          describeAddMembersResult(result),
          'Đã gửi yêu cầu, chờ trưởng/phó nhóm duyệt',
        );
      });

      test('Nhiều người vào hàng chờ → nêu số người', () {
        const result = AddMembersResult(pendingUserIds: ['a', 'b', 'c']);

        expect(
          describeAddMembersResult(result),
          'Đã gửi yêu cầu cho 3 người, chờ trưởng/phó nhóm duyệt',
        );
      });

      test('Vừa vào thẳng vừa chờ duyệt → nói rõ cả hai phần', () {
        final result = AddMembersResult(
          added: [_member('a')],
          pendingUserIds: const ['b', 'c'],
        );

        expect(
          describeAddMembersResult(result),
          'Đã thêm 1 thành viên, 2 người đang chờ trưởng/phó nhóm duyệt',
        );
      });

      test('Có người bị bỏ qua → chỉ nêu số lượng, không nêu lý do', () {
        const result = AddMembersResult(
          pendingUserIds: ['a'],
          skippedUserIds: ['b'],
        );

        final message = describeAddMembersResult(result);

        expect(
          message,
          'Đã gửi yêu cầu, chờ trưởng/phó nhóm duyệt. '
          '1 người không thể thêm vào nhóm',
        );
        expect(message, isNot(contains('chặn')));
      });
    },
  );

  test('combineAddMembersResults gộp kết quả nhiều nhóm thành một', () {
    final combined = combineAddMembersResults([
      AddMembersResult(added: [_member('a')]),
      const AddMembersResult(pendingUserIds: ['a']),
    ]);

    expect(combined.added, hasLength(1));
    expect(combined.pendingUserIds, ['a']);
  });
}
