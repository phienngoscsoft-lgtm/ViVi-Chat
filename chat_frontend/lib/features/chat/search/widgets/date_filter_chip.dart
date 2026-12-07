import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../l10n/app_localizations.dart';

class DateFilterRange {
  final DateTime? from;
  final DateTime? to;
  const DateFilterRange(this.from, this.to);

  bool get isActive => from != null || to != null;
}

/// Chip "Ngày gửi" + dropdown overlay floating (style Zalo).
/// Tap chip → overlay neo dưới chip qua [LayerLink]; tap outside → đóng.
class DateFilterChip extends StatefulWidget {
  const DateFilterChip({
    super.key,
    required this.range,
    required this.onChanged,
  });

  final DateFilterRange range;
  final ValueChanged<DateFilterRange> onChanged;

  static final _df = DateFormat('dd/MM/yyyy');

  @override
  State<DateFilterChip> createState() => _DateFilterChipState();
}

class _DateFilterChipState extends State<DateFilterChip> {
  final _layerLink = LayerLink();
  OverlayEntry? _overlay;

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String get _label {
    final r = widget.range;
    final l10n = AppLocalizations.of(context)!;
    if (!r.isActive) return l10n.dateSent;
    final df = DateFilterChip._df;
    if (r.from != null && r.to != null) {
      if (_sameDay(r.from!, r.to!)) return df.format(r.from!);
      return '${df.format(r.from!)} – ${df.format(r.to!)}';
    }
    if (r.from != null) return l10n.fromWithDate(df.format(r.from!));
    return l10n.toWithDate(df.format(r.to!));
  }

  @override
  void dispose() {
    _overlay?.remove();
    super.dispose();
  }

  void _toggle() {
    if (_overlay != null) {
      _close();
    } else {
      _showOverlay();
    }
  }

  void _close() {
    _overlay?.remove();
    _overlay = null;
    if (mounted) setState(() {});
  }

