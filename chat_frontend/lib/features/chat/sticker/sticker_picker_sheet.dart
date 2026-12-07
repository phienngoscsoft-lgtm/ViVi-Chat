import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/sticker.dart';
import '../../../data/models/sticker_pack.dart';
import '../../../data/sticker_repository.dart';
import 'state/recent_sticker_repository.dart';
import '../../../core/errors/user_facing_error.dart';

/// Feature 011 — Bottom sheet picker sticker. US1 basic — 1 pack mặc định
/// (chưa có tab; US2 sẽ thêm `TabBar` đa-pack, US3 thêm tab "Gần đây").
class StickerPickerSheet extends ConsumerStatefulWidget {
  const StickerPickerSheet({
    super.key,
    required this.onPick,
    required this.userId,
  });

  /// Callback khi user tap sticker. Caller (chat_screen) đóng sheet + gửi tin.
  final ValueChanged<Sticker> onPick;

  /// User hiện tại — dùng làm scope key cho recent sticker (chống cross-user
  /// leak khi 2 tài khoản share máy).
  final String userId;

  /// Helper mở sheet từ composer.
  static Future<void> open({
    required BuildContext context,
    required ValueChanged<Sticker> onPick,
    required String userId,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => StickerPickerSheet(onPick: onPick, userId: userId),
    );
  }

  @override
  ConsumerState<StickerPickerSheet> createState() => _StickerPickerSheetState();
}

class _StickerPickerSheetState extends ConsumerState<StickerPickerSheet> {
  /// Index ảo "Gần đây" — đặt -1 để khác với index pack thường (0..n-1).
  static const int _recentIndex = -1;

  bool _loadingPacks = true;
  String? _errorPacks;
  List<StickerPack> _packs = const [];

  /// Active index: -1 = "Gần đây", 0..n-1 = pack thường.
  int _activeIndex = 0;

  /// Lazy cache stickers theo packId.
  final Map<String, List<Sticker>> _stickersByPackId = {};
  final Map<String, bool> _loadingByPackId = {};
  final Map<String, String?> _errorByPackId = {};

  /// Feature 011 US3 — Recent sticker. Resolve từ id sang Sticker đầy đủ
  /// bằng cách lookup cache stickers của các pack đã load. Sticker nào id
  /// không tìm thấy → coi như đã bị xoá, filter ra.
  List<String> _recentIds = const [];

  @override
  void initState() {
    super.initState();
    _loadPacks();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final ids = await ref
        .read(recentStickerRepositoryProvider)
        .load(widget.userId);
    if (!mounted) return;
    setState(() {
      _recentIds = ids;
      // Nếu có recent → ưu tiên active tab "Gần đây".
      if (ids.isNotEmpty) _activeIndex = _recentIndex;
    });
  }

