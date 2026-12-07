import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../core/env.dart';
import 'models/server_health.dart';

final serverHealthRepositoryProvider = Provider<ServerHealthRepository>((ref) {
  return ServerHealthRepository();
});

/// Hỏi thăm máy chủ để biết nó còn sống hay không.
///
/// Cố tình KHÔNG dùng `ApiClient`: lời gọi này phải chạy được cả khi phiên đăng
/// nhập đã hỏng, và không được kéo theo làm mới token, khoá bản quyền hay các
/// hiệu ứng phụ khác — nó chỉ đi hỏi một câu duy nhất.
class ServerHealthRepository {
  /// Ngắn hơn hẳn thời gian chờ của API thường (15s): người dùng đang nhìn
  /// banner "mất kết nối" và cần một câu trả lời, không cần một câu trả lời hoàn hảo.
  static const Duration probeTimeout = Duration(seconds: 6);

  static const String healthPath = '/api/health';

  final http.Client _client;

  ServerHealthRepository({http.Client? client})
    : _client = client ?? http.Client();

  Future<ServerHealthProbe> probe() async {
    final elapsed = Stopwatch()..start();
    try {
      final res = await _client
          .get(Uri.parse('${Env.apiBaseUrl}$healthPath'))
          .timeout(probeTimeout);
      return _readBody(res, elapsed.elapsedMilliseconds);
    } catch (e) {
      return ServerHealthProbe(
        outcome: classifyFailure(e),
        detail: e.toString(),
      );
    }
  }

  ServerHealthProbe _readBody(http.Response res, int latencyMs) {
    try {
      final json = jsonDecode(res.body);
      if (json is Map<String, dynamic>) {
        return ServerHealthProbe.fromJson(
          res.statusCode,
          json,
          latencyMs: latencyMs,
        );
      }
    } catch (_) {
      // Thân phản hồi lạ (proxy chèn trang lỗi HTML chẳng hạn) không làm hỏng
      // kết luận quan trọng nhất: đã có ai đó ở đầu kia trả lời.
    }
    return ServerHealthProbe(
      outcome: ServerProbeOutcome.responded,
      httpStatus: res.statusCode,
      latencyMs: latencyMs,
    );
  }

  /// Quy lỗi tầng mạng về [ServerProbeOutcome].
  ///
  /// Phải suy ra từ thông điệp lỗi vì `dart:io` không có trên web, nên không thể
  /// bắt theo kiểu `SocketException`/`OSError` ở code dùng chung. Đổi lại, hàm
  /// này chỉ dựa vào các cụm từ do chính runtime Dart sinh ra nên khá ổn định.
  static ServerProbeOutcome classifyFailure(Object error) {
    if (error is TimeoutException) return ServerProbeOutcome.timedOut;

    final message = error.toString().toLowerCase();

    // Máy đích có trả lời ở tầng TCP (RST) ⇒ đường mạng thông, máy chủ không phục vụ.
    const refusedMarkers = [
      'connection refused',
      'connection reset',
      'connection closed before full header',
      'econnrefused',
      'econnreset',
    ];
    if (refusedMarkers.any(message.contains)) return ServerProbeOutcome.refused;

    // Không tìm được đường đi ⇒ vấn đề nằm ở mạng của máy này.
    const unreachableMarkers = [
      'failed host lookup',
      'nodename nor servname',
      'no address associated',
      'name or service not known',
      'network is unreachable',
      'no route to host',
      'network subsystem is down',
    ];
    if (unreachableMarkers.any(message.contains)) {
      return ServerProbeOutcome.unreachable;
    }

    if (message.contains('timed out') || message.contains('timeout')) {
      return ServerProbeOutcome.timedOut;
    }

    return ServerProbeOutcome.unknown;
  }
}
