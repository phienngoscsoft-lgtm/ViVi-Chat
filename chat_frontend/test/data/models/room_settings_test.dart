import 'package:chat_frontend/data/models/room_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RoomSettings — cờ phê duyệt thành viên mới (037)', () {
    test('Bộ mặc định bật phê duyệt, khớp DEFAULT của migration V69', () {
      expect(RoomSettings.defaults.requireMemberApproval, isTrue);
    });

    test('JSON từ server cũ thiếu khoá → coi như bật, không nới quyền', () {
      final settings = RoomSettings.fromJson(const {
        'allowMemberEditProfile': false,
        'allowMemberPin': true,
        'allowMemberCreateNote': true,
        'allowMemberCreatePoll': true,
        'allowMemberSendMessage': true,
        'highlightAdminMessages': true,
        'allowNewMemberReadHistory': true,
      });

      expect(settings.requireMemberApproval, isTrue);
    });

    test('Đọc đúng giá trị tắt từ server', () {
      final settings = RoomSettings.fromJson(const {
        'requireMemberApproval': false,
      });

      expect(settings.requireMemberApproval, isFalse);
    });

    test('toJson luôn gửi cờ để server không phải đoán', () {
      final json = RoomSettings.defaults
          .copyWith(requireMemberApproval: false)
          .toJson();

      expect(json['requireMemberApproval'], isFalse);
    });

    test('Hai bộ chỉ khác cờ phê duyệt thì không bằng nhau', () {
      final off = RoomSettings.defaults.copyWith(requireMemberApproval: false);

      expect(off == RoomSettings.defaults, isFalse);
    });
  });
}
