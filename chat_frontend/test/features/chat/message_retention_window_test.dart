import 'package:chat_frontend/features/chat/message_retention_window.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cửa sổ trượt giữ tin nhắn trong RAM: quyết định cắt bao nhiêu tin cũ nhất.
void main() {
  group('planMessageTrimCount', () {
    test('Danh sách chưa vượt trần → không cắt gì', () {
      final removeCount = planMessageTrimCount(
        loadedCount: kMaxRetainedMessages,
        isAtBottom: true,
        hasPendingAnchor: false,
      );

      expect(removeCount, 0);
    });

    test('Vượt trần nhưng còn trong khoảng đệm → chưa cắt (cắt theo lô)', () {
      final removeCount = planMessageTrimCount(
        loadedCount: kMaxRetainedMessages + kMessageTrimSlack,
        isAtBottom: true,
        hasPendingAnchor: false,
      );

      expect(removeCount, 0);
    });

    test('Vượt trần lẫn khoảng đệm → cắt phần dư, giữ đúng trần', () {
      final removeCount = planMessageTrimCount(
        loadedCount: kMaxRetainedMessages + kMessageTrimSlack + 21,
        isAtBottom: true,
        hasPendingAnchor: false,
      );

      expect(removeCount, kMessageTrimSlack + 21);
      expect(
        kMaxRetainedMessages + kMessageTrimSlack + 21 - removeCount,
        kMaxRetainedMessages,
      );
    });

    test('Đang cuộn xem lịch sử cũ (không ở đáy) → không cắt dù rất dài', () {
      final removeCount = planMessageTrimCount(
        loadedCount: kMaxRetainedMessages * 10,
        isAtBottom: false,
        hasPendingAnchor: false,
      );

      expect(removeCount, 0);
    });

    test('Đang giữ mốc (vạch chưa đọc / nhảy tới tin) → không cắt', () {
      final removeCount = planMessageTrimCount(
        loadedCount: kMaxRetainedMessages * 10,
        isAtBottom: true,
        hasPendingAnchor: true,
      );

      expect(removeCount, 0);
    });
  });
}
