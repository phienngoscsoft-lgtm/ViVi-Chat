import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/text/vietnamese_fold.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/avatar.dart';
import '../../widgets/avatar_with_presence.dart';
import '../../../../l10n/app_localizations.dart';

/// Một lựa chọn sender trong dropdown — caller hoặc người khác trong hội thoại.
class SenderOption {
  final String id;
  final String label; // "Bạn" hoặc displayName của người gửi
  final String avatarSeed;

  /// Ảnh đại diện — null thì chip hiện chữ cái đầu của [label].
  final Avatar? avatar;

  const SenderOption({
    required this.id,
    required this.label,
    required this.avatarSeed,
    this.avatar,
  });
}

/// Từ số lựa chọn này trở lên mới hiện ô tìm tên — DM chỉ có 2 người, nhóm nhỏ
/// nhìn là thấy hết, ô tìm chỉ chiếm chỗ.
const _searchBoxMinOptions = 7;

const _menuWidth = 260.0;
const _menuMaxHeight = 360.0;
const _menuMinHeight = 160.0;
const _menuGap = 6.0;

/// Khoảng chừa với mép cửa sổ khi quyết định popup bung sang trái hay phải.
const _windowEdgeMargin = 8.0;

/// Chip "Người gửi" + dropdown chọn người gửi (DM hoặc nhóm).
/// Single-select; selected = null = không filter (tất cả).
class SenderFilterChip extends StatefulWidget {
  const SenderFilterChip({
    super.key,
    required this.options,
    required this.selectedId,
    required this.onSelected,
  });

  final List<SenderOption> options;
  final String? selectedId;
  final ValueChanged<String?> onSelected;

  @override
  State<SenderFilterChip> createState() => _SenderFilterChipState();
}

class _SenderFilterChipState extends State<SenderFilterChip> {
  final _link = LayerLink();
  final _menu = OverlayPortalController();

  // Đo lại mỗi lần mở: chip nằm sát mép phải (panel tìm kiếm PC) thì popup
  // canh theo mép phải chip, cửa sổ thấp thì popup thấp lại — showMenu cũ tự
  // né mép màn hình, overlay thì phải tự làm.
  bool _alignToChipRight = false;
  double _menuHeightLimit = _menuMaxHeight;

  void _toggleMenu() {
    if (_menu.isShowing) {
      _menu.hide();
      return;
    }
    final chip = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final chipRect = MatrixUtils.transformRect(
      chip.getTransformTo(overlay),
      Offset.zero & chip.size,
    );
    final spaceBelow =
        overlay.size.height - chipRect.bottom - _menuGap - _windowEdgeMargin;
    setState(() {
      _alignToChipRight =
          chipRect.left + _menuWidth > overlay.size.width - _windowEdgeMargin;
      _menuHeightLimit = spaceBelow.clamp(_menuMinHeight, _menuMaxHeight);
    });
    _menu.show();
  }

  void _select(String? senderId) {
    _menu.hide();
    if (senderId != widget.selectedId) widget.onSelected(senderId);
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selectedId != null
        ? widget.options.where((o) => o.id == widget.selectedId).firstOrNull
        : null;
    final active = selected != null;
    final label = selected?.label ?? AppLocalizations.of(context)!.sender;
    final color = active ? AppColors.brandBlue : AppColors.textPrimary;

    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _menu,
        overlayChildBuilder: (_) => _SenderMenu(
          link: _link,
          alignToChipRight: _alignToChipRight,
          maxHeight: _menuHeightLimit,
          options: widget.options,
          selectedId: widget.selectedId,
          onSelected: _select,
          onDismiss: _menu.hide,
        ),
        child: Material(
          color: active
              ? AppColors.brandBlue.withValues(alpha: 0.12)
              : AppColors.paneAltBg,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            borderRadius: BorderRadius.circular(20),
            onTap: _toggleMenu,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.person_outline, size: 16, color: color),
                  const SizedBox(width: 4),
                  // Flexible: panel hẹp hoặc tên người gửi dài → ellipsis thay
                  // vì tràn (cùng cách DateFilterChip).
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.keyboard_arrow_down, size: 16, color: color),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Popup bám dưới chip: ô tìm tên (khi đủ đông) + "Bỏ lọc" + danh sách người.
class _SenderMenu extends StatefulWidget {
  const _SenderMenu({
    required this.link,
    required this.alignToChipRight,
    required this.maxHeight,
    required this.options,
    required this.selectedId,
    required this.onSelected,
    required this.onDismiss,
  });

