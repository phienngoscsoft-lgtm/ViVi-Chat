// Tên trong cuộc gọi do LiveKit mang theo là tên hiển thị TOÀN CỤC: token của
// ai mang tên người đó, rồi phát nguyên bản cho mọi người. Người xem phải thấy
// tên gợi nhớ họ tự đặt, nên client đổi lại theo `identity` (chính là userId).

import 'package:chat_frontend/features/call/call_participant_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const names = {'u_bo': 'Bố', 'u_sep': 'Sếp'};

  test('Có tên gợi nhớ → dùng tên đó thay cho tên LiveKit mang theo', () {
    expect(callDisplayName(names, 'u_bo', 'Ngô Văn Phượng'), 'Bố');
  });

  test('Chưa đặt tên gợi nhớ → giữ tên LiveKit mang theo', () {
    expect(callDisplayName(names, 'u_la', 'Người Lạ'), 'Người Lạ');
  });

  test('Tên gợi nhớ rỗng → không để ô người tham gia trống tên', () {
    expect(
      callDisplayName(const {'u_a': '   '}, 'u_a', 'Tên Thật'),
      'Tên Thật',
    );
  });
}
