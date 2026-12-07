import 'dart:async';

import 'package:chat_frontend/data/models/server_health.dart';
import 'package:chat_frontend/data/server_health_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Toàn bộ khả năng phân biệt "lỗi do máy chủ" với "lỗi do mạng của bạn" nằm ở
/// việc quy đúng lỗi tầng mạng về [ServerProbeOutcome]. Nhóm test này khoá lại
/// cách quy đó.
void main() {
  group('Quy lỗi tầng mạng về kết luận', () {
    test('Bị từ chối kết nối → refused (gói tin tới nơi ⇒ lỗi phía máy chủ)', () {
      final error = Exception(
        'SocketException: Connection refused (OS Error: Connection refused, errno = 61)',
      );

      expect(
        ServerHealthRepository.classifyFailure(error),
        ServerProbeOutcome.refused,
      );
    });

    test('Kết nối bị ngắt giữa chừng → refused', () {
      final error = Exception('SocketException: Connection reset by peer');

      expect(
        ServerHealthRepository.classifyFailure(error),
        ServerProbeOutcome.refused,
      );
    });

    test(
      'Không phân giải được tên miền → unreachable (lỗi mạng phía người dùng)',
      () {
        final error = Exception(
          'SocketException: Failed host lookup: \'chat.example.com\'',
        );

        expect(
          ServerHealthRepository.classifyFailure(error),
          ServerProbeOutcome.unreachable,
        );
      },
    );

    test('Không có đường tới máy chủ → unreachable', () {
      final error = Exception('SocketException: Network is unreachable');

      expect(
        ServerHealthRepository.classifyFailure(error),
        ServerProbeOutcome.unreachable,
      );
    });

    test('Hết thời gian chờ → timedOut (chưa đủ dữ kiện quy trách nhiệm)', () {
      expect(
        ServerHealthRepository.classifyFailure(TimeoutException('quá lâu')),
        ServerProbeOutcome.timedOut,
      );
    });

    test('Lỗi XHR chung chung của trình duyệt → unknown', () {
      final error = http.ClientException('XMLHttpRequest error.');

      expect(
        ServerHealthRepository.classifyFailure(error),
        ServerProbeOutcome.unknown,
      );
    });
  });

  group('Đọc phản hồi của máy chủ', () {
    ServerHealthRepository repositoryReplying(int statusCode, String body) {
      return ServerHealthRepository(
        client: MockClient((_) async => http.Response(body, statusCode)),
      );
    }

    test(
      'Máy chủ báo mọi thành phần UP → responded + không thành phần nào hỏng',
      () async {
        final repo = repositoryReplying(200, '''
        {"status":"UP","service":"chat-backend","serverTime":1,
         "components":{"database":"UP","realtime":"UP"}}
      ''');

        final probe = await repo.probe();

        expect(probe.outcome, ServerProbeOutcome.responded);
        expect(probe.databaseUp, isTrue);
        expect(probe.realtimeUp, isTrue);
        expect(probe.hasDegradedComponent, isFalse);
      },
    );

    test(
      'Máy chủ báo realtime DOWN → thành phần hỏng, vẫn tính là đã trả lời',
      () async {
        final repo = repositoryReplying(200, '''
        {"status":"DEGRADED","service":"chat-backend","serverTime":1,
         "components":{"database":"UP","realtime":"DOWN"}}
      ''');

        final probe = await repo.probe();

        expect(probe.serverResponded, isTrue);
        expect(probe.realtimeUp, isFalse);
        expect(probe.hasDegradedComponent, isTrue);
      },
    );

    test(
      'Thân phản hồi không phải JSON (proxy chèn trang lỗi) → vẫn kết luận máy chủ có trả lời',
      () async {
        final repo = repositoryReplying(502, '<html>Bad Gateway</html>');

        final probe = await repo.probe();

        expect(probe.outcome, ServerProbeOutcome.responded);
        expect(probe.httpStatus, 502);
        expect(probe.databaseUp, isNull);
      },
    );

    test(
      'Máy chủ trả lời → ghi lại độ trễ (manh mối để nhận ra mạng yếu)',
      () async {
        final repo = repositoryReplying(200, '{"status":"UP"}');

        final probe = await repo.probe();

        expect(probe.latencyMs, isNotNull);
        expect(probe.latencyMs, greaterThanOrEqualTo(0));
      },
    );

    test(
      'Lời gọi hỏng → KHÔNG ghi độ trễ (chỉ đo được thời gian chờ, vô nghĩa)',
      () async {
        final repo = ServerHealthRepository(
          client: MockClient(
            (_) async => throw Exception('SocketException: Connection refused'),
          ),
        );

        final probe = await repo.probe();

        expect(probe.latencyMs, isNull);
      },
    );

    test(
      'Lời gọi ném lỗi mạng → giữ lại mô tả kỹ thuật để người dùng gửi cho quản trị viên',
      () async {
        final repo = ServerHealthRepository(
          client: MockClient(
            (_) async => throw Exception('SocketException: Connection refused'),
          ),
        );

        final probe = await repo.probe();

        expect(probe.outcome, ServerProbeOutcome.refused);
        expect(probe.detail, contains('Connection refused'));
      },
    );
  });
}
