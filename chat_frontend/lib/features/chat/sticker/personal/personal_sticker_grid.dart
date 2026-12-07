import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/personal_sticker_collection.dart';
import '../../../../data/models/sticker.dart';
import '../../../../l10n/app_localizations.dart';
import 'personal_sticker_collection_notifier.dart';
import 'personal_sticker_flows.dart';

/// Feature 039 — Mục "Của tôi" trong bảng chọn sticker (FR-002/003/033).
///
/// Ô đầu luôn là "+" để tạo sticker mới; bấm sticker để gửi; nhấn giữ (điện thoại)
/// hoặc chuột phải (máy tính) để xoá khỏi bộ sưu tập.
class PersonalStickerGrid extends ConsumerWidget {
  const PersonalStickerGrid({
    super.key,
    required this.onPickSticker,
    required this.cellMaxExtent,
    required this.spacing,
  });

  final ValueChanged<Sticker> onPickSticker;

  /// Cùng cỡ ô với các bộ sticker hệ thống để lưới không nhảy khi đổi mục.
  final double cellMaxExtent;
  final double spacing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collection = ref.watch(personalStickerCollectionProvider);
    final l10n = AppLocalizations.of(context)!;
    return collection.when(
      loading: () => const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      ),
      error: (_, _) => _LoadError(
        message: l10n.personalStickerLoadFailed,
        onRetry: () =>
            ref.read(personalStickerCollectionProvider.notifier).refresh(),
      ),
      data: (data) => _buildGrid(context, data),
    );
  }

  Widget _buildGrid(BuildContext context, PersonalStickerCollection? data) {
    final items = data?.items ?? const <Sticker>[];
    if (items.isEmpty) return const _EmptyState();
    final decodeWidth = (cellMaxExtent * MediaQuery.devicePixelRatioOf(context))
        .round();
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: cellMaxExtent,
        mainAxisSpacing: spacing,
        crossAxisSpacing: spacing,
      ),
      itemCount: items.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return const _CreateCell();
        final sticker = items[index - 1];
        return _StickerCell(
          sticker: sticker,
          decodeWidth: decodeWidth,
          onTap: () => onPickSticker(sticker),
        );
      },
    );
  }
}

class _StickerCell extends StatelessWidget {
  const _StickerCell({
    required this.sticker,
    required this.decodeWidth,
    required this.onTap,
  });

  final Sticker sticker;
  final int decodeWidth;
  final VoidCallback onTap;

  Future<void> _showActions(BuildContext context, Offset globalPosition) async {
    final l10n = AppLocalizations.of(context)!;
    final overlay =
        Overlay.of(context, rootOverlay: true).context.findRenderObject()
            as RenderBox;
    // Toạ độ tính theo overlay gốc nên menu cũng phải nằm ở navigator gốc — app
    // dùng ShellRoute, navigator gần nhất chỉ phủ pane phải và làm menu lệch.
    final selected = await showMenu<bool>(
      context: context,
      useRootNavigator: true,
      position: RelativeRect.fromRect(
        globalPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem<bool>(
          value: true,
          child: Row(
            children: [
              const Icon(
                Icons.delete_outline,
                size: 18,
                color: AppColors.danger,
              ),
              const SizedBox(width: 10),
              Flexible(child: Text(l10n.personalStickerDelete)),
            ],
          ),
        ),
      ],
    );
    if (selected == true && context.mounted) {
      await deletePersonalSticker(context, sticker);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPressStart: (details) =>
          _showActions(context, details.globalPosition),
      onSecondaryTapUp: (details) =>
          _showActions(context, details.globalPosition),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: CachedNetworkImage(
            imageUrl: sticker.url,
            fit: BoxFit.contain,
            memCacheWidth: decodeWidth,
            placeholder: (_, _) => const Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              ),
            ),
            errorWidget: (_, _, _) => const Icon(
              Icons.broken_image_outlined,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Ô "+" đầu lưới — lối tạo sticker luôn trong tầm tay, không phải tìm.
class _CreateCell extends StatelessWidget {
  const _CreateCell();

  @override
  Widget build(BuildContext context) {
    // Không dùng Tooltip: bảng chọn desktop nằm trong CompositedTransformFollower,
    // nơi Tooltip (OverlayPortal) làm vỡ layout — xem UnifiedComposerPicker.
    return Semantics(
      button: true,
      label: AppLocalizations.of(context)!.personalStickerCreate,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () => createPersonalStickerFromDevice(context),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.paneAltBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.divider),
          ),
          child: const Icon(Icons.add, size: 32, color: AppColors.brandBlue),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.personalStickerEmptyTitle,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.personalStickerEmptyHint,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => createPersonalStickerFromDevice(context),
              icon: const Icon(Icons.add, size: 18),
              label: Text(l10n.personalStickerCreate),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: onRetry,
            child: Text(
              AppLocalizations.of(context)!.retry,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
