import 'dart:async';
import 'dart:math';

import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/outbox/outbox_entry.dart';
import 'package:chat_frontend/features/chat/outbox/outbox_retry_policy.dart';
import 'package:chat_frontend/features/chat/outbox/send_failure_classifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  group('classifySendFailure — lỗi tạm thời thì tự thử lại (FR-006)', () {
    final transientErrors = <String, Object>{
      'hết giờ chờ': TimeoutException('slow'),
      'mất kết nối': http.ClientException('socket closed'),
      'phiên hết hạn 401': ApiException(401, 'UNAUTHORIZED', 'x'),
      'quá tải 429': ApiException(429, 'TOO_MANY', 'x'),
      'server lỗi 500': ApiException(500, 'ERROR', 'x'),
      'server bảo trì 503': ApiException(503, 'ERROR', 'x'),
      'upload lên kho tệp lỗi 403': ApiException(
        403,
        'UPLOAD_TO_STORAGE_FAILED',
        'x',
      ),
      'lỗi lạ': StateError('?'),
    };
    transientErrors.forEach((label, error) {
      test(label, () {
        expect(classifySendFailure(error).kind, SendFailureKind.transient);
      });
    });
  });

  group('classifySendFailure — sticker cá nhân bị từ chối (feature 039)', () {
    test('STICKER_DELETED → dừng hẳn, câu báo theo ngôn ngữ app', () {
      final failure = classifySendFailure(
        ApiException(
          400,
          'STICKER_DELETED',
          'Sticker này đã bị xoá khỏi bộ sưu tập',
        ),
      );

      expect(failure.kind, SendFailureKind.permanent);
      expect(failure.code, 'STICKER_DELETED');
      expect(failure.userMessage, 'Sticker này đã bị xoá khỏi bộ sưu tập');
    });

    test('PERSONAL_STICKER_NOT_OWNED → dừng hẳn', () {
      final failure = classifySendFailure(
        ApiException(403, 'PERSONAL_STICKER_NOT_OWNED', 'x'),
      );

      expect(failure.kind, SendFailureKind.permanent);
      expect(
        failure.userMessage,
        'Không thể gửi sticker cá nhân của người khác',
      );
    });
  });

  group('classifySendFailure — server từ chối thì dừng hẳn (FR-008)', () {
    for (final status in [400, 403, 404, 409, 413]) {
      test('HTTP $status giữ nguyên thông báo của server', () {
        final failure = classifySendFailure(
          ApiException(status, 'FORBIDDEN', 'Bạn không còn là thành viên nhóm'),
        );

        expect(failure.kind, SendFailureKind.permanent);
        expect(failure.userMessage, 'Bạn không còn là thành viên nhóm');
      });
    }

    test('Mất tệp trên máy → lỗi vĩnh viễn, nhắc chọn lại tệp (FR-021)', () {
      final failure = classifySendFailure(
        const OutboxLocalFileMissingException(),
      );

      expect(failure.kind, SendFailureKind.permanent);
      expect(failure.code, localFileMissingCode);
      expect(failure.userMessage, contains('chọn lại tệp'));
    });
  });

  group('OutboxRetryPolicy', () {
    final policy = OutboxRetryPolicy(random: Random(7));

    test('Giãn cách tăng gấp đôi và không vượt trần 60 giây (±20%)', () {
      expect(
        policy.delayForAttempt(1).inMilliseconds,
        inInclusiveRange(1600, 2400),
      );
      expect(
        policy.delayForAttempt(2).inMilliseconds,
        inInclusiveRange(3200, 4800),
      );
      expect(
        policy.delayForAttempt(30).inMilliseconds,
        inInclusiveRange(48000, 72000),
      );
    });

    test('Hết hạn đúng sau 24 giờ kể từ lúc soạn / bấm Gửi lại (FR-009)', () {
      final start = DateTime(2026, 9, 13, 8);
      final entry = OutboxEntry(
        clientMessageId: 'c_1',
        accountId: 'u_me',
        target: const OutboxTarget(OutboxTargetKind.dm, 'u_peer'),
        chatId: 'u_peer',
        sequence: 1,
        createdAt: start.millisecondsSinceEpoch,
        windowStartedAt: start.millisecondsSinceEpoch,
        payload: const OutboxPayload(text: 'hi'),
      );

      expect(
        policy.isExpired(entry, start.add(const Duration(hours: 23))),
        isFalse,
      );
      expect(
        policy.isExpired(
          entry,
          start.add(const Duration(hours: 24, minutes: 1)),
        ),
        isTrue,
      );
    });
  });
}
