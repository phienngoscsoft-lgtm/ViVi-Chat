import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/room.dart';
import 'package:flutter_test/flutter_test.dart';

const _ownerId = 'u_owner';

ConversationInfo _infoFor({required String myRole, required bool amIOwner}) =>
    ConversationInfo(
      conversationId: 'c_room',
      type: 'room',
      myRole: myRole,
      createdBy: _ownerId,
      amIOwner: amIOwner,
      isPinned: false,
      mediaCount: 0,
      fileCount: 0,
      linkCount: 0,
    );

RoomMember _member(String userId, {required String role}) => RoomMember(
  userId: userId,
  username: userId,
  displayName: userId,
  avatar: null,
  role: role,
  joinedAt: DateTime(2026),
);

void main() {
  final owner = _member(_ownerId, role: 'admin');
  final otherDeputy = _member('u_deputy_2', role: 'admin');
  final ordinaryMember = _member('u_member', role: 'member');

  group('ConversationInfo.canManageMember — khớp verifyCanActOn backend', () {
    final ownerInfo = _infoFor(myRole: 'admin', amIOwner: true);
    final deputyInfo = _infoFor(myRole: 'admin', amIOwner: false);
    final memberInfo = _infoFor(myRole: 'member', amIOwner: false);

    test('Trưởng nhóm tác động được lên phó nhóm và thành viên thường', () {
      expect(ownerInfo.canManageMember(otherDeputy), isTrue);
      expect(ownerInfo.canManageMember(ordinaryMember), isTrue);
    });

    test('Không ai tác động được lên trưởng nhóm, kể cả chính trưởng nhóm', () {
      expect(ownerInfo.canManageMember(owner), isFalse);
      expect(deputyInfo.canManageMember(owner), isFalse);
    });

    test('Phó nhóm tác động được lên thành viên thường', () {
      expect(deputyInfo.canManageMember(ordinaryMember), isTrue);
    });

    test(
      'Phó nhóm KHÔNG tác động được lên phó nhóm khác → backend trả 403',
      () {
        expect(deputyInfo.canManageMember(otherDeputy), isFalse);
      },
    );

    test('Thành viên thường không tác động được lên ai', () {
      expect(memberInfo.canManageMember(ordinaryMember), isFalse);
      expect(memberInfo.canManageMember(otherDeputy), isFalse);
    });
  });
}