  final LayerLink link;
  final bool alignToChipRight;
  final double maxHeight;
  final List<SenderOption> options;
  final String? selectedId;
  final ValueChanged<String?> onSelected;
  final VoidCallback onDismiss;

  @override
  State<_SenderMenu> createState() => _SenderMenuState();
}

class _SenderMenuState extends State<_SenderMenu> {
  String _foldedQuery = '';
  final _menuFocus = FocusNode(debugLabel: 'sender-menu');
  final _searchFocus = FocusNode(debugLabel: 'sender-menu-search');

  bool get _showSearchBox => widget.options.length >= _searchBoxMinOptions;

  @override
  void initState() {
    super.initState();
    // Không dùng `autofocus`: nó bị bỏ qua khi màn hình đã có chỗ giữ focus
    // (ô soạn tin...), mà trong app thật gần như luôn có. Phải giành focus
    // thẳng thì Escape và gõ tìm tên mới chạy.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final platform = Theme.of(context).platform;
      // Điện thoại: không tự bật bàn phím che mất danh sách — người dùng
      // thường cuộn chọn chứ không gõ.
      final isTouchPlatform =
          platform == TargetPlatform.android || platform == TargetPlatform.iOS;
      (_showSearchBox && !isTouchPlatform ? _searchFocus : _menuFocus)
          .requestFocus();
    });
  }

  @override
  void dispose() {
    _menuFocus.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  List<SenderOption> get _visibleOptions => _foldedQuery.isEmpty
      ? widget.options
      : widget.options
            .where((o) => foldVietnamese(o.label).contains(_foldedQuery))
            .toList();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final visible = _visibleOptions;

    // Popup là overlay chứ không phải route như showMenu cũ → phải tự chặn nút
    // Back (tablet Android) để chỉ đóng popup, không đóng cả màn hình.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onDismiss();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): widget.onDismiss,
        },
        // Ô tìm hoặc chính popup giữ focus → Escape nổi bọt lên tới đây.
        child: Focus(
          focusNode: _menuFocus,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onDismiss,
                ),
              ),
              CompositedTransformFollower(
                link: widget.link,
                showWhenUnlinked: false,
                offset: const Offset(0, _menuGap),
                targetAnchor: widget.alignToChipRight
                    ? Alignment.bottomRight
                    : Alignment.bottomLeft,
                followerAnchor: widget.alignToChipRight
                    ? Alignment.topRight
                    : Alignment.topLeft,
                child: Align(
                  alignment: widget.alignToChipRight
                      ? Alignment.topRight
                      : Alignment.topLeft,
                  child: Material(
                    elevation: 8,
                    color: AppColors.paneBg,
                    borderRadius: BorderRadius.circular(12),
                    clipBehavior: Clip.antiAlias,
                    child: ConstrainedBox(
                      constraints: BoxConstraints.tightFor(
                        width: _menuWidth,
                      ).copyWith(maxHeight: widget.maxHeight),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_showSearchBox)
                            _SearchBox(
                              focusNode: _searchFocus,
                              hint: l10n.search,
                              onChanged: (value) => setState(
                                () =>
                                    _foldedQuery = foldVietnamese(value.trim()),
                              ),
                            ),
                          if (widget.selectedId != null)
                            _MenuTile(
                              leading: const Icon(
                                Icons.close,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                              label: l10n.clearFilter,
                              selected: false,
                              onTap: () => widget.onSelected(null),
                            ),
                          if (visible.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                l10n.globalSearchEmptyResult,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            )
                          else
                            Flexible(
                              child: ListView.builder(
                                shrinkWrap: true,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                itemCount: visible.length,
                                itemBuilder: (_, i) {
                                  final option = visible[i];
                                  return _MenuTile(
                                    leading: AvatarWithPresence(
                                      displayName: option.label,
                                      seed: option.avatarSeed,
                                      avatar: option.avatar,
                                      size: 28,
                                    ),
                                    label: option.label,
                                    selected: widget.selectedId == option.id,
                                    onTap: () => widget.onSelected(option.id),
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.focusNode,
    required this.hint,
    required this.onChanged,
  });

  final FocusNode focusNode;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: TextField(
        focusNode: focusNode,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search, size: 16),
          isDense: true,
          filled: true,
          fillColor: AppColors.paneAltBg,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.leading,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Widget leading;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14),
              ),
            ),
            if (selected)
              const Icon(Icons.check, size: 18, color: AppColors.brandBlue),
          ],
        ),
      ),
    );
  }
}
