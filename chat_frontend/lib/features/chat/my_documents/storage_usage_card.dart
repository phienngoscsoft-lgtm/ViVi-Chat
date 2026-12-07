import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/my_documents_storage.dart';
import '../../../data/my_documents_repository.dart';
import '../../../core/l10n/current_l10n.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 031 — Trạng thái dung lượng kho, làm mới khi có mục bị xoá.
///
/// Đặt ở tầng provider (không phải state cục bộ của widget) để thẻ dung lượng,
/// màn dọn dẹp và sự kiện realtime cùng nhìn một nguồn: xoá ở đâu thì thanh
/// dung lượng ở đó cập nhật theo (FR-025).
final myDocumentsStorageProvider =
    FutureProvider.autoDispose<MyDocumentsStorage>((ref) {
      return ref.watch(myDocumentsRepositoryProvider).fetchStorage();
    });

/// Feature 031 (FR-006, FR-007) — Thẻ dung lượng trong kho.
///
/// Ba trạng thái màu lấy thẳng từ server: ngưỡng cảnh báo là cấu hình môi
/// trường, client không tự tính để đổi ngưỡng không phải phát hành lại app.
class StorageUsageCard extends ConsumerWidget {
  const StorageUsageCard({super.key, this.dense = false});

  /// Bản gọn cho panel thông tin bên phải trên máy tính.
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storage = ref.watch(myDocumentsStorageProvider);

    return storage.when(
      loading: () =>
          const _CardShell(child: LinearProgressIndicator(minHeight: 6)),
      // Không đo được dung lượng thì im lặng: đây là thông tin phụ trợ, không
      // đáng để chen một khối lỗi vào giữa dòng thời gian của người dùng.
      error: (_, _) => const SizedBox.shrink(),
      data: (data) => _CardShell(child: _content(context, data)),
    );
  }

  Widget _content(BuildContext context, MyDocumentsStorage data) {
    final color = _colorFor(data.state);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.cloud_outlined, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.storageUsed(
                  formatBytes(data.usedBytes),
                  formatBytes(data.quotaBytes),
                ),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Text(
              '${data.percent}%',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: data.ratio,
            minHeight: 6,
            backgroundColor: AppColors.divider,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
        if (!dense && data.breakdown.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final entry in data.breakdown)
                Text(
                  '${entry.label} · ${formatBytes(entry.bytes)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
        ],
        if (data.state.needsAttention) ...[
          const SizedBox(height: 10),
          _Warning(state: data.state, temporary: data.temporary),
        ],
        if (!data.temporary.isEmpty && !data.state.needsAttention) ...[
          const SizedBox(height: 8),
          Text(
            AppLocalizations.of(
              context,
            )!.temporaryItemsWillExpire(data.temporary.count),
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.push('/my-documents/cleanup'),
            icon: const Icon(Icons.cleaning_services_outlined, size: 16),
            label: Text(AppLocalizations.of(context)!.cleanUp),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
      ],
    );
  }

  static Color _colorFor(StorageState state) => switch (state) {
    StorageState.overQuota => AppColors.danger,
    StorageState.nearFull => const Color(0xFFE07C00),
    StorageState.ok => AppColors.brandBlue,
  };
}

class _Warning extends StatelessWidget {
  const _Warning({required this.state, required this.temporary});

  final StorageState state;
  final TemporarySummary temporary;

  @override
  Widget build(BuildContext context) {
    final overQuota = state == StorageState.overQuota;
    final color = StorageUsageCard._colorFor(state);
    final message = overQuota
        ? currentL10n().storageFull
        : currentL10n().storageNearlyFull;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            overQuota ? Icons.error_outline : Icons.warning_amber_rounded,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: TextStyle(fontSize: 12, height: 1.4, color: color),
                ),
                if (!temporary.isEmpty)
                  Text(
                    AppLocalizations.of(context)!.temporaryItemsSummary(
                      temporary.count,
                      formatBytes(temporary.bytes),
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.paneBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: child,
    );
  }
}
