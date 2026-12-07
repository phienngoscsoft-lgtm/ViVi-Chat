import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/gif_repository.dart';
import '../../../data/models/gif_item.dart';
import '../../../data/models/sticker.dart';
import '../../../data/models/sticker_pack.dart';
import '../../../data/sticker_repository.dart';
import '../emoji/recent_emoji_repository.dart';
import '../sticker/personal/personal_sticker_collection_notifier.dart';
import '../sticker/personal/personal_sticker_feature.dart';
import '../sticker/personal/personal_sticker_flows.dart';
import '../sticker/personal/personal_sticker_grid.dart';
import '../sticker/state/recent_sticker_repository.dart';
import 'composer_picker_tab_strip.dart';
import 'emoji_grid_panel.dart';
import 'gif_picker_panel.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

enum PickerTab { sticker, emoji, gif }

/// Cách bày bảng chọn. Hai biến thể dùng chung dữ liệu (bộ sticker, emoji gần
/// đây) nhưng khác hoàn toàn phần khung:
/// - [desktop]: popover neo vào composer, tab chữ STICKER / EMOJI / GIF ở trên,
///   hàng bộ sticker ở dưới đáy, có nút phóng to.
/// - [mobile]: panel chiếm chỗ bàn phím, mọi nguồn (GIF, emoji, sticker gần
///   đây, từng bộ sticker) gộp vào một hàng biểu tượng cuộn ngang ở trên cùng
///   như Zalo.
enum ComposerPickerVariant { desktop, mobile }

class UnifiedComposerPicker extends ConsumerStatefulWidget {
  const UnifiedComposerPicker({
    super.key,
    required this.initialTab,
    required this.userId,
    required this.onPickSticker,
    required this.onPickEmoji,
    required this.onPickGif,
    required this.isExpanded,
    required this.onToggleExpand,
    this.onTabChanged,
    this.variant = ComposerPickerVariant.desktop,
  });

  final PickerTab initialTab;
  final String userId;
  final ValueChanged<Sticker> onPickSticker;
  final ValueChanged<String> onPickEmoji;
  final ValueChanged<GifItem> onPickGif;
  final bool isExpanded;
  final VoidCallback onToggleExpand;
  final ValueChanged<PickerTab>? onTabChanged;
  final ComposerPickerVariant variant;

  @override
  ConsumerState<UnifiedComposerPicker> createState() =>
      _UnifiedComposerPickerState();
}

class _UnifiedComposerPickerState extends ConsumerState<UnifiedComposerPicker> {
  late PickerTab _activeTab;
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _packScrollCtrl = ScrollController();
  String _searchQuery = '';

  // State sticker
  static const int _recentIndex = -1;

  /// Feature 039 — mục "Sticker của tôi". Chỉ số âm như "Gần đây" vì cả hai
  /// không phải một bộ trong [_packs].
  static const int _mineIndex = -2;

  late final bool _personalStickersEnabled = ref.read(
    personalStickersEnabledProvider,
  );

  /// Cạnh tối đa một ô sticker trong lưới. Ô 160–180px làm sticker biểu cảm
  /// (vẽ kín khung) trông quá to so với bảng chọn → popover 360px ra 3 cột
  /// (~107px), khi phóng to 550px ra 4 cột (~125px), điện thoại phổ biến 3 cột;
  /// sticker có chữ nhỏ vẫn đọc được ở cỡ này.
  static const double _stickerCellMaxExtent = 140;
  static const double _stickerGridSpacing = 10;
  bool _loadingPacks = true;
  String? _errorPacks;
  List<StickerPack> _packs = const [];
  int _activeIndex = 0;
  final Map<String, List<Sticker>> _stickersByPackId = {};
  final Map<String, bool> _loadingByPackId = {};
  final Map<String, String?> _errorByPackId = {};
  List<String> _recentIds = const [];

  // State emoji — dùng chung cho cả hai biến thể, cùng một lưới chia nhóm.
  List<String> _recentEmojis = const [];

