/// Kết luận rút ra từ một lần hỏi thăm máy chủ.
///
/// Mục đích duy nhất của phân loại này là trả lời được câu hỏi "lỗi ở phía máy
/// chủ hay ở mạng của máy này" — nên các nhánh được đặt theo *bằng chứng thu
/// được*, không theo tên ngoại lệ.
enum ServerProbeOutcome {
  /// Máy chủ có trả lời (bất kể mã HTTP là bao nhiêu). Đây là bằng chứng mạnh
  /// nhất: đường mạng thông và tiến trình máy chủ còn sống.
  responded,

  /// Gói tin tới được máy nhưng bị từ chối/ngắt ngay (connection refused,
  /// connection reset). Đường mạng thông ⇒ lỗi nằm ở phía máy chủ.
  refused,

  /// Không tìm được đường tới máy chủ: phân giải tên miền hỏng, không có
  /// route, mạng không khả dụng ⇒ lỗi nằm ở phía mạng của máy này.
  unreachable,

  /// Kết nối treo tới khi hết thời gian chờ. Không đủ dữ kiện để kết luận:
  /// máy chủ chết cứng, tường lửa nuốt gói, hay Wi-Fi chập chờn đều ra kết quả
  /// này.
  timedOut,

  /// Không phân loại được. Chủ yếu gặp trên trình duyệt — chính sách bảo mật
  /// khiến XHR chỉ báo lỗi chung chung, không lộ nguyên nhân tầng mạng.
  unknown,
}

/// Kết quả một lần gọi `GET /api/health`.
class ServerHealthProbe {
  final ServerProbeOutcome outcome;

  /// Mã HTTP nhận được, chỉ có khi [outcome] là [ServerProbeOutcome.responded].
  final int? httpStatus;

  /// Trạng thái thành phần do máy chủ tự báo. `null` khi không lấy được (máy
  /// chủ không trả lời, hoặc trả lời bằng lỗi không có thân JSON mong đợi).
  final bool? databaseUp;
  final bool? realtimeUp;

  /// Mô tả kỹ thuật của lỗi gốc, hiển thị trong hộp chi tiết để người dùng gửi
  /// cho quản trị viên. `null` khi không có lỗi.
  final String? detail;

  /// Máy chủ mất bao lâu để trả lời. Chỉ có khi [outcome] là
  /// [ServerProbeOutcome.responded] — với một lần gọi hỏng thì con số duy nhất
  /// đo được là thời gian chờ đã cấu hình, không nói lên điều gì.
  ///
  /// Đây là manh mối để nhận ra mạng yếu: `/api/health` được máy chủ giữ kết
  /// quả sẵn trong bộ nhớ tạm nên gần như không tốn công tính toán — nó chậm
  /// thì phần chậm nằm ở đường truyền.
  final int? latencyMs;

  const ServerHealthProbe({
    required this.outcome,
    this.httpStatus,
    this.databaseUp,
    this.realtimeUp,
    this.detail,
    this.latencyMs,
  });

  bool get serverResponded => outcome == ServerProbeOutcome.responded;

  /// Máy chủ trả lời nhưng tự báo có thành phần hỏng.
  bool get hasDegradedComponent =>
      serverResponded && (databaseUp == false || realtimeUp == false);

  factory ServerHealthProbe.fromJson(
    int httpStatus,
    Map<String, dynamic> json, {
    int? latencyMs,
  }) {
    final components = (json['components'] as Map?)?.cast<String, dynamic>();
    bool? componentUp(String name) {
      final value = components?[name];
      return value == null ? null : value == 'UP';
    }

    return ServerHealthProbe(
      outcome: ServerProbeOutcome.responded,
      httpStatus: httpStatus,
      databaseUp: componentUp('database'),
      realtimeUp: componentUp('realtime'),
      latencyMs: latencyMs,
    );
  }
}
