import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/composer_disabled_reason.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('composerDisabledReason', () {
    test('DM bình thường → gõ được, không hiện lý do nào', () {
      expect(
        composerDisabledReason(
          isRoom: false,
          isSelfStore: false,
          peerActive: true,
          canSendInRoom: true,
        ),
        isNull,
      );
    });

    test('DM với tài khoản đã bị khoá → khoá ô soạn kèm lý do', () {
      expect(
        composerDisabledReason(
          isRoom: false,
          isSelfStore: false,
          peerActive: false,
          canSendInRoom: true,
        ),
        peerDeactivatedComposerReason,
      );
    });

    test('Nhóm khoá quyền gửi → báo lý do của nhóm', () {
      expect(
        composerDisabledReason(
          isRoom: true,
          isSelfStore: false,
          peerActive: true,
          canSendInRoom: false,
        ),
        roomLockedComposerReason,
      );
    });

    test(
      'Nhóm không xét trạng thái tài khoản đối phương (nhóm không có peer)',
      () {
        expect(
          composerDisabledReason(
            isRoom: true,
            isSelfStore: false,
            peerActive: false,
            canSendInRoom: true,
          ),
          isNull,
        );
      },
    );

    test('Kho cá nhân luôn gõ được, dù cờ peerActive nói gì', () {
      expect(
        composerDisabledReason(
          isRoom: false,
          isSelfStore: true,
          peerActive: false,
          canSendInRoom: true,
        ),
        isNull,
      );
    });

    test(
      'Vừa bị khoá tài khoản vừa khoá nhóm → ưu tiên lý do không tự gỡ được',
      () {
        expect(
          composerDisabledReason(
            isRoom: false,
            isSelfStore: false,
            peerActive: false,
            canSendInRoom: false,
          ),
          peerDeactivatedComposerReason,
        );
      },
    );

    test('Mở khoá tài khoản đối phương → gõ lại được ngay', () {
      expect(
        composerDisabledReason(
          isRoom: false,
          isSelfStore: false,
          peerActive: true,
          canSendInRoom: true,
        ),
        isNull,
      );
    });
  });

  group('UserSummary.active — nguồn của peerActive', () {
    test('Server báo active=false → giữ nguyên, ô soạn sẽ bị khoá', () {
      final peer = UserSummary.fromJson({
        'id': 'u_bob',
        'username': 'bob',
        'displayName': 'Bob',
        'active': false,
      });

      expect(peer.active, isFalse);
      expect(
        composerDisabledReason(
          isRoom: false,
          isSelfStore: false,
          peerActive: peer.active,
          canSendInRoom: true,
        ),
        peerDeactivatedComposerReason,
      );
    });

    test(
      'Payload thiếu field active (cache cũ, bản server cũ) → coi như còn hoạt động',
      () {
        final peer = UserSummary.fromJson({
          'id': 'u_bob',
          'username': 'bob',
          'displayName': 'Bob',
        });

        expect(
          peer.active,
          isTrue,
          reason:
              'mặc định phải là "mở" để bản cũ không tự khoá ô soạn của mọi người',
        );
      },
    );
  });
}
