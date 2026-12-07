import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/formatted_text_palette.dart';
import '../../../data/models/message_text_format.dart';
import '../../../l10n/app_localizations.dart';
import '../text/rich_composer/composer_format_state.dart';
import 'rich_composer_controller.dart';

/// Thanh định dạng văn bản kiểu Zalo PC (feature 040, FR-002).
///
/// Mở bằng nút "Aa" hoặc `Cmd/Ctrl+Shift+X`. Mỗi nút gọi thẳng
/// [RichComposerController]; trạng thái bật/tắt đọc lại từ controller mỗi khi
/// chữ hoặc vùng chọn đổi. Bọc trong `TextFieldTapRegion` để bấm nút không làm ô
/// soạn mất focus.
///
/// Trên web, bấm vào thanh vẫn làm ô nhập ẩn của trình duyệt mất focus và vùng
/// chọn có thể bị đặt lại trước khi nút kịp chạy; menu cỡ/màu thì chiếm hẳn
/// focus. Nên thanh ghi lại vùng chọn ngay lúc nhấn chuột xuống và trả lại trước
/// mỗi thao tác.
class ComposerFormatToolbar extends StatefulWidget {
  const ComposerFormatToolbar({
    super.key,
    required this.controller,
    required this.onAfterAction,
    this.isExpanded = false,
    this.onToggleExpanded,
  });

  final RichComposerController controller;

  /// Trả focus về ô soạn sau mỗi thao tác.
  final VoidCallback onAfterAction;

  final bool isExpanded;

  /// `null` → ẩn nút phóng to (điện thoại).
  final VoidCallback? onToggleExpanded;

  static bool get _usesCommandKey =>
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// Nhãn phím tắt theo nền tảng: `⌘B` trên Apple, `Ctrl+B` nơi khác.
  static String shortcutLabel(String key, {bool shift = false}) {
    if (_usesCommandKey) return '${shift ? '⇧' : ''}⌘$key';
    return 'Ctrl+${shift ? 'Shift+' : ''}$key';
  }

  @override
  State<ComposerFormatToolbar> createState() => _ComposerFormatToolbarState();
}

class _ComposerFormatToolbarState extends State<ComposerFormatToolbar> {
  RichComposerController get controller => widget.controller;

  TextSelection? _selectionAtPointerDown;

  void _run(VoidCallback action) {
    final saved = _selectionAtPointerDown;
    if (saved != null && saved.isValid && controller.selection != saved) {
      controller.selection = saved;
    }
    action();
    widget.onAfterAction();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TextFieldTapRegion(
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _selectionAtPointerDown = controller.selection,
        child: _buildBar(context, l10n),
      ),
    );
  }

  Widget _buildBar(BuildContext context, AppLocalizations l10n) {
    return Container(
      width: double.infinity,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: _buttons(context, l10n)),
        ),
      ),
    );
  }

  List<Widget> _buttons(BuildContext context, AppLocalizations l10n) {
    final style = controller.activeStyle;
    final listLine = controller.activeListLine;
    final run = _run;
    final shortcutLabel = ComposerFormatToolbar.shortcutLabel;

    Widget flagButton(InlineFlag flag, String tooltip, Widget label) =>
        _ToolbarButton(
          tooltip: tooltip,
          active: style.has(flag),
          onTap: () => run(() => controller.toggleFlag(flag)),
          child: label,
        );

    return [
      flagButton(
        InlineFlag.bold,
        '${l10n.formatBold} (${shortcutLabel('B')})',
        const _GlyphLabel('B', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      flagButton(
        InlineFlag.italic,
        '${l10n.formatItalic} (${shortcutLabel('I')})',
        const _GlyphLabel('I', style: TextStyle(fontStyle: FontStyle.italic)),
      ),
      flagButton(
        InlineFlag.underline,
        '${l10n.formatUnderline} (${shortcutLabel('U')})',
        const _GlyphLabel(
          'U',
          style: TextStyle(decoration: TextDecoration.underline),
        ),
      ),
      flagButton(
        InlineFlag.strike,
        l10n.formatStrike,
        const _GlyphLabel(
          'S',
          style: TextStyle(decoration: TextDecoration.lineThrough),
        ),
      ),
      flagButton(
        InlineFlag.code,
        l10n.formatCode,
        const _GlyphLabel(
          '</>',
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: ['Menlo', 'Consolas', 'Courier New'],
            fontSize: 13,
          ),
        ),
      ),
      const _ToolbarDivider(),
      _FontSizeMenu(
        current: style.size,
        onSelected: (size) => run(() => controller.setSize(size)),
      ),
      _TextColorMenu(
        current: style.color,
        onSelected: (color) => run(() => controller.setColor(color)),
      ),
      _ToolbarButton(
        tooltip: l10n.formatClear,
        onTap: () => run(controller.clearFormatting),
        child: const Icon(Icons.format_clear, size: 20),
      ),
      const _ToolbarDivider(),
      _ToolbarButton(
        tooltip: l10n.formatBulletList,
        active: listLine?.type == ListType.bullet,
        onTap: () => run(() => controller.toggleList(ListType.bullet)),
        child: const Icon(Icons.format_list_bulleted, size: 20),
      ),
      _ToolbarButton(
        tooltip: l10n.formatNumberedList,
        active: listLine?.type == ListType.ordered,
        onTap: () => run(() => controller.toggleList(ListType.ordered)),
        child: const Icon(Icons.format_list_numbered, size: 20),
      ),
      _ToolbarButton(
        tooltip: '${l10n.formatIndent} (Tab)',
        onTap: listLine == null || listLine.level >= kMaxListLevel
            ? null
            : () => run(controller.indentList),
        child: const Icon(Icons.format_indent_increase, size: 20),
      ),
      _ToolbarButton(
        tooltip: '${l10n.formatOutdent} (Shift+Tab)',
        onTap: listLine == null ? null : () => run(controller.outdentList),
        child: const Icon(Icons.format_indent_decrease, size: 20),
      ),
      const _ToolbarDivider(),
      _ToolbarButton(
        tooltip: '${l10n.formatUndo} (${shortcutLabel('Z')})',
        onTap: controller.canUndo ? () => run(controller.undo) : null,
        child: const Icon(Icons.undo, size: 20),
      ),
      _ToolbarButton(
        tooltip:
            '${l10n.formatRedo} (${ComposerFormatToolbar._usesCommandKey ? shortcutLabel('Z', shift: true) : shortcutLabel('Y')})',
        onTap: controller.canRedo ? () => run(controller.redo) : null,
        child: const Icon(Icons.redo, size: 20),
      ),
      if (widget.onToggleExpanded != null) ...[
        const _ToolbarDivider(),
        _ToolbarButton(
          tooltip: widget.isExpanded
              ? l10n.formatCollapseComposer
              : l10n.formatExpandComposer,
          active: widget.isExpanded,
          onTap: widget.onToggleExpanded,
          child: Icon(
            widget.isExpanded ? Icons.close_fullscreen : Icons.open_in_full,
            size: 18,
          ),
        ),
      ],
    ];
  }
}

