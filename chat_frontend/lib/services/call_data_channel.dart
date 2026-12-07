import 'dart:convert';
import 'dart:typed_data';

import '../core/call/call_interaction_constants.dart';

/// Feature 021 — Loại sự kiện tức thời trong cuộc gọi. Mở rộng về sau (poll…)
/// chỉ cần thêm giá trị + ánh xạ tên; client cũ tự bỏ qua type lạ.
///
/// Feature 023 — [screenShareTakeover]: yêu cầu thay thế người đang chia sẻ màn
/// hình (một người trình bày tại một thời điểm). Payload rỗng; ai đang chia sẻ
/// thì client tự biết qua track (xem contracts/screen-share-signaling.md).
enum CallDataType { reaction, hand, screenShareTakeover }

/// Một sự kiện đã giải mã từ LiveKit data channel. Ephemeral — không lưu.
class CallDataEvent {
  /// Loại sự kiện.
  final CallDataType type;

  /// Identity người gửi (= userId). Dùng gắn sự kiện vào đúng ô + lọc người rời.
  final String from;

  /// Thời điểm gửi (epoch millis) — dùng cho thứ tự & chẩn đoán.
  final int ts;

  /// Dữ liệu kèm theo, tuỳ [type] (reaction: `emoji`; hand: `raised`).
  final Map<String, dynamic> payload;

  const CallDataEvent({
    required this.type,
    required this.from,
    required this.ts,
    required this.payload,
  });

  /// Emoji của sự kiện reaction, null nếu không phải reaction / thiếu.
  String? get emoji {
    final value = payload['emoji'];
    return value is String ? value : null;
  }

  /// Trạng thái giơ/hạ tay, null nếu không phải hand / thiếu.
  bool? get handRaised {
    final value = payload['raised'];
    return value is bool ? value : null;
  }
}

/// Codec envelope gói tin data channel (xem
/// specs/021-.../contracts/in-call-event-envelope.md). Thuần hàm, không phụ
/// thuộc LiveKit — tách riêng để unit test dễ và "dễ xoá" nếu bỏ tính năng.
///
/// Envelope: `{ v, type, from, ts, payload }`. [decode] phòng thủ tuyệt đối —
/// mọi gói không hợp lệ trả `null` thay vì ném (FR-002/004).
class CallDataCodec {
  const CallDataCodec._();

  static const Map<CallDataType, String> _typeNames = {
    CallDataType.reaction: 'reaction',
    CallDataType.hand: 'hand',
    CallDataType.screenShareTakeover: 'screen_share_takeover',
  };

  static Uint8List encode({
    required CallDataType type,
    required String from,
    required Map<String, dynamic> payload,
    int? ts,
  }) {
    final envelope = <String, dynamic>{
      'v': kEnvelopeVersion,
      'type': _typeNames[type],
      'from': from,
      'ts': ts ?? DateTime.now().millisecondsSinceEpoch,
      'payload': payload,
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  /// Giải mã bytes nhận được. Trả `null` (bỏ qua an toàn) khi: JSON hỏng, sai
  /// phiên bản, thiếu field bắt buộc, type lạ, hoặc payload sai hình dạng.
  static CallDataEvent? decode(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['v'] != kEnvelopeVersion) return null;

      final type = _parseType(decoded['type']);
      if (type == null) return null;

      final from = decoded['from'];
      final ts = decoded['ts'];
      final payload = decoded['payload'];
      if (from is! String || from.isEmpty) return null;
      if (ts is! int) return null;
      if (payload is! Map<String, dynamic>) return null;

      // Payload phải đúng hình dạng cho từng type, nếu không → bỏ qua.
      switch (type) {
        case CallDataType.reaction:
          if (payload['emoji'] is! String) return null;
        case CallDataType.hand:
          if (payload['raised'] is! bool) return null;
        case CallDataType.screenShareTakeover:
          // Payload rỗng — không cần field nào (contract §2).
          break;
      }

      return CallDataEvent(type: type, from: from, ts: ts, payload: payload);
    } catch (_) {
      return null;
    }
  }

  static CallDataType? _parseType(Object? raw) {
    for (final entry in _typeNames.entries) {
      if (entry.value == raw) return entry.key;
    }
    return null;
  }
}
