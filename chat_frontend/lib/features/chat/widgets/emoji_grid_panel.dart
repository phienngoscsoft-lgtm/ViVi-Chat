import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../emoji/emoji_catalog.dart';
import '../../../l10n/app_localizations.dart';

/// Lưới emoji cuộn dọc liền mạch, chia theo nhóm có tiêu đề — kiểu bảng emoji
/// của Zalo: mở ra là thấy ngay "Gần đây" rồi tới các nhóm, không phải chuyển
/// tab để tìm. Bật [showCategoryBar] để thêm thanh biểu tượng nhóm ở đáy, chạm
/// vào là nhảy thẳng tới nhóm đó.
class EmojiGridPanel extends StatefulWidget {
  const EmojiGridPanel({
    super.key,
    required this.recentEmojis,
    required this.onPick,
    this.cellExtent = 56,
    this.emojiSize = 28,
    this.showCategoryBar = false,
  });

  /// Emoji dùng gần đây, xếp trước mọi nhóm. Rỗng thì không hiện mục này.
  final List<String> recentEmojis;
  final ValueChanged<String> onPick;

  /// Cạnh tối đa của một ô — số cột tự suy ra theo bề ngang khả dụng nên lưới
  /// vẫn cân trên cả điện thoại hẹp lẫn cửa sổ máy tính rộng.
  final double cellExtent;
  final double emojiSize;

  /// Thanh biểu tượng nhóm ở đáy. Biến thể mobile đã có thanh nguồn riêng ở
  /// trên cùng nên để tắt, tránh hai thanh điều hướng chồng vai trò.
  final bool showCategoryBar;

  /// Font emoji hệ thống phải khai báo tường minh: trên Flutter Web CanvasKit
  /// không có font emoji mặc định, thiếu fallback thì glyph render rỗng.
  static const List<String> emojiFontFallback = [
    'Apple Color Emoji',
    'Segoe UI Emoji',
    'Noto Color Emoji',
    'Twemoji Mozilla',
  ];

  @override
  State<EmojiGridPanel> createState() => _EmojiGridPanelState();
}

class _EmojiGridPanelState extends State<EmojiGridPanel> {
  /// Chiều cao cố định của dải tiêu đề nhóm. Phải là hằng số chứ không để
  /// text tự co: vị trí từng nhóm được tính bằng tay để thanh nhóm ở đáy nhảy
  /// đúng chỗ, mà nhóm nằm ngoài màn hình thì chưa được layout để đo.
  static const double _sectionTitleHeight = 32;
  static const double _gridHorizontalPadding = 6;
  static const double _trailingGap = 8;

  final ScrollController _scrollCtrl = ScrollController();

  /// Mốc cuộn (px) của từng nhóm đang hiển thị, tính lại mỗi khi bề ngang đổi.
  List<double> _sectionOffsets = const [];
  int _activeSection = 0;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_syncActiveSectionWithScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_syncActiveSectionWithScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  List<EmojiSection> get _sections => [
    if (widget.recentEmojis.isNotEmpty)
      EmojiSection(
        title: AppLocalizations.of(context)!.recentTab,
        icon: Icons.access_time,
        emojis: widget.recentEmojis,
      ),
    ...emojiSections,
  ];

  int _columnsFor(double availableWidth) {
    final gridWidth = availableWidth - _gridHorizontalPadding * 2;
    if (gridWidth <= 0) return 1;
    return math.max(1, (gridWidth / widget.cellExtent).ceil());
  }

  /// Cao dồn của các nhóm phía trên — dùng làm mốc nhảy. Ô emoji vuông nên
  /// chiều cao một hàng bằng đúng bề ngang một cột.
  List<double> _computeSectionOffsets(
    List<EmojiSection> sections,
    double availableWidth,
  ) {
    final columns = _columnsFor(availableWidth);
    final cellSize = (availableWidth - _gridHorizontalPadding * 2) / columns;
    final offsets = <double>[];
    var runningHeight = 0.0;
    for (final section in sections) {
      offsets.add(runningHeight);
      final rows = (section.emojis.length / columns).ceil();
      runningHeight += _sectionTitleHeight + rows * cellSize;
    }
    return offsets;
  }

