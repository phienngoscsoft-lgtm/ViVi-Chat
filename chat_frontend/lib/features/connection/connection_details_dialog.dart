import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../services/centrifugo_service.dart';
import '../../services/connection_monitor.dart';
import 'connection_fault_presentation.dart';

/// Kết quả của một hạng mục kiểm tra. `unknown` khi chưa đo được — không đồng
/// nghĩa với "hỏng", nên phải là trạng thái riêng.
enum _CheckResult { ok, failed, unknown }

/// Bảng kê từng hạng mục đã kiểm tra, để người dùng (hoặc quản trị viên họ gọi
/// điện tới) thấy được kết luận dựa trên bằng chứng gì.
class ConnectionDetailsDialog extends ConsumerWidget {
  const ConnectionDetailsDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const ConnectionDetailsDialog(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final status = ref.watch(connectionMonitorProvider);
    final presentation = ConnectionFaultPresentation.of(context, status.fault);
    final probe = status.lastProbe;

    return AlertDialog(
      title: Text(l10n.connectionDetailsTitle),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (presentation != null) ...[
              Text(
                presentation.title,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              Text(presentation.hint),
              const SizedBox(height: 16),
            ],
            _CheckRow(
              label: l10n.connectionCheckDevice,
              result: status.fault == ConnectionFault.deviceOffline
                  ? _CheckResult.failed
                  : (status.checkedAt == null
                        ? _CheckResult.unknown
                        : _CheckResult.ok),
            ),
            _CheckRow(
              label: l10n.connectionCheckServer,
              result: _fromNullableBool(probe?.serverResponded),
            ),
            _CheckRow(
              label: l10n.connectionCheckDatabase,
              result: _fromNullableBool(probe?.databaseUp),
            ),
            _CheckRow(
              label: l10n.connectionCheckRealtime,
              result: _realtimeResult(status),
            ),
            if (probe?.httpStatus != null) ...[
              const SizedBox(height: 12),
              Text(
                l10n.connectionHttpStatus(probe!.httpStatus!),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (probe?.latencyMs != null) ...[
              const SizedBox(height: 4),
              Text(
                l10n.connectionLatency(probe!.latencyMs!),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (status.checkedAt != null) ...[
              const SizedBox(height: 4),
              Text(
                l10n.connectionLastChecked(_formatClock(status.checkedAt!)),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (probe?.detail != null) ...[
              const SizedBox(height: 12),
              Text(
                l10n.connectionTechnicalDetail,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 4),
              SelectableText(
                probe!.detail!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: status.checking
              ? null
              : () => ref.read(connectionMonitorProvider.notifier).checkNow(),
          child: Text(
            status.checking ? l10n.connectionChecking : l10n.connectionRecheck,
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.close),
        ),
      ],
    );
  }

  static _CheckResult _fromNullableBool(bool? value) => switch (value) {
    null => _CheckResult.unknown,
    true => _CheckResult.ok,
    false => _CheckResult.failed,
  };

  /// Kênh realtime chỉ được coi là đạt khi CẢ HAI phía cùng tốt: máy chủ tự báo
  /// realtime sống, và máy này thật sự đang nối được.
  static _CheckResult _realtimeResult(ConnectionStatus status) {
    if (status.lastProbe?.realtimeUp == false) return _CheckResult.failed;
    return switch (status.realtimeState) {
      CentrifugoState.connected => _CheckResult.ok,
      CentrifugoState.connecting => _CheckResult.unknown,
      _ => _CheckResult.failed,
    };
  }

  static String _formatClock(DateTime time) {
    final local = time.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final second = local.second.toString().padLeft(2, '0');
    return '$hour:$minute:$second';
  }
}

class _CheckRow extends StatelessWidget {
  final String label;
  final _CheckResult result;

  const _CheckRow({required this.label, required this.result});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (icon, color, text) = switch (result) {
      _CheckResult.ok => (
        Icons.check_circle_outline,
        Colors.green,
        l10n.connectionCheckOk,
      ),
      _CheckResult.failed => (
        Icons.cancel_outlined,
        Colors.red,
        l10n.connectionCheckFailed,
      ),
      _CheckResult.unknown => (
        Icons.remove_circle_outline,
        Colors.grey,
        l10n.connectionCheckUnknown,
      ),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
          Text(text, style: TextStyle(color: color)),
        ],
      ),
    );
  }
}
