// Khung chat vẽ từ cache đĩa trước rồi mới gọi máy chủ. Nếu bản từ máy chủ bị
// bỏ qua khi trùng id thì nội dung cache sống mãi trong phiên — đó là lý do lượt
// nhắc trong tin CŨ giữ tên cũ còn tin MỚI hiện tên mới, nhìn như lúc được lúc
// không.

import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/state/message_merge.dart';
import 'package:flutter_test/flutter_test.dart';

ChatMessage _message({
  required String id,
  required String text,
  String? clientMessageId,
  MessageStatus status = MessageStatus.sent,
}) => ChatMessage(
  id: id,
  from: 'u_peer',
  to: 'c_room',
  text: text,
  ts: 1,
  clientMessageId: clientMessageId,
  status: status,
);

void main() {
  test('Bản từ máy chủ thay thế bản cache cùng id', () {
    final current = [_message(id: 'm1', text: '@Tên cũ xin chào')];
    final seen = {'m1'};

    mergeIncomingMessages(
      current: current,
      seenIds: seen,
      incoming: [_message(id: 'm1', text: '<@u_peer> xin chào')],
    );

    expect(
      current.single.text,
      '<@u_peer> xin chào',
      reason: 'giữ bản cache thì tên trong lượt nhắc không bao giờ đổi lại',
    );
    expect(current, hasLength(1));
  });

  test('Tin chưa có → thêm mới và đánh dấu đã gửi', () {
    final current = <ChatMessage>[];
    final seen = <String>{};

    mergeIncomingMessages(
      current: current,
      seenIds: seen,
      incoming: [_message(id: 'm1', text: 'xin chào')],
    );

    expect(current.single.id, 'm1');
    expect(current.single.status, MessageStatus.sent);
    expect(seen, contains('m1'));
  });

  test(
    'Tin lạc quan (chưa gửi xong) được thay bằng bản thật theo clientMessageId',
    () {
      final current = [
        _message(
          id: 'cm-1',
          text: 'đang gửi',
          clientMessageId: 'cm-1',
          status: MessageStatus.sending,
        ),
      ];
      final seen = {'cm-1'};

      mergeIncomingMessages(
        current: current,
        seenIds: seen,
        incoming: [
          _message(id: 'm_real', text: 'đang gửi', clientMessageId: 'cm-1'),
        ],
      );

      expect(current.single.id, 'm_real');
      expect(current.single.status, MessageStatus.sent);
    },
  );

  test('Tin đang gửi dở KHÔNG bị bản trùng id đè mất trạng thái', () {
    final current = [
      _message(id: 'm1', text: 'đang gửi', status: MessageStatus.sending),
    ];
    final seen = {'m1'};

    mergeIncomingMessages(
      current: current,
      seenIds: seen,
      incoming: [_message(id: 'm1', text: 'bản khác')],
    );

    expect(current.single.status, MessageStatus.sending);
    expect(current.single.text, 'đang gửi');
  });

  test('Nguồn phụ (tin ghim) KHÔNG đè bản lịch sử — chỉ bổ sung tin còn thiếu', () {
    // Payload tin ghim nghèo hơn lịch sử: không mang vai trò người gửi và không
    // lọc trích dẫn nằm ngoài phần lịch sử người xem được thấy. Để nó đè lên là
    // mất nhãn vai trò và lộ lại trích dẫn đã bị che.
    final current = [_message(id: 'm1', text: 'bản lịch sử đầy đủ')];
    final seen = {'m1'};

    mergeIncomingMessages(
      current: current,
      seenIds: seen,
      incoming: [
        _message(id: 'm1', text: 'bản ghim nghèo dữ liệu'),
        _message(id: 'm_cu', text: 'tin ghim nằm ngoài trang lịch sử'),
      ],
      replaceExisting: false,
    );

    expect(current.first.text, 'bản lịch sử đầy đủ');
    expect(
      current.map((m) => m.id),
      containsAll(['m1', 'm_cu']),
      reason: 'tin ghim ngoài trang vẫn phải được bổ sung',
    );
  });

  test(
    'Nguồn phụ (tin ghim) KHÔNG đè bản lịch sử của tin mình gửi dù trùng clientMessageId',
    () {
      // given — tin do chính mình gửi: bản lịch sử vẫn mang clientMessageId
      final current = [
        _message(id: 'm1', text: 'bản lịch sử đầy đủ', clientMessageId: 'cm-1'),
      ];
      final seen = {'m1'};

      // when
      mergeIncomingMessages(
        current: current,
        seenIds: seen,
        incoming: [
          _message(
            id: 'm1',
            text: 'bản ghim nghèo dữ liệu',
            clientMessageId: 'cm-1',
          ),
        ],
        replaceExisting: false,
      );

      // then
      expect(current.single.text, 'bản lịch sử đầy đủ');
    },
  );

  test(
    'Nguồn phụ vẫn thay được tin lạc quan còn đang gửi theo clientMessageId',
    () {
      final current = [
        _message(
          id: 'cm-1',
          text: 'đang gửi',
          clientMessageId: 'cm-1',
          status: MessageStatus.sending,
        ),
      ];
      final seen = {'cm-1'};

      mergeIncomingMessages(
        current: current,
        seenIds: seen,
        incoming: [
          _message(id: 'm_real', text: 'đang gửi', clientMessageId: 'cm-1'),
        ],
        replaceExisting: false,
      );

      expect(current.single.id, 'm_real');
      expect(current.single.status, MessageStatus.sent);
    },
  );
}