  void _showOverlay() {
    _overlay = OverlayEntry(
      builder: (_) => _DateDropdown(
        layerLink: _layerLink,
        initial: widget.range,
        onClose: _close,
        onConfirm: (r) {
          widget.onChanged(r);
          _close();
        },
      ),
    );
    Overlay.of(context).insert(_overlay!);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.range.isActive;
    final open = _overlay != null;
    final highlight = active || open;

    return CompositedTransformTarget(
      link: _layerLink,
      child: Material(
        color: highlight
            ? AppColors.brandBlue.withValues(alpha: 0.12)
            : AppColors.paneAltBg,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          borderRadius: BorderRadius.circular(20),
          onTap: _toggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 14,
                  color: highlight
                      ? AppColors.brandBlue
                      : AppColors.textPrimary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: highlight
                          ? AppColors.brandBlue
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                  size: 16,
                  color: highlight
                      ? AppColors.brandBlue
                      : AppColors.textPrimary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Dropdown overlay ───────────────────────────────────────────────

class _DateDropdown extends StatefulWidget {
  const _DateDropdown({
    required this.layerLink,
    required this.initial,
    required this.onClose,
    required this.onConfirm,
  });

  final LayerLink layerLink;
  final DateFilterRange initial;
  final VoidCallback onClose;
  final ValueChanged<DateFilterRange> onConfirm;

  @override
  State<_DateDropdown> createState() => _DateDropdownState();
}

enum _ActiveInput { from, to }

class _DateDropdownState extends State<_DateDropdown> {
  late DateTime? _from;
  late DateTime? _to;
  late DateTime _focusedMonth;
  bool _showPresets = true;
  _ActiveInput _active = _ActiveInput.from;

  @override
  void initState() {
    super.initState();
    _from = widget.initial.from;
    _to = widget.initial.to;
    _focusedMonth = _from ?? DateTime.now();
  }

  void _onDayTap(DateTime day) {
    if (day.isAfter(DateTime.now())) return;
    setState(() {
      if (_active == _ActiveInput.from) {
        _from = day;
        if (_to != null && _to!.isBefore(day)) _to = null;
        // Auto-switch sang "Đến ngày" cho UX nhanh hơn.
        _active = _ActiveInput.to;
      } else {
        if (_from != null && day.isBefore(_from!)) {
          // Nếu tap ngày trước "from" → set lại "from".
          _from = day;
          _to = null;
        } else {
          _to = day;
        }
      }
    });
  }

  void _applyPreset(int daysAgo) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _to = today;
      _from = daysAgo == 0 ? today : today.subtract(Duration(days: daysAgo));
      _focusedMonth = _from!;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Lớp invisible bắt tap-outside để đóng overlay.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onClose,
          ),
        ),
        CompositedTransformFollower(
          link: widget.layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 6),
          // Chip "Ngày gửi" nằm gần mép phải pane → neo dropdown bằng mép
          // phải để mở rộng sang TRÁI, tránh overflow ra ngoài pane (340px
          // wide không fit nếu mở sang phải từ chip).
          targetAnchor: Alignment.bottomRight,
          followerAnchor: Alignment.topRight,
          child: Material(
            elevation: 8,
            shadowColor: Colors.black26,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 340,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: AppColors.paneBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PresetHeader(
                    expanded: _showPresets,
                    onToggle: () =>
                        setState(() => _showPresets = !_showPresets),
                  ),
                  if (_showPresets) ...[
                    _PresetItem(
                      label: AppLocalizations.of(context)!.today,
                      onTap: () => _applyPreset(0),
                    ),
                    _PresetItem(
                      label: AppLocalizations.of(context)!.last7Days,
                      onTap: () => _applyPreset(7),
                    ),
                    _PresetItem(
                      label: AppLocalizations.of(context)!.last30Days,
                      onTap: () => _applyPreset(30),
                    ),
                    _PresetItem(
                      label: AppLocalizations.of(context)!.last90Days,
                      onTap: () => _applyPreset(90),
                    ),
                    const SizedBox(height: 4),
                    const Divider(height: 1),
                  ],
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      AppLocalizations.of(context)!.selectTimeRange,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _DateField(
                          label: AppLocalizations.of(context)!.fromDate,
                          value: _from,
                          active: _active == _ActiveInput.from,
                          onTap: () =>
                              setState(() => _active = _ActiveInput.from),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _DateField(
                          label: AppLocalizations.of(context)!.toDate,
                          value: _to,
                          active: _active == _ActiveInput.to,
                          onTap: () =>
                              setState(() => _active = _ActiveInput.to),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _MonthCalendar(
                    focusedMonth: _focusedMonth,
                    from: _from,
                    to: _to,
                    onMonthChange: (m) => setState(() => _focusedMonth = m),
                    onDayTap: _onDayTap,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () {
                          widget.onConfirm(const DateFilterRange(null, null));
                        },
                        child: Text(AppLocalizations.of(context)!.cancel),
                      ),
                      const SizedBox(width: 4),
                      FilledButton(
                        onPressed: (_from == null && _to == null)
                            ? null
                            : () =>
                                  widget.onConfirm(DateFilterRange(_from, _to)),
                        child: Text(AppLocalizations.of(context)!.confirm),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PresetHeader extends StatelessWidget {
  const _PresetHeader({required this.expanded, required this.onToggle});

  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onToggle,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.suggestedTime,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              expanded ? Icons.expand_more : Icons.chevron_right,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetItem extends StatelessWidget {
  const _PresetItem({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
        child: Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.active,
    required this.onTap,
  });

  final String label;
  final DateTime? value;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('dd/MM/yyyy');
    final hasValue = value != null;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(
            color: active ? AppColors.brandBlue : AppColors.divider,
            width: active ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                hasValue ? df.format(value!) : label,
                style: TextStyle(
                  fontSize: 13,
                  color: hasValue
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
            ),
            const Icon(
              Icons.calendar_today_outlined,
              size: 14,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Inline month calendar (style Zalo) ─────────────────────────────

class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.focusedMonth,
    required this.from,
    required this.to,
    required this.onMonthChange,
    required this.onDayTap,
  });

  final DateTime focusedMonth;
  final DateTime? from;
  final DateTime? to;
  final ValueChanged<DateTime> onMonthChange;
  final ValueChanged<DateTime> onDayTap;

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final firstOfMonth = DateTime(focusedMonth.year, focusedMonth.month, 1);
    // Tuần bắt đầu Chủ Nhật theo Zalo (CN T2 T3 T4 T5 T6 T7).
    // weekday 1=Mon..7=Sun → CN có weekday=7. leadingDays để CN cột 0:
    //   weekday 7 (CN) → 0 leading; 1 (T2) → 1; 2 (T3) → 2; ...
    final leadingDays = firstOfMonth.weekday % 7;
    final daysInMonth = DateUtils.getDaysInMonth(
      focusedMonth.year,
      focusedMonth.month,
    );
    final today = DateTime.now();
    final now = DateTime(today.year, today.month, today.day);

    // 6 hàng × 7 ô = 42 — chứa tối đa tháng có 31 ngày + leading.
    final cells = <Widget>[];
    for (int i = 0; i < 42; i++) {
      final dayIndex = i - leadingDays + 1;
      if (dayIndex < 1 || dayIndex > daysInMonth) {
        cells.add(const SizedBox.shrink());
        continue;
      }
      final date = DateTime(focusedMonth.year, focusedMonth.month, dayIndex);
      final isFuture = date.isAfter(now);
      final isFrom = from != null && _sameDay(date, from!);
      final isTo = to != null && _sameDay(date, to!);
      final inRange =
          from != null &&
          to != null &&
          date.isAfter(from!) &&
          date.isBefore(to!);

      cells.add(
        _DayCell(
          day: dayIndex,
          disabled: isFuture,
          isStart: isFrom,
          isEnd: isTo,
          inRange: inRange,
          onTap: isFuture ? null : () => onDayTap(date),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header tháng + nav. Dùng InkWell thuần (không IconButton) để tránh
        // RawTooltip layer gây lỗi paint-transform với CompositedTransformFollower
        // khi overlay rebuild sau setState.
        Row(
          children: [
            Expanded(
              child: Text(
                _monthLabel(context, focusedMonth),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _NavArrow(
              icon: Icons.chevron_left,
              onTap: () => onMonthChange(
                DateTime(focusedMonth.year, focusedMonth.month - 1, 1),
              ),
            ),
            _NavArrow(
              icon: Icons.chevron_right,
              onTap:
                  (focusedMonth.year == now.year &&
                      focusedMonth.month == now.month)
                  ? null
                  : () => onMonthChange(
                      DateTime(focusedMonth.year, focusedMonth.month + 1, 1),
                    ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        // Hàng tiêu đề thứ
        const _WeekdayRow(),
        const SizedBox(height: 4),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 7,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
          childAspectRatio: 1.05,
          children: cells,
        ),
      ],
    );
  }

  /// Capitalize tháng + năm: "Tháng 5, 2026".
  static String _monthLabel(BuildContext context, DateTime d) {
    final locale = Localizations.localeOf(context).toString();
    return DateFormat.yMMMM(locale).format(d);
  }
}

/// Nav arrow plain InkWell (không IconButton/Tooltip) — tránh RawTooltip layer
/// đụng RenderFollowerLayer của overlay khi rebuild sau setState.
class _NavArrow extends StatelessWidget {
  const _NavArrow({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return InkResponse(
      mouseCursor: WidgetStateMouseCursor.clickable,
      radius: 18,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(
          icon,
          size: 20,
          color: disabled
              ? AppColors.textSecondary.withValues(alpha: 0.4)
              : AppColors.textPrimary,
        ),
      ),
    );
  }
}

class _WeekdayRow extends StatelessWidget {
  const _WeekdayRow();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final labels = [
      l10n.weekdayCn,
      l10n.weekdayT2,
      l10n.weekdayT3,
      l10n.weekdayT4,
      l10n.weekdayT5,
      l10n.weekdayT6,
      l10n.weekdayT7,
    ];
    return Row(
      children: [
        for (final l in labels)
          Expanded(
            child: Center(
              child: Text(
                l,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.disabled,
    required this.isStart,
    required this.isEnd,
    required this.inRange,
    required this.onTap,
  });

  final int day;
  final bool disabled;
  final bool isStart;
  final bool isEnd;
  final bool inRange;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final selected = isStart || isEnd;
    final bg = selected
        ? AppColors.brandBlue.withValues(alpha: 0.16)
        : inRange
        ? AppColors.brandBlue.withValues(alpha: 0.08)
        : Colors.transparent;
    final fg = disabled
        ? AppColors.textSecondary.withValues(alpha: 0.4)
        : selected
        ? AppColors.brandBlue
        : AppColors.textPrimary;
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: selected
            ? const BorderSide(color: AppColors.brandBlue, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Center(
          child: Text(
            '$day',
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}
