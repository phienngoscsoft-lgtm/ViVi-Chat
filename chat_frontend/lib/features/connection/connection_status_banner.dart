import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/connection_monitor.dart';
import 'connection_details_dialog.dart';
import 'connection_fault_presentation.dart';

/// Dải cảnh báo nói rõ mất kết nối là do mạng của người dùng hay do máy chủ.
///
/// Trả về khoảng trống khi mọi thứ bình thường, nên có thể đặt thẳng vào đầu
/// một [Column] mà không cần kiểm tra điều kiện ở nơi gọi.
class ConnectionStatusBanner extends ConsumerWidget {
  const ConnectionStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fault = ref.watch(
      connectionMonitorProvider.select((status) => status.fault),
    );
    final presentation = ConnectionFaultPresentation.of(context, fault);
    if (presentation == null) return const SizedBox.shrink();

    return Material(
      color: presentation.background,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () => ConnectionDetailsDialog.show(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(presentation.icon, size: 18, color: presentation.foreground),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      presentation.title,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: presentation.foreground,
                      ),
                    ),
                    Text(
                      presentation.blameLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: presentation.foreground.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: presentation.foreground,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
