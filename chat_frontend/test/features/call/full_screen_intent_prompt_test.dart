import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/call/full_screen_intent_prompt.dart';

/// Nhắc bật quyền hiện cuộc gọi toàn màn hình (Android 14+).
///
/// Thiếu quyền này thì cuộc gọi đến lúc máy khoá chỉ còn một thông báo nhỏ —
/// không có màn "Nghe / Từ chối" và không có avatar người gọi. Nhưng nhắc mỗi
/// lần mở app thì phiền, nên nhịp hỏi lại là phần đáng test nhất.
void main() {
  final now = DateTime(2026, 8, 12, 10);

  group('shouldAskFullScreenIntent', () {
    test('Đã có quyền → không hỏi, kể cả chưa hỏi lần nào', () {
      expect(
        shouldAskFullScreenIntent(granted: true, lastAskedAt: null, now: now),
        isFalse,
      );
    });

    test('Chưa có quyền và chưa hỏi lần nào → hỏi', () {
      expect(
        shouldAskFullScreenIntent(granted: false, lastAskedAt: null, now: now),
        isTrue,
      );
    });

    test('Vừa hỏi hôm qua → im lặng, không lặp lại mỗi lần mở app', () {
      expect(
        shouldAskFullScreenIntent(
          granted: false,
          lastAskedAt: now.subtract(const Duration(days: 1)),
          now: now,
        ),
        isFalse,
      );
    });

    test('Đã qua thời gian chờ → nhắc lại', () {
      expect(
        shouldAskFullScreenIntent(
          granted: false,
          lastAskedAt: now.subtract(
            fullScreenIntentAskCooldown + const Duration(minutes: 1),
          ),
          now: now,
        ),
        isTrue,
      );
    });

    test('Đúng mốc hết thời gian chờ → nhắc lại', () {
      expect(
        shouldAskFullScreenIntent(
          granted: false,
          lastAskedAt: now.subtract(fullScreenIntentAskCooldown),
          now: now,
        ),
        isTrue,
      );
    });

    test('Đã cấp quyền sau khi từng bị hỏi → thôi hỏi hẳn', () {
      expect(
        shouldAskFullScreenIntent(
          granted: true,
          lastAskedAt: now.subtract(const Duration(days: 30)),
          now: now,
        ),
        isFalse,
      );
    });
  });
}