  void _syncActiveSectionWithScroll() {
    if (_sectionOffsets.isEmpty || !_scrollCtrl.hasClients) return;
    final position = _scrollCtrl.position;
    // Nhóm cuối thường ngắn hơn một màn hình nên không bao giờ chạm tới mốc
    // của nó; chạm đáy thì coi như đang ở nhóm cuối.
    final next = position.pixels >= position.maxScrollExtent - 1
        ? _sectionOffsets.length - 1
        : _lastSectionAtOrBefore(position.pixels);
    if (next != _activeSection) {
      setState(() => _activeSection = next);
    }
  }

  int _lastSectionAtOrBefore(double pixels) {
    var index = 0;
    for (var i = 0; i < _sectionOffsets.length; i++) {
      if (_sectionOffsets[i] <= pixels + 1) index = i;
    }
    return index;
  }

  void _jumpToSection(int index) {
    if (!_scrollCtrl.hasClients || index >= _sectionOffsets.length) return;
    setState(() => _activeSection = index);
    _scrollCtrl.animateTo(
      _sectionOffsets[index].clamp(0.0, _scrollCtrl.position.maxScrollExtent),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _columnsFor(constraints.maxWidth);
        _sectionOffsets = _computeSectionOffsets(
          sections,
          constraints.maxWidth,
        );
        if (_activeSection >= sections.length) _activeSection = 0;

        return Column(
          children: [
            Expanded(
              child: CustomScrollView(
                controller: _scrollCtrl,
                slivers: [
                  for (final section in sections) ...[
                    _buildSectionTitle(section.title),
                    _buildEmojiGrid(section.emojis, columns),
                  ],
                  const SliverToBoxAdapter(
                    child: SizedBox(height: _trailingGap),
                  ),
                ],
              ),
            ),
            if (widget.showCategoryBar) ...[
              const Divider(height: 1, color: AppColors.divider),
              _EmojiCategoryBar(
                sections: sections,
                activeIndex: _activeSection,
                onSelect: _jumpToSection,
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildSectionTitle(String title) {
    return SliverToBoxAdapter(
      child: SizedBox(
        height: _sectionTitleHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmojiGrid(List<String> emojis, int columns) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: _gridHorizontalPadding),
      sliver: SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
        ),
        itemCount: emojis.length,
        itemBuilder: (context, index) => _EmojiCell(
          emoji: emojis[index],
          size: widget.emojiSize,
          onTap: () => widget.onPick(emojis[index]),
        ),
      ),
    );
  }
}

/// Thanh nhóm ở đáy bảng emoji: mỗi nhóm một biểu tượng, nhóm đang xem được
/// tô nền và đổi màu như tab đang chọn.
class _EmojiCategoryBar extends StatelessWidget {
  const _EmojiCategoryBar({
    required this.sections,
    required this.activeIndex,
    required this.onSelect,
  });

  final List<EmojiSection> sections;
  final int activeIndex;
  final ValueChanged<int> onSelect;

  static const double height = 44;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      color: AppColors.paneAltBg,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        itemCount: sections.length,
        itemBuilder: (context, index) {
          final isActive = index == activeIndex;
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Semantics(
                label: sections[index].title,
                selected: isActive,
                button: true,
                child: InkWell(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  onTap: () => onSelect(index),
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 34,
                    height: 32,
                    decoration: BoxDecoration(
                      color: isActive ? AppColors.selected : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      sections[index].icon,
                      size: 18,
                      color: isActive
                          ? AppColors.brandBlue
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EmojiCell extends StatelessWidget {
  const _EmojiCell({
    required this.emoji,
    required this.size,
    required this.onTap,
  });

  final String emoji;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Center(
        child: Text(
          emoji,
          style: TextStyle(
            fontSize: size,
            height: 1.0,
            fontFamilyFallback: EmojiGridPanel.emojiFontFallback,
          ),
        ),
      ),
    );
  }
}
