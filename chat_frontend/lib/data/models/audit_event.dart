/// Một dòng nhật ký kiểm toán (feature 042). [action] giữ nguyên chuỗi máy chủ
/// gửi để bản app cũ vẫn hiện được loại sự kiện mới (dưới dạng mã thô).
class AuditEvent {
  const AuditEvent({
    required this.id,
    required this.occurredAt,
    required this.action,
    required this.succeeded,
    this.actorUserId,
    this.actorUsername,
    this.targetUserId,
    this.targetLabel,
    this.detail,
    this.ipAddress,
    this.userAgent,
  });

  final int id;
  final DateTime occurredAt;
  final String action;
  final bool succeeded;
  final String? actorUserId;
  final String? actorUsername;
  final String? targetUserId;
  final String? targetLabel;
  final String? detail;
  final String? ipAddress;
  final String? userAgent;

  factory AuditEvent.fromJson(Map<String, dynamic> json) => AuditEvent(
    id: (json['id'] as num).toInt(),
    occurredAt: DateTime.parse(json['occurredAt'] as String).toLocal(),
    action: json['action'] as String,
    succeeded: json['outcome'] != 'FAILURE',
    actorUserId: json['actorUserId'] as String?,
    actorUsername: json['actorUsername'] as String?,
    targetUserId: json['targetUserId'] as String?,
    targetLabel: json['targetLabel'] as String?,
    detail: json['detail'] as String?,
    ipAddress: json['ipAddress'] as String?,
    userAgent: json['userAgent'] as String?,
  );
}

/// Một trang nhật ký; [total] là tổng số dòng khớp bộ lọc.
class AuditEventPage {
  const AuditEventPage({required this.items, required this.total});

  final List<AuditEvent> items;
  final int total;

  factory AuditEventPage.fromJson(Map<String, dynamic> json) => AuditEventPage(
    items: ((json['items'] as List?) ?? const [])
        .map((e) => AuditEvent.fromJson(e as Map<String, dynamic>))
        .toList(),
    total: (json['total'] as num?)?.toInt() ?? 0,
  );
}