  /// Backend chưa cấu hình kho GIF thì ẩn hẳn tab thay vì mở ra một tab lỗi.
  /// Chưa biết (đang hỏi) coi như bật để tab không nhấp nháy khi mở lần đầu.
  bool _gifEnabled = true;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    _searchCtrl.addListener(() {
      setState(() {
        _searchQuery = _searchCtrl.text;
      });
    });
    _loadPacks();
    _loadRecent();
    _loadGifAvailability();
    _loadRecentEmojis();
    if (_personalStickersEnabled) _refreshPersonalStickers();
  }

  /// Hỏi lại "Của tôi" mỗi lần mở bảng chọn để sticker tạo/xoá trên máy khác
  /// hiện ra (FR-004). Lần đầu thì đọc provider là đủ — nó tự tải.
  void _refreshPersonalStickers() {
    final collection = ref.read(personalStickerCollectionProvider);
    if (collection.hasValue) {
      unawaited(ref.read(personalStickerCollectionProvider.notifier).refresh());
    }
  }

  Future<void> _loadGifAvailability() async {
    final enabled = await ref.read(gifRepositoryProvider).isEnabled();
    if (!mounted || enabled) return;
    setState(() {
      _gifEnabled = false;
      if (_activeTab == PickerTab.gif) {
        _activeTab = PickerTab.sticker;
      }
    });
  }

  @override
  void didUpdateWidget(UnifiedComposerPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      setState(() {
        _activeTab = widget.initialTab;
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _packScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final ids = await ref
        .read(recentStickerRepositoryProvider)
        .load(widget.userId);
    if (!mounted) return;
    setState(() {
      _recentIds = ids;
      if (ids.isNotEmpty && widget.initialTab == PickerTab.sticker) {
        _activeIndex = _recentIndex;
      }
    });
  }

  Future<void> _loadRecentEmojis() async {
    final emojis = await ref
        .read(recentEmojiRepositoryProvider)
        .load(widget.userId);
    if (!mounted) return;
    setState(() {
      _recentEmojis = emojis;
    });
  }

  /// Chèn emoji vào ô soạn rồi ghi nhận vào danh sách gần đây.
  ///
  /// Không cập nhật [_recentEmojis] ngay: mục "Gần đây" nằm trên đầu lưới, đổi
  /// giữa chừng sẽ đẩy các emoji còn lại lệch đi ngay dưới ngón tay đang chọn.
  /// Thứ tự mới áp dụng ở lần mở bảng kế tiếp.
  void _handlePickEmoji(String emoji) {
    widget.onPickEmoji(emoji);
    unawaited(
      ref.read(recentEmojiRepositoryProvider).recordUse(widget.userId, emoji),
    );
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
        if (_activeIndex != _recentIndex && _activeIndex != _mineIndex) {
          _activeIndex = 0;
        }
      });
      // Preload packs for search and recent lookup
      for (final p in packs) {
        _loadStickersIfNeeded(p.id);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorPacks = AppLocalizations.of(
          context,
        )!.stickerPacksLoadFailed(friendlyErrorMessage(e));
        _loadingPacks = false;
      });
    }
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
        _errorByPackId[packId] = AppLocalizations.of(
          context,
        )!.stickerLoadFailed(friendlyErrorMessage(e));
        _loadingByPackId[packId] = false;
      });
    }
  }

  /// "Gần đây" chỉ lưu id; tra ra sticker từ các bộ đã tải và từ "Của tôi".
  /// Sticker cá nhân đã xoá không còn trong "Của tôi" nên tự rơi khỏi đây (FR-032).
  List<Sticker> _recentStickers() {
    final byId = <String, Sticker>{};
    for (final list in _stickersByPackId.values) {
      for (final s in list) {
        byId[s.id] = s;
      }
    }
    // Cờ tắt thì không đụng provider: watch là kích nó tải "Của tôi" — một
    // request thừa, và 404 trên server chưa có API này.
    final mine = _personalStickersEnabled
        ? ref.watch(personalStickerCollectionProvider).valueOrNull?.items ??
              const <Sticker>[]
        : const <Sticker>[];
    for (final s in mine) {
      byId[s.id] = s;
    }
    return _recentIds.map((id) => byId[id]).whereType<Sticker>().toList();
  }

  List<Sticker> _getSearchResults() {
    if (_searchQuery.trim().isEmpty) return const [];
    final q = _searchQuery.trim().toLowerCase();
    final results = <Sticker>[];
    for (final p in _packs) {
      if (p.name.toLowerCase().contains(q) ||
          p.slug.toLowerCase().contains(q)) {
        final stickers = _stickersByPackId[p.id];
        if (stickers != null) {
          results.addAll(stickers);
        }
      }
    }
    return results;
  }

  void _scrollPackList(double offset) {
    if (!_packScrollCtrl.hasClients) return;
    _packScrollCtrl.animateTo(
      (_packScrollCtrl.offset + offset).clamp(
        0.0,
        _packScrollCtrl.position.maxScrollExtent,
      ),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Tắt tooltip trong toàn bộ picker. Picker được hiển thị qua
    // CompositedTransformFollower (popup gắn với composer); Tooltip dùng
    // OverlayPortal nên không tính được paint transform trong follower đó →
    // crash lúc layout. Các nút ở đây khi bấm đã có toast giải thích nên không
    // cần tooltip.
    return TooltipVisibility(
      visible: false,
      child: switch (widget.variant) {
        ComposerPickerVariant.desktop => Column(
          children: [
            _buildTopTabs(),
            const Divider(height: 1, color: AppColors.divider),
            Expanded(child: _buildTabBody()),
          ],
        ),
        ComposerPickerVariant.mobile => Column(
          children: [
            ComposerPickerTabStrip(
              items: _mobileTabItems(),
              activeId: _activeMobileTabId,
              onSelect: _selectMobileTab,
              onOpenStore: _showStickerStoreComingSoon,
            ),
            const Divider(height: 1, color: AppColors.divider),
            Expanded(child: _buildMobileTabBody()),
          ],
        ),
      },
    );
  }

  // ---------------------------------------------------------------------
  // Biến thể mobile — mọi nguồn gộp vào một hàng biểu tượng trên cùng
  // ---------------------------------------------------------------------

  static const String _gifTabId = 'gif';
  static const String _emojiTabId = 'emoji';
  static const String _recentStickersTabId = 'sticker:recent';
  static const String _mineStickersTabId = 'sticker:mine';

  static String _packTabId(String packId) => 'sticker:$packId';

  List<ComposerPickerTabItem> _mobileTabItems() {
    return [
      if (_gifEnabled)
        const ComposerPickerTabItem.label(id: _gifTabId, label: 'GIF'),
      const ComposerPickerTabItem.icon(
        id: _emojiTabId,
        icon: Icons.emoji_emotions_outlined,
        label: 'Emoji',
      ),
      if (_recentIds.isNotEmpty)
        ComposerPickerTabItem.icon(
          id: _recentStickersTabId,
          icon: Icons.access_time,
          label: AppLocalizations.of(context)!.stickerRecent,
        ),
      if (_personalStickersEnabled)
        ComposerPickerTabItem.icon(
          id: _mineStickersTabId,
          icon: _mineIcon,
          label: AppLocalizations.of(context)!.personalStickerTab,
        ),
      for (final pack in _packs)
        ComposerPickerTabItem.cover(
          id: _packTabId(pack.id),
          coverUrl: pack.coverUrl,
          label: pack.name,
        ),
    ];
  }

  String get _activeMobileTabId {
    switch (_activeTab) {
      case PickerTab.gif:
        return _gifTabId;
      case PickerTab.emoji:
        return _emojiTabId;
      case PickerTab.sticker:
        if (_activeIndex == _recentIndex) return _recentStickersTabId;
        if (_activeIndex == _mineIndex) return _mineStickersTabId;
        if (_activeIndex < 0 || _activeIndex >= _packs.length) return '';
        return _packTabId(_packs[_activeIndex].id);
    }
  }

  void _selectMobileTab(String tabId) {
    if (tabId == _gifTabId || tabId == _emojiTabId) {
      final tab = tabId == _gifTabId ? PickerTab.gif : PickerTab.emoji;
      setState(() {
        _activeTab = tab;
      });
      widget.onTabChanged?.call(tab);
      return;
    }

    final packIndex = _packs.indexWhere((pack) => _packTabId(pack.id) == tabId);
    setState(() {
      _activeTab = PickerTab.sticker;
      _activeIndex = switch (tabId) {
        _mineStickersTabId => _mineIndex,
        _ when packIndex >= 0 => packIndex,
        _ => _recentIndex,
      };
      _searchCtrl.clear();
    });
    widget.onTabChanged?.call(PickerTab.sticker);
    if (packIndex >= 0) _loadStickersIfNeeded(_packs[packIndex].id);
  }

  Widget _buildMobileTabBody() {
    switch (_activeTab) {
      case PickerTab.emoji:
        return EmojiGridPanel(
          recentEmojis: _recentEmojis,
          onPick: _handlePickEmoji,
        );
      case PickerTab.sticker:
        // Hàng bộ sticker đã nằm trên thanh nguồn nên thân tab chỉ còn ô tìm
        // kiếm và lưới, không lặp lại thanh chọn bộ ở đáy như bản desktop.
        return Column(
          children: [
            _buildStickerSearch(),
            Expanded(child: _buildStickerBody()),
          ],
        );
      case PickerTab.gif:
        return _buildGifTab();
    }
  }

  Widget _buildTopTabs() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: AppColors.paneBg,
      child: Row(
        children: [
          _buildTabHeader(PickerTab.sticker, 'STICKER'),
          const SizedBox(width: 16),
          _buildTabHeader(PickerTab.emoji, 'EMOJI'),
          if (_gifEnabled) ...[
            const SizedBox(width: 16),
            _buildTabHeader(PickerTab.gif, 'GIF'),
          ],
          const Spacer(),
          IconButton(
            tooltip: widget.isExpanded
                ? AppLocalizations.of(context)!.stickerMinimize
                : AppLocalizations.of(context)!.stickerExpand,
            icon: Icon(
              widget.isExpanded
                  ? Icons.close_fullscreen_outlined
                  : Icons.open_in_full_outlined,
              size: 18,
              color: AppColors.textSecondary,
            ),
            onPressed: widget.onToggleExpand,
          ),
        ],
      ),
    );
  }

  Widget _buildTabHeader(PickerTab tab, String label) {
    final isActive = _activeTab == tab;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () {
        setState(() {
          _activeTab = tab;
        });
        widget.onTabChanged?.call(tab);
      },
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: isActive
              ? const Border(
                  bottom: BorderSide(color: AppColors.brandBlue, width: 2.5),
                )
              : null,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isActive ? FontWeight.bold : FontWeight.w600,
            color: isActive ? AppColors.brandBlue : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildTabBody() {
    switch (_activeTab) {
      case PickerTab.sticker:
        return _buildStickerTab();
      case PickerTab.emoji:
        return _buildEmojiTab();
      case PickerTab.gif:
        return _buildGifTab();
    }
  }

  Widget _buildStickerTab() {
    return Column(
      children: [
        _buildStickerSearch(),
        Expanded(child: _buildStickerBody()),
        const Divider(height: 1, color: AppColors.divider),
        _buildStickerTabBar(),
      ],
    );
  }

  Widget _buildStickerSearch() {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.paneAltBg,
          borderRadius: BorderRadius.circular(18),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            const Icon(Icons.search, size: 18, color: AppColors.textSecondary),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: AppLocalizations.of(context)!.stickerSearchHint,
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            if (_searchQuery.isNotEmpty)
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => _searchCtrl.clear(),
                  child: const Icon(
                    Icons.cancel,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStickerBody() {
    // "Của tôi" không phụ thuộc danh mục bộ sticker hệ thống — vẫn dùng được khi
    // danh mục đang tải hoặc lỗi.
    if (_activeIndex == _mineIndex && _searchQuery.isEmpty) {
      return PersonalStickerGrid(
        onPickSticker: widget.onPickSticker,
        cellMaxExtent: _stickerCellMaxExtent,
        spacing: _stickerGridSpacing,
      );
    }

    if (_loadingPacks) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5),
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
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: _loadPacks,
              child: Text(
                AppLocalizations.of(context)!.retry,
                style: TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      );
    }

    // 1. Nếu đang tìm kiếm
    if (_searchQuery.isNotEmpty) {
      final filtered = _getSearchResults();
      return _buildGridSection(
        AppLocalizations.of(context)!.searchResultsTitle,
        filtered,
      );
    }

    // 2. Tab Gần đây
    if (_activeIndex == _recentIndex) {
      final recent = _recentStickers();
      if (recent.isEmpty) {
        return Center(
          child: Text(
            AppLocalizations.of(context)!.stickerNoRecent,
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
        );
      }
      return _buildGridSection(AppLocalizations.of(context)!.recentTab, recent);
    }

    // 3. Tab Pack bình thường
    if (_packs.isEmpty) {
      return Center(
        child: Text(
          AppLocalizations.of(context)!.stickerNoPacks,
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
      );
    }

    final activePack = _packs[_activeIndex];
    final stickers = _stickersByPackId[activePack.id];
    final loadingStickers = _loadingByPackId[activePack.id] == true;
    final errorStickers = _errorByPackId[activePack.id];

    if (stickers == null) {
      if (loadingStickers) {
        return const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        );
      }
      if (errorStickers != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                errorStickers,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: () => _loadStickersIfNeeded(activePack.id),
                child: Text(
                  AppLocalizations.of(context)!.retry,
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        );
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadStickersIfNeeded(activePack.id);
      });
      return const SizedBox.shrink();
    }

    if (stickers.isEmpty) {
      return Center(
        child: Text(
          AppLocalizations.of(context)!.stickerPackEmpty,
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
      );
    }

    return _buildGridSection(activePack.name, stickers);
  }

  Widget _buildGridSection(String title, List<Sticker> stickers) {
    // Giải mã đủ nét cho ô lớn nhất trên màn hình mật độ cao; chỉ đặt chiều
    // rộng để ảnh không vuông giữ nguyên tỉ lệ.
    final decodeWidth =
        (_stickerCellMaxExtent * MediaQuery.devicePixelRatioOf(context))
            .round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: _stickerCellMaxExtent,
              mainAxisSpacing: _stickerGridSpacing,
              crossAxisSpacing: _stickerGridSpacing,
            ),
            itemCount: stickers.length,
            itemBuilder: (context, i) {
              final s = stickers[i];
              return InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                onTap: () => widget.onPickSticker(s),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: CachedNetworkImage(
                    imageUrl: s.url,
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
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildStickerTabBar() {
    final showRecent = _recentIds.isNotEmpty;
    return Container(
      height: 48,
      color: AppColors.paneAltBg,
      child: Row(
        children: [
          // Arrow Trái
          IconButton(
            icon: const Icon(
              Icons.chevron_left,
              size: 20,
              color: AppColors.textSecondary,
            ),
            onPressed: () => _scrollPackList(-80),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32),
          ),
          // Danh sách pack
          Expanded(
            child: ListView(
              controller: _packScrollCtrl,
              scrollDirection: Axis.horizontal,
              children: [
                if (showRecent) _buildRecentTabIcon(),
                if (_personalStickersEnabled) _buildMineTabIcon(),
                for (int i = 0; i < _packs.length; i++) _buildPackTabIcon(i),
              ],
            ),
          ),
          // Arrow Phải
          IconButton(
            icon: const Icon(
              Icons.chevron_right,
              size: 20,
              color: AppColors.textSecondary,
            ),
            onPressed: () => _scrollPackList(80),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32),
          ),
          const VerticalDivider(
            width: 1,
            indent: 10,
            endIndent: 10,
            color: AppColors.divider,
          ),
          // Gear (Settings)
          IconButton(
            tooltip: AppLocalizations.of(context)!.stickerManage,
            icon: const Icon(
              Icons.settings_outlined,
              size: 18,
              color: AppColors.textSecondary,
            ),
            onPressed: () => AppToast.show(
              context,
              AppLocalizations.of(context)!.stickerManageComingSoon,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36),
          ),
          // Plus (Add)
          IconButton(
            tooltip: AppLocalizations.of(context)!.stickerAdd,
            icon: const Icon(
              Icons.add,
              size: 18,
              color: AppColors.textSecondary,
            ),
            onPressed: _personalStickersEnabled
                ? _startCreatingPersonalSticker
                : _showStickerStoreComingSoon,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36),
          ),
        ],
      ),
    );
  }

  void _showStickerStoreComingSoon() => AppToast.show(
    context,
    AppLocalizations.of(context)!.stickerStoreComingSoon,
  );

  /// Nút "Thêm sticker": chuyển sang "Của tôi" để sticker vừa tạo hiện ngay
  /// trước mắt, rồi mở luồng tạo.
  void _startCreatingPersonalSticker() {
    setState(() {
      _activeIndex = _mineIndex;
      _searchCtrl.clear();
    });
    unawaited(createPersonalStickerFromDevice(context));
  }

  static const IconData _mineIcon = Icons.person_outline;

  Widget _buildMineTabIcon() {
    final isActive = _activeIndex == _mineIndex;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Semantics(
          button: true,
          label: AppLocalizations.of(context)!.personalStickerTab,
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: () {
              setState(() {
                _activeIndex = _mineIndex;
                _searchCtrl.clear();
              });
            },
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: isActive ? AppColors.selected : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(
                _mineIcon,
                size: 18,
                color: isActive ? AppColors.brandBlue : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRecentTabIcon() {
    final isActive = _activeIndex == _recentIndex;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: () {
            setState(() {
              _activeIndex = _recentIndex;
              _searchCtrl.clear();
            });
          },
          borderRadius: BorderRadius.circular(6),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isActive ? AppColors.selected : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(
              Icons.access_time,
              size: 18,
              color: isActive ? AppColors.brandBlue : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPackTabIcon(int index) {
    final pack = _packs[index];
    final isActive = index == _activeIndex;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: () {
            setState(() {
              _activeIndex = index;
              _searchCtrl.clear();
            });
            _loadStickersIfNeeded(pack.id);
          },
          borderRadius: BorderRadius.circular(6),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isActive ? AppColors.selected : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            padding: const EdgeInsets.all(4),
            child: CachedNetworkImage(
              imageUrl: pack.coverUrl,
              fit: BoxFit.contain,
              memCacheWidth: 80,
              memCacheHeight: 80,
              errorWidget: (_, _, _) => Center(
                child: Text(
                  pack.name.isNotEmpty ? pack.name[0].toUpperCase() : '?',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isActive
                        ? AppColors.brandBlue
                        : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Bản desktop dùng cùng lưới chia nhóm với mobile, thêm thanh nhóm ở đáy —
  /// ô nhỏ hơn mobile vì popover chỉ rộng 360px mà vẫn muốn đủ 8 cột.
  Widget _buildEmojiTab() {
    return EmojiGridPanel(
      recentEmojis: _recentEmojis,
      onPick: _handlePickEmoji,
      cellExtent: 44,
      emojiSize: 24,
      showCategoryBar: true,
    );
  }

  Widget _buildGifTab() {
    return GifPickerPanel(onPickGif: widget.onPickGif);
  }
}
