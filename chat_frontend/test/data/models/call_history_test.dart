import 'package:chat_frontend/data/models/call_history.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CallHistoryEntry.fromJson', () {
    test('cuộc gọi DM đã nghe → đủ người kia, thời lượng, chiều gọi', () {
      final entry = CallHistoryEntry.fromJson({
        'callId': 'call_1',
        'conversationId': 'c_1',
        'conversationType': 'dm',
        'title': 'Bob',
        'peerUserId': 'u_bob',
        'mediaType': 'video',
        'direction': 'OUTGOING',
        'result': 'ANSWERED',
        'startedAt': '2026-12-01T08:00:00Z',
        'durationSeconds': 95,
      });

      expect(entry.isGroup, isFalse);
      expect(entry.title, 'Bob');
      expect(entry.peerUserId, 'u_bob');
      expect(entry.isVideo, isTrue);
      expect(entry.isOutgoing, isTrue);
      expect(entry.result, CallHistoryResult.answered);
      expect(entry.duration, const Duration(seconds: 95));
      expect(entry.startedAt.toUtc(), DateTime.utc(2026, 12, 1, 8));
    });

    test('cuộc gọi nhóm nhỡ → isGroup, isMissed, không có thời lượng', () {
      final entry = CallHistoryEntry.fromJson({
        'callId': 'call_2',
        'conversationId': 'c_2',
        'conversationType': 'room',
        'title': 'Nhóm Kế toán',
        'peerUserId': null,
        'mediaType': 'audio',
        'direction': 'INCOMING',
        'result': 'MISSED',
        'startedAt': '2026-12-01T09:00:00Z',
        'durationSeconds': null,
      });

      expect(entry.isGroup, isTrue);
      expect(entry.peerUserId, isNull);
      expect(entry.isMissed, isTrue);
      expect(entry.isOutgoing, isFalse);
      expect(entry.duration, isNull);
    });

    test(
      'kết quả lạ từ máy chủ mới hơn → coi như chưa nghe máy, không ném lỗi',
      () {
        expect(
          CallHistoryResult.fromWire('SOMETHING_NEW'),
          CallHistoryResult.notAnswered,
        );
      },
    );
  });

  test('CallHistoryPage đọc nextCursor null ở trang cuối', () {
    final page = CallHistoryPage.fromJson({'items': [], 'nextCursor': null});

    expect(page.items, isEmpty);
    expect(page.nextCursor, isNull);
  });
}
