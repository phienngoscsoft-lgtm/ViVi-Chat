/// Feature 004 — Sự kiện typing phù du, không persist.
///
/// Backend publish payload `{type:"typing", userId, ts}` lên kênh
/// `typing:dm:{minId}_{maxId}`. Class này biểu diễn payload sau khi
/// đã parse JSON.
class TypingEvent {
  final String userId;
  final int ts;

  const TypingEvent({required this.userId, required this.ts});

  factory TypingEvent.fromJson(Map<String, dynamic> json) {
    return TypingEvent(
      userId: json['userId'] as String,
      ts:
          (json['ts'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
    );
  }
}
