import 'dart:convert';

import 'package:chat_frontend/core/call/call_interaction_constants.dart';
import 'package:chat_frontend/services/call_data_channel.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature 021 — Codec envelope data channel trong cuộc gọi.
/// Tham chiếu contract: specs/021-call-in-call-interactions/contracts/in-call-event-envelope.md
void main() {
  List<int> jsonBytes(Map<String, dynamic> map) => utf8.encode(jsonEncode(map));

  group('CallDataCodec.encode/decode', () {
    test('reaction hợp lệ → round-trip giữ nguyên emoji + người gửi', () {
      // given
      final bytes = CallDataCodec.encode(
        type: CallDataType.reaction,
        from: 'u1',
        payload: const {'emoji': '👍'},
        ts: 111,
      );

      // when
      final event = CallDataCodec.decode(bytes);

      // then
      expect(event, isNotNull);
      expect(event!.type, CallDataType.reaction);
      expect(event.from, 'u1');
      expect(event.ts, 111);
      expect(event.emoji, '👍');
    });

    test('hand hợp lệ → round-trip giữ nguyên trạng thái raised', () {
      final bytes = CallDataCodec.encode(
        type: CallDataType.hand,
        from: 'u2',
        payload: const {'raised': true},
        ts: 222,
      );

      final event = CallDataCodec.decode(bytes);

      expect(event, isNotNull);
      expect(event!.type, CallDataType.hand);
      expect(event.from, 'u2');
      expect(event.handRaised, isTrue);
    });

    test('encode luôn gắn phiên bản envelope hiện tại', () {
      final bytes = CallDataCodec.encode(
        type: CallDataType.reaction,
        from: 'u1',
        payload: const {'emoji': '🎉'},
      );
      final map = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      expect(map['v'], kEnvelopeVersion);
    });

    // Feature 023 — contracts/screen-share-signaling.md §2
    test(
      'screen_share_takeover hợp lệ → round-trip giữ type + người gửi (payload rỗng)',
      () {
        // given — B yêu cầu thay thế người đang chia sẻ
        final bytes = CallDataCodec.encode(
          type: CallDataType.screenShareTakeover,
          from: 'u9',
          payload: const {},
          ts: 5,
        );
        final map = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        expect(map['type'], 'screen_share_takeover');

        // when
        final event = CallDataCodec.decode(bytes);

        // then
        expect(event, isNotNull);
        expect(event!.type, CallDataType.screenShareTakeover);
        expect(event.from, 'u9');
        expect(event.ts, 5);
      },
    );

    test('screen_share_takeover thiếu field bắt buộc (from) → null', () {
      final bytes = jsonBytes({
        'v': 1,
        'type': 'screen_share_takeover',
        'ts': 5,
        'payload': {},
      });
      expect(CallDataCodec.decode(bytes), isNull);
    });
  });

  group('CallDataCodec.decode — bỏ qua an toàn (FR-002/004)', () {
    test('phiên bản không hỗ trợ → null', () {
      final bytes = jsonBytes({
        'v': 99,
        'type': 'reaction',
        'from': 'u1',
        'ts': 1,
        'payload': {'emoji': '👍'},
      });
      expect(CallDataCodec.decode(bytes), isNull);
    });

    test('type lạ (poll_open — client v1 chưa hỗ trợ) → null', () {
      final bytes = jsonBytes({
        'v': 1,
        'type': 'poll_open',
        'from': 'u1',
        'ts': 1,
        'payload': {},
      });
      expect(CallDataCodec.decode(bytes), isNull);
    });

    test('thiếu field bắt buộc (from) → null', () {
      final bytes = jsonBytes({
        'v': 1,
        'type': 'reaction',
        'ts': 1,
        'payload': {'emoji': '👍'},
      });
      expect(CallDataCodec.decode(bytes), isNull);
    });

    test('payload sai hình dạng (reaction thiếu emoji) → null', () {
      final bytes = jsonBytes({
        'v': 1,
        'type': 'reaction',
        'from': 'u1',
        'ts': 1,
        'payload': {'foo': 'bar'},
      });
      expect(CallDataCodec.decode(bytes), isNull);
    });

    test('hand có raised sai kiểu → null', () {
      final bytes = jsonBytes({
        'v': 1,
        'type': 'hand',
        'from': 'u1',
        'ts': 1,
        'payload': {'raised': 'yes'},
      });
      expect(CallDataCodec.decode(bytes), isNull);
    });

    test('JSON hỏng → null (không ném)', () {
      expect(CallDataCodec.decode(utf8.encode('{not json')), isNull);
    });

    test('bytes rỗng → null', () {
      expect(CallDataCodec.decode(const []), isNull);
    });
  });
}
