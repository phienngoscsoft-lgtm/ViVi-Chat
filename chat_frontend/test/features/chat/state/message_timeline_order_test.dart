import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/state/message_timeline_order.dart';
import 'package:flutter_test/flutter_test.dart';

ChatMessage _message(
  String id,
  int ts, [
  MessageStatus status = MessageStatus.sent,
]) => ChatMessage(
  id: id,
  from: 'u_1',
  to: 'u_2',
  text: id,
  ts: ts,
  clientMessageId: id,
  status: status,
);

void main() {
  group('compareTimelineOrder (FR-028)', () {
    test(
      'Tin đang chờ soạn TRƯỚC vẫn nằm sau tin người khác gửi trong lúc chờ',
      () {
        final pendingMine = _message('mine', 100, MessageStatus.sending);
        final arrivedLater = _message('theirs', 200);

        final ordered = [pendingMine, arrivedLater]..sort(compareTimelineOrder);

        expect(ordered.map((m) => m.id), ['theirs', 'mine']);
      },
    );

    test('Tin gửi lỗi cũng nằm sau mọi tin đã xác nhận', () {
      final failed = _message('failed', 1, MessageStatus.failed);
      final confirmed = _message('ok', 50);

      final ordered = [failed, confirmed]..sort(compareTimelineOrder);

      expect(ordered.map((m) => m.id), ['ok', 'failed']);
    });

    test('Các tin đã xác nhận xếp theo thời gian', () {
      final ordered = [_message('b', 20), _message('a', 10)]
        ..sort(compareTimelineOrder);

      expect(ordered.map((m) => m.id), ['a', 'b']);
    });

    test('Các tin chưa xác nhận xếp theo thời gian soạn', () {
      final ordered = [
        _message('second', 20, MessageStatus.sending),
        _message('first', 10, MessageStatus.failed),
      ]..sort(compareTimelineOrder);

      expect(ordered.map((m) => m.id), ['first', 'second']);
    });
  });
}
