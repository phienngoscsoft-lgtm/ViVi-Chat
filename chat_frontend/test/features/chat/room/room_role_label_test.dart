import 'package:chat_frontend/features/chat/room/room_role_label.dart';
import 'package:flutter_test/flutter_test.dart';

/// FR-029 — Nhãn vai trò cạnh tên người gửi trong nhóm. Trưởng và phó nhóm đều
/// mang vai trò `admin`, nên chỉ `createdBy` của nhóm mới tách được hai người.
void main() {
  RoomSenderBadge? badgeFor({
    String senderId = 'u_toan',
    String? currentRole = 'admin',
    String? roleWhenSent = 'admin',
    bool membersLoaded = true,
    String? ownerId = 'u_toan',
    bool highlightAdminMessages = true,
  }) => roomSenderBadgeFor(
    senderId: senderId,
    currentRole: currentRole,
    roleWhenSent: roleWhenSent,
    membersLoaded: membersLoaded,
    ownerId: ownerId,
    highlightAdminMessages: highlightAdminMessages,
  );

  group('Có đủ dữ liệu', () {
    test('Người gửi là người lập nhóm → "Trưởng nhóm"', () {
      expect(
        badgeFor(senderId: 'u_toan', ownerId: 'u_toan'),
        RoomSenderBadge(roomOwnerLabel),
      );
    });

    test('Quản trị viên khác người lập nhóm → "Phó nhóm"', () {
      expect(
        badgeFor(senderId: 'u_thang', ownerId: 'u_toan'),
        RoomSenderBadge(roomDeputyLabel),
      );
    });

    test('Thành viên thường → không nhãn', () {
      expect(
        badgeFor(
          senderId: 'u_dat',
          currentRole: 'member',
          roleWhenSent: 'member',
        ),
        isNull,
      );
    });
  });

  group('Vai trò đổi sau khi tin đã gửi', () {
    test('Vừa được phong phó nhóm → nhãn hiện ngay trên tin nhắn cũ', () {
      // Tin cũ đính kèm role lúc tải lịch sử; danh sách thành viên mới là nguồn đúng.
      expect(
        badgeFor(
          senderId: 'u_dat',
          currentRole: 'admin',
          roleWhenSent: 'member',
          ownerId: 'u_toan',
        ),
        RoomSenderBadge(roomDeputyLabel),
      );
    });

    test('Vừa bị hạ xuống thành viên thường → nhãn biến mất khỏi tin cũ', () {
      expect(
        badgeFor(
          senderId: 'u_thang',
          currentRole: 'member',
          roleWhenSent: 'admin',
          ownerId: 'u_toan',
        ),
        isNull,
      );
    });

    test(
      'Trưởng nhóm cũ đã chuyển quyền rồi rời nhóm → nhãn "Đã rời nhóm", không phải chức danh cũ',
      () {
        // Từng đeo nhãn "Phó nhóm" trên mọi tin cũ: vẫn là admin lúc gửi, nhưng
        // ownerId nay là người khác nên rơi vào nhánh phó nhóm.
        expect(
          badgeFor(
            senderId: 'u_toan_cu',
            currentRole: null,
            roleWhenSent: 'admin',
            ownerId: 'u_chu_moi',
          ),
          RoomSenderBadge(roomFormerMemberLabel, isFormerMember: true),
        );
      },
    );

    test('Thành viên thường đã rời nhóm → vẫn có nhãn "Đã rời nhóm"', () {
      expect(
        badgeFor(senderId: 'u_dat', currentRole: null, roleWhenSent: 'member'),
        RoomSenderBadge(roomFormerMemberLabel, isFormerMember: true),
      );
    });

    test('Nhãn "Đã rời nhóm" không phụ thuộc cờ đánh dấu quản trị viên', () {
      // Cờ đó nói về việc làm nổi tin quản trị viên; người đọc vẫn cần biết vì
      // sao không tìm thấy người gửi trong danh sách nhóm.
      expect(
        badgeFor(
          senderId: 'u_dat',
          currentRole: null,
          roleWhenSent: 'member',
          highlightAdminMessages: false,
        ),
        RoomSenderBadge(roomFormerMemberLabel, isFormerMember: true),
      );
    });

    test('Danh sách thành viên chưa về → tạm dùng vai trò trong tin nhắn', () {
      expect(
        badgeFor(
          senderId: 'u_thang',
          currentRole: null,
          roleWhenSent: 'admin',
          membersLoaded: false,
          ownerId: 'u_toan',
        ),
        RoomSenderBadge(roomDeputyLabel),
      );
    });
  });

  group('Dữ liệu thiếu hoặc cờ tắt', () {
    test('Chưa biết trưởng nhóm → không đoán, trả null', () {
      // Từng gán nhầm "Phó nhóm" cho chính trưởng nhóm khi createdBy chưa về.
      expect(badgeFor(senderId: 'u_toan', ownerId: null), isNull);
    });

    test(
      'Danh sách thành viên chưa về và tin không mang vai trò → không nhãn',
      () {
        expect(
          badgeFor(currentRole: null, roleWhenSent: null, membersLoaded: false),
          isNull,
        );
      },
    );

    test('Nhóm tắt cờ đánh dấu tin quản trị viên → không nhãn', () {
      expect(badgeFor(highlightAdminMessages: false), isNull);
    });
  });
}