class _GlyphLabel extends StatelessWidget {
  const _GlyphLabel(this.glyph, {required this.style});

  final String glyph;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Text(
    glyph,
    style: const TextStyle(
      fontSize: 16,
      color: AppColors.textPrimary,
    ).merge(style),
  );
}

class _ToolbarDivider extends StatelessWidget {
  const _ToolbarDivider();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 18,
    margin: const EdgeInsets.symmetric(horizontal: 4),
    color: AppColors.divider,
  );
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.active = false,
  });

  final String tooltip;
  final VoidCallback? onTap;
  final Widget child;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        mouseCursor: enabled
            ? WidgetStateMouseCursor.clickable
            : SystemMouseCursors.basic,
        onTap: onTap,
        radius: 20,
        child: Container(
          width: 34,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? AppColors.selected : null,
            borderRadius: BorderRadius.circular(6),
          ),
          child: IconTheme.merge(
            data: IconThemeData(
              color: enabled
                  ? (active ? AppColors.brandBlue : AppColors.composerIcon)
                  : AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            child: Opacity(opacity: enabled ? 1 : 0.5, child: child),
          ),
        ),
      ),
    );
  }
}

/// Lựa chọn trong menu cỡ chữ. Bọc lại vì `PopupMenuButton` hiểu giá trị `null`
/// là "đã huỷ" — không chọn được "Thường".
class _SizeChoice {
  const _SizeChoice(this.size);
  final TextSizeLevel? size;
}

class _FontSizeMenu extends StatelessWidget {
  const _FontSizeMenu({required this.current, required this.onSelected});

  final TextSizeLevel? current;
  final ValueChanged<TextSizeLevel?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final options = <(TextSizeLevel?, String)>[
      (TextSizeLevel.small, l10n.formatSizeSmall),
      (null, l10n.formatSizeNormal),
      (TextSizeLevel.large, l10n.formatSizeLarge),
      (TextSizeLevel.extraLarge, l10n.formatSizeExtraLarge),
    ];
    return PopupMenuButton<_SizeChoice>(
      tooltip: l10n.formatFontSize,
      onSelected: (choice) => onSelected(choice.size),
      itemBuilder: (_) => [
        for (final (size, label) in options)
          CheckedPopupMenuItem(
            value: _SizeChoice(size),
            checked: current == size,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14 * FormattedTextPalette.sizeFactorOf(size),
              ),
            ),
          ),
      ],
      child: const _MenuAnchorLabel(icon: Icons.format_size),
    );
  }
}

class _ColorChoice {
  const _ColorChoice(this.color);
  final TextColorToken? color;
}

class _TextColorMenu extends StatelessWidget {
  const _TextColorMenu({required this.current, required this.onSelected});

  final TextColorToken? current;
  final ValueChanged<TextColorToken?> onSelected;

  String _labelOf(AppLocalizations l10n, TextColorToken? color) =>
      switch (color) {
        null => l10n.formatColorDefault,
        TextColorToken.red => l10n.formatColorRed,
        TextColorToken.orange => l10n.formatColorOrange,
        TextColorToken.yellow => l10n.formatColorYellow,
        TextColorToken.green => l10n.formatColorGreen,
        TextColorToken.blue => l10n.formatColorBlue,
        TextColorToken.purple => l10n.formatColorPurple,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PopupMenuButton<_ColorChoice>(
      tooltip: l10n.formatTextColor,
      onSelected: (choice) => onSelected(choice.color),
      itemBuilder: (_) => [
        for (final color in [null, ...TextColorToken.values])
          CheckedPopupMenuItem(
            value: _ColorChoice(color),
            checked: current == color,
            child: Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: color == null
                        ? AppColors.textPrimary
                        : FormattedTextPalette.colorOf(color),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Text(_labelOf(l10n, color)),
              ],
            ),
          ),
      ],
      child: _MenuAnchorLabel(
        icon: Icons.format_color_text,
        iconColor: current == null
            ? null
            : FormattedTextPalette.colorOf(current!),
      ),
    );
  }
}

class _MenuAnchorLabel extends StatelessWidget {
  const _MenuAnchorLabel({required this.icon, this.iconColor});

  final IconData icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 40,
    height: 32,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 20, color: iconColor ?? AppColors.composerIcon),
        const Icon(
          Icons.arrow_drop_down,
          size: 16,
          color: AppColors.textSecondary,
        ),
      ],
    ),
  );
}