  Future<void> _loadPacks() async {
    setState(() {
      _loadingPacks = true;
      _errorPacks = null;
    });
    try {
      final packs = await ref.read(stickerRepositoryProvider).listPacks();
      if (!mounted) return;
      setState(() {
        _packs = packs;
        _loadingPacks = false;
        // Nếu chưa active "Gần đây", default pack đầu.
        if (_activeIndex != _recentIndex) _activeIndex = 0;
      });
      // Preload tất cả packs để resolve recent → Sticker. Bao gồm pack đầu
      // (active mặc định) và còn lại cho recent lookup.
      for (final p in packs) {
        _loadStickersIfNeeded(p.id);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorPacks = 'Không tải được pack: ${friendlyErrorMessage(e)}';
        _loadingPacks = false;
      });
    }
  }

  /// Build danh sách Sticker cho tab "Gần đây": resolve `_recentIds` qua cache;
  /// id không tìm thấy bị skip (FE filter alive — FR-015/FR-021).
  List<Sticker> _recentStickers() {
    final byId = <String, Sticker>{};
    for (final list in _stickersByPackId.values) {
      for (final s in list) {
        byId[s.id] = s;
      }
    }
    return _recentIds.map((id) => byId[id]).whereType<Sticker>().toList();
  }

  Future<void> _loadStickersIfNeeded(String packId) async {
    if (_stickersByPackId.containsKey(packId)) return;
    if (_loadingByPackId[packId] == true) return;
    setState(() {
      _loadingByPackId[packId] = true;
      _errorByPackId[packId] = null;
    });
    try {
      final (_, stickers) = await ref
          .read(stickerRepositoryProvider)
          .getPack(packId);
      if (!mounted) return;
      setState(() {
        _stickersByPackId[packId] = stickers;
        _loadingByPackId[packId] = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorByPackId[packId] =
            'Không tải được sticker: ${friendlyErrorMessage(e)}';
        _loadingByPackId[packId] = false;
      });
    }
  }

  void _onTap(Sticker s) {
    Navigator.of(context).pop();
    widget.onPick(s);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.45,
        child: Column(
          children: [
            _buildHeader(),
            const Divider(height: 1),
            Expanded(child: _buildBody()),
            if (_packs.length > 1 || _recentIds.isNotEmpty) ...[
              const Divider(height: 1),
              _buildTabBar(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    String title = 'Sticker';
    if (_activeIndex == _recentIndex) {
      title = 'Gần đây';
    } else if (_packs.isNotEmpty && _activeIndex < _packs.length) {
      title = _packs[_activeIndex].name;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Icon(
            _activeIndex == _recentIndex
                ? Icons.access_time
                : Icons.sticky_note_2_outlined,
            size: 18,
            color: AppColors.brandBlue,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Đóng',
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loadingPacks) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_errorPacks != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _errorPacks!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: _loadPacks,
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }
    // Feature 011 US3 — Tab "Gần đây": resolve qua cache đã preload.
    if (_activeIndex == _recentIndex) {
      final recent = _recentStickers();
      if (recent.isEmpty) {
        return const Center(
          child: Text(
            'Chưa có sticker gần đây',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        );
      }
      return _buildGrid(recent);
    }
    if (_packs.isEmpty) {
      return const Center(
        child: Text(
          'Chưa có pack sticker nào',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }
    final active = _packs[_activeIndex];
    final stickers = _stickersByPackId[active.id];
    final loading = _loadingByPackId[active.id] == true;
    final error = _errorByPackId[active.id];

    if (stickers == null) {
      if (loading) {
        return const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
      if (error != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                error,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: () => _loadStickersIfNeeded(active.id),
                child: const Text('Thử lại'),
              ),
            ],
          ),
        );
      }
      // Chưa load lần nào → trigger
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadStickersIfNeeded(active.id);
      });
      return const SizedBox.shrink();
    }
    if (stickers.isEmpty) {
      return const Center(
        child: Text(
          'Chưa có sticker trong pack này',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }
    return _buildGrid(stickers);
  }

  Widget _buildGrid(List<Sticker> stickers) {
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: stickers.length,
      itemBuilder: (_, i) {
        final s = stickers[i];
        return InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: () => _onTap(s),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: CachedNetworkImage(
              imageUrl: s.url,
              fit: BoxFit.contain,
              memCacheWidth: 100,
              memCacheHeight: 100,
              placeholder: (_, _) => const Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              errorWidget: (_, _, _) => const Icon(
                Icons.broken_image_outlined,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTabBar() {
    final showRecent = _recentIds.isNotEmpty;
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          if (showRecent) _recentTab(),
          for (int i = 0; i < _packs.length; i++) ...[
            const SizedBox(width: 6),
            _packTab(i),
          ],
        ],
      ),
    );
  }

  Widget _recentTab() {
    final isActive = _activeIndex == _recentIndex;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () => setState(() => _activeIndex = _recentIndex),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: isActive ? AppColors.brandBlueSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            Icons.access_time,
            color: isActive ? AppColors.brandBlue : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _packTab(int i) {
    final pack = _packs[i];
    final isActive = i == _activeIndex;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () {
          setState(() => _activeIndex = i);
          _loadStickersIfNeeded(pack.id);
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: isActive ? AppColors.brandBlueSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(6),
          child: CachedNetworkImage(
            imageUrl: pack.coverUrl,
            fit: BoxFit.contain,
            memCacheWidth: 80,
            memCacheHeight: 80,
            errorWidget: (_, _, _) => Center(
              child: Text(
                pack.name.isNotEmpty ? pack.name[0].toUpperCase() : '?',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: isActive
                      ? AppColors.brandBlue
                      : AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
