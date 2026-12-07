import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/my_documents_storage.dart';
import '../../../data/my_documents_repository.dart';
import 'storage_usage_card.dart';
import 'temporary_badge.dart';
import '../../../core/l10n/current_l10n.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 031 (FR-017 → FR-025) — Màn dọn dẹp kho cá nhân.
///
/// Tổ chức quanh trục KÍCH THƯỚC (nặng nhất lên đầu), khác màn kho lưu trữ vốn
/// tổ chức quanh trục thời gian — đó là lý do đây là màn riêng chứ không phải
/// một tab của `storage_screen`.
class DocumentsCleanupScreen extends ConsumerStatefulWidget {
  const DocumentsCleanupScreen({super.key});

  @override
  ConsumerState<DocumentsCleanupScreen> createState() =>
      _DocumentsCleanupScreenState();
}

class _DocumentsCleanupScreenState
    extends ConsumerState<DocumentsCleanupScreen> {
  final _scrollController = ScrollController();
  final _items = <CleanupItem>[];
  final _selected = <String>{};

  String? _kindFilter;
  bool _temporaryOnly = false;
  String? _nextCursor;
  bool _loading = false;
  bool _deleting = false;
  bool _hasLoadedOnce = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _reload();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final position = _scrollController.position;
    if (position.pixels > position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  Future<void> _reload() async {
    setState(() {
      _items.clear();
      _selected.clear();
      _nextCursor = null;
      _hasLoadedOnce = false;
      _error = null;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading) return;
    if (_hasLoadedOnce && _nextCursor == null) return;

    setState(() => _loading = true);
    try {
      final page = await ref
          .read(myDocumentsRepositoryProvider)
          .fetchCleanupItems(
            kind: _kindFilter,
            storageClass: _temporaryOnly ? 'TEMPORARY' : null,
            cursor: _nextCursor,
          );
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _nextCursor = page.nextCursor;
        _hasLoadedOnce = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _selectedBytes => _items
      .where((item) => _selected.contains(item.messageId))
      .fold(0, (sum, item) => sum + item.sizeBytes);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paneAltBg,
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.cleanUpStorage),
        backgroundColor: AppColors.paneBg,
        elevation: 0.5,
      ),
      body: Column(
        children: [
          const StorageUsageCard(dense: true),
          _FilterRow(
            kind: _kindFilter,
            temporaryOnly: _temporaryOnly,
            onKindChanged: (kind) {
              setState(() => _kindFilter = kind);
              _reload();
            },
            onTemporaryToggled: (value) {
              setState(() => _temporaryOnly = value);
              _reload();
            },
          ),
          Expanded(child: _list()),
        ],
      ),
      bottomNavigationBar: _selected.isEmpty ? null : _actionBar(),
    );
  }

  Widget _list() {
    if (_error != null && _items.isEmpty) {
      return _Message(
        icon: Icons.cloud_off,
        text: AppLocalizations.of(context)!.listLoadFailedPullToRetry,
      );
    }
    if (_items.isEmpty && _hasLoadedOnce) {
      return _Message(
        icon: Icons.check_circle_outline,
        text: AppLocalizations.of(context)!.storageEmpty,
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView.separated(
        controller: _scrollController,
        itemCount: _items.length + (_loading ? 1 : 0),
        separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          final item = _items[index];
          return _ItemTile(
            item: item,
            selected: _selected.contains(item.messageId),
            onToggle: () => setState(() {
              if (!_selected.remove(item.messageId)) {
                _selected.add(item.messageId);
              }
            }),
            onPreview: () => _preview(item),
            onJumpToSource: item.canJumpToSource
                ? () => _jumpToSource(item)
                : null,
            onKeep: item.isTemporary ? () => _keep(item) : null,
          );
        },
      ),
    );
  }

  Widget _actionBar() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: const BoxDecoration(
          color: AppColors.paneBg,
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.selectedItemsSize(
                  _selected.length,
                  formatBytes(_selectedBytes),
                ),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            TextButton(
              onPressed: _deleting ? null : () => setState(_selected.clear),
              child: Text(AppLocalizations.of(context)!.deselectTooltip),
            ),
            const SizedBox(width: 4),
            FilledButton.icon(
              onPressed: _deleting ? null : _confirmDelete,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: Text(AppLocalizations.of(context)!.deleteLabel),
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            ),
          ],
        ),
      ),
    );
  }

  /// FR-022 — Xoá không hoàn tác được nên phải nói rõ mất gì trước khi hỏi.
  Future<void> _confirmDelete() async {
    final count = _selected.length;
    final bytes = _selectedBytes;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.deleteFromStorageTitle),
        content: Text(
          AppLocalizations.of(
            context,
          )!.deleteFromStorageBody(count, formatBytes(bytes)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(AppLocalizations.of(context)!.deleteLabel),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _deleting = true);
    try {
      final result = await ref
          .read(myDocumentsRepositoryProvider)
          .deleteItems(_selected.toList());
      if (!mounted) return;
      setState(() {
        _items.removeWhere((item) => _selected.contains(item.messageId));
        _selected.clear();
      });
      ref.invalidate(myDocumentsStorageProvider);
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(
            context,
          )!.freedSpace(formatBytes(result.freedBytes)),
        );
      }
    } catch (e) {
      if (mounted)
        AppToast.show(
          context,
          AppLocalizations.of(context)!.deleteUnsuccessful,
        );
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  /// FR-013 — Giữ dài hạn; hết chỗ thì server trả 409 và ta nói rõ phải làm gì.
  Future<void> _keep(CleanupItem item) async {
    try {
      await ref.read(myDocumentsRepositoryProvider).keepItem(item.messageId);
      if (!mounted) return;
      ref.invalidate(myDocumentsStorageProvider);
      await _reload();
      if (mounted)
        AppToast.show(context, AppLocalizations.of(context)!.movedToLongTerm);
    } catch (e) {
      if (!mounted) return;
      final quotaFull = e.toString().contains('QUOTA_EXCEEDED');
      AppToast.show(
        context,
        quotaFull
            ? AppLocalizations.of(context)!.storeFullKeepFailed
            : AppLocalizations.of(context)!.keepFailed,
      );
    }
  }

  /// FR-020 — Xem trước ngay tại màn để không phải rời đi mới xác minh được.
  void _preview(CleanupItem item) {
    final url = item.thumbnailUrl;
    if (url == null) {
      AppToast.show(
        context,
        item.name ?? AppLocalizations.of(context)!.filePreviewUnavailable,
      );
      return;
    }
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(child: Image.network(url, fit: BoxFit.contain)),
            Positioned(
              right: 4,
              top: 4,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// FR-021 — Nguồn không còn thì báo và giữ nguyên bản trong kho.
  void _jumpToSource(CleanupItem item) {
    final conversationId = item.sourceConversationId;
    if (conversationId == null) {
      AppToast.show(
        context,
        AppLocalizations.of(context)!.originalMessageUnavailable,
      );
      return;
    }
    context.push('/chat/$conversationId?messageId=${item.sourceMessageId}');
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.kind,
    required this.temporaryOnly,
    required this.onKindChanged,
    required this.onTemporaryToggled,
  });

  final String? kind;
  final bool temporaryOnly;
  final ValueChanged<String?> onKindChanged;
  final ValueChanged<bool> onTemporaryToggled;

  static Map<String?, String> get _kinds {
    final l10n = currentL10n();
    return {
      null: l10n.all,
      'image': l10n.storageKindImage,
      'video': l10n.storageKindVideo,
      'file': l10n.storageKindFile,
      'audio': l10n.kindVoiceShort,
    };
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final entry in _kinds.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                mouseCursor: WidgetStateMouseCursor.clickable,
                label: Text(entry.value),
                selected: kind == entry.key,
                onSelected: (_) => onKindChanged(entry.key),
              ),
            ),
          const SizedBox(width: 4),
          FilterChip(
            mouseCursor: WidgetStateMouseCursor.clickable,
            label: Text(AppLocalizations.of(context)!.expiringSoon),
            selected: temporaryOnly,
            onSelected: onTemporaryToggled,
          ),
        ],
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({
    required this.item,
    required this.selected,
    required this.onToggle,
    required this.onPreview,
    this.onJumpToSource,
    this.onKeep,
  });

  final CleanupItem item;
  final bool selected;
  final VoidCallback onToggle;
  final VoidCallback onPreview;
  final VoidCallback? onJumpToSource;
  final VoidCallback? onKeep;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      tileColor: selected ? AppColors.selected : AppColors.paneBg,
      leading: GestureDetector(
        onTap: onToggle,
        child: Stack(
          alignment: Alignment.center,
          children: [
            _Thumb(item: item),
            if (selected)
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.brandBlue.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.check, color: Colors.white, size: 22),
              ),
          ],
        ),
      ),
      title: Text(
        item.name ?? _fallbackName(item.kind),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      subtitle: Row(
        children: [
          Text(
            '${formatBytes(item.sizeBytes)} · ${_formatDate(item.createdAt)}',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          if (item.isTemporary) ...[
            const SizedBox(width: 8),
            TemporaryBadge(expiresAt: item.expiresAt, compact: true),
          ],
        ],
      ),
      onTap: onPreview,
      onLongPress: onToggle,
      trailing: PopupMenuButton<String>(
        onSelected: (value) => switch (value) {
          'source' => onJumpToSource?.call(),
          'keep' => onKeep?.call(),
          _ => onToggle(),
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'select',
            child: Text(AppLocalizations.of(context)!.select),
          ),
          if (onKeep != null)
            PopupMenuItem(
              value: 'keep',
              child: Text(AppLocalizations.of(context)!.keepLongTerm),
            ),
          PopupMenuItem(
            value: 'source',
            enabled: onJumpToSource != null,
            child: Text(
              onJumpToSource != null
                  ? AppLocalizations.of(context)!.goToOriginalMessage
                  : AppLocalizations.of(context)!.originalMessageGone,
            ),
          ),
        ],
      ),
    );
  }

  static String _fallbackName(String kind) => switch (kind) {
    'image' => currentL10n().storageKindImage,
    'video' => currentL10n().storageKindVideo,
    'audio' => currentL10n().voiceMessage,
    _ => currentL10n().storageKindFile,
  };

  static String _formatDate(int millis) {
    final at = DateTime.fromMillisecondsSinceEpoch(millis);
    return '${at.day}/${at.month}/${at.year}';
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.item});

  final CleanupItem item;

  @override
  Widget build(BuildContext context) {
    final url = item.thumbnailUrl;
    if (url != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          url,
          width: 48,
          height: 48,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _icon(),
        ),
      );
    }
    return _icon();
  }

  Widget _icon() {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.paneAltBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(switch (item.kind) {
        'video' => Icons.videocam_outlined,
        'audio' => Icons.mic_none,
        'image' => Icons.image_outlined,
        _ => Icons.insert_drive_file_outlined,
      }, color: AppColors.textSecondary),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: AppColors.textSecondary),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
