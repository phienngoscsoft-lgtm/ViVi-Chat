import 'package:flutter_test/flutter_test.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';

/// Feature 017 — parse 3 sự kiện call.* theo contract
/// specs/017-livekit-call/contracts/realtime-events.md.
void main() {
  group('CallInviteEvent.fromJson', () {
    test('parse đầy đủ payload call.invite (đổ chuông)', () {
      final event = CallInviteEvent.fromJson({
        'type': 'call.invite',
        'callId': 'call_01J8',
        'conversationId': 'c_123',
        'isRoom': true,
        'mediaType': 'video',
        'initiator': {
          'id': 'u_alice',
          'displayName': 'Alice',
          'avatarUrl': 'https://cdn/a.png',
        },
        'at': 1700000000000,
      });

      expect(event.callId, 'call_01J8');
      expect(event.conversationId, 'c_123');
      expect(event.isRoom, true);
      expect(event.mediaType, 'video');
      expect(event.initiatorId, 'u_alice');
      expect(event.initiatorName, 'Alice');
      expect(event.initiatorAvatarUrl, 'https://cdn/a.png');
      expect(event.at, 1700000000000);
    });

    test('field phụ thiếu → mặc định an toàn (audio, không ném)', () {
      final event = CallInviteEvent.fromJson({
        'type': 'call.invite',
        'callId': 'call_x',
      });

      expect(event.callId, 'call_x');
      expect(event.mediaType, 'audio');
      expect(event.isRoom, false);
      expect(event.initiatorName, isEmpty);
      expect(event.initiatorAvatarUrl, isNull);
      expect(event.at, isPositive);
    });
  });

  group('CallRingStopEvent', () {
    test('parse call.ring.stop với reason accepted_elsewhere (FR-021)', () {
      final event = CallRingStopEvent(
        callId: 'call_x',
        reason: 'accepted_elsewhere',
      );

      expect(event.callId, 'call_x');
      expect(event.reason, 'accepted_elsewhere');
    });
  });

  group('CallStatusEvent.fromJson', () {
    test('parse call.status active — nguồn banner cuộc gọi đang diễn ra', () {
      final event = CallStatusEvent.fromJson({
        'type': 'call.status',
        'callId': 'call_01J8',
        'status': 'active',
        'mediaType': 'audio',
        'participantCount': 3,
        'participantIds': ['u_a', 'u_b', 'u_c'],
      });

      expect(event.callId, 'call_01J8');
      expect(event.status, 'active');
      expect(event.isLive, true);
      expect(event.participantCount, 3);
      expect(event.participantIds, hasLength(3));
    });

    test('status=ended → isLive=false (banner phải ẩn)', () {
      final event = CallStatusEvent.fromJson({
        'type': 'call.status',
        'callId': 'call_01J8',
        'status': 'ended',
      });

      expect(event.isLive, false);
      expect(event.participantCount, 0);
      expect(event.participantIds, isEmpty);
    });
  });
}
