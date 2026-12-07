import 'dart:async';

import 'package:chat_frontend/core/errors/user_facing_error.dart';
import 'package:chat_frontend/data/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  group('friendlyErrorMessage', () {
    test('Lỗi 500 kèm message kỹ thuật → câu chung, không lộ chi tiết', () {
      final message = friendlyErrorMessage(
        ApiException(500, 'INTERNAL_ERROR', 'could not execute statement'),
      );

      expect(message, 'Máy chủ đang bận hoặc gặp sự cố, vui lòng thử lại sau');
      expect(message, isNot(contains('statement')));
    });

    test(
      'Lỗi nghiệp vụ 4xx với câu tiếng Việt → giữ nguyên câu của máy chủ',
      () {
        final message = friendlyErrorMessage(
          ApiException(409, 'CONFLICT', 'Nhóm đã bị giải tán'),
        );

        expect(message, 'Nhóm đã bị giải tán');
      },
    );

    test('Lỗi 4xx nhưng message là chuỗi kỹ thuật → dùng câu dự phòng', () {
      final message = friendlyErrorMessage(
        ApiException(400, 'ERROR', 'NullPointerException at com.example.chat'),
      );

      expect(message, defaultErrorMessage);
    });

    test('401 → nhắc đăng nhập lại thay vì mã lỗi', () {
      expect(
        friendlyErrorMessage(ApiException(401, 'UNAUTHORIZED', 'jwt expired')),
        'Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại',
      );
    });

    test('Lỗi tầng mạng → câu nói về kết nối, không có tên ngoại lệ', () {
      final message = friendlyErrorMessage(
        http.ClientException('Failed host lookup: api.example.com'),
      );

      expect(message, 'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại');
      expect(message, isNot(contains('host lookup')));
    });

    test('Hết giờ chờ → câu về độ trễ', () {
      expect(
        friendlyErrorMessage(TimeoutException('timeout')),
        'Máy chủ phản hồi quá lâu, vui lòng thử lại',
      );
    });

    test('Ngoại lệ lạ → câu dự phòng, không chứa nội dung ngoại lệ', () {
      final message = friendlyErrorMessage(StateError('Bad state: no element'));

      expect(message, defaultErrorMessage);
      expect(message, isNot(contains('Bad state')));
    });

    test('Lỗi null (chưa rõ nguyên nhân) → câu dự phòng', () {
      expect(friendlyErrorMessage(null), defaultErrorMessage);
    });

    test('Câu dự phòng riêng của màn hình được tôn trọng', () {
      expect(
        friendlyErrorMessage(StateError('x'), fallback: 'Không tải được nhóm'),
        'Không tải được nhóm',
      );
    });
  });
}
