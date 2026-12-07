import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import 'date_range_filter_dialog.dart' show DateRangeFilterResult;

class GlobalSearchDateDropdown extends StatefulWidget {
  const GlobalSearchDateDropdown({
    super.key,
    required this.layerLink,
    required this.initialFrom,
    required this.initialTo,
    required this.onConfirm,
    required this.onClose,
  });

  final LayerLink layerLink;
  final DateTime? initialFrom;
  final DateTime? initialTo;
  final ValueChanged<DateRangeFilterResult> onConfirm;
  final VoidCallback onClose;

  @override
  State<GlobalSearchDateDropdown> createState() =>
      _GlobalSearchDateDropdownState();
}

enum _ActiveInput { from, to }

class _GlobalSearchDateDropdownState extends State<GlobalSearchDateDropdown> {
  DateTime? _from;
  DateTime? _to;
  late DateTime _focusedMonth;
  bool _showPresets = true;
  _ActiveInput _active = _ActiveInput.from;

  @override
  void initState() {
    super.initState();
    _from = widget.initialFrom;
    _to = widget.initialTo;
    _focusedMonth = _from ?? DateTime.now();
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _onDayTap(DateTime day) {
    if (day.isAfter(DateTime.now())) return;
    setState(() {
      if (_active == _ActiveInput.from) {
        _from = DateTime(day.year, day.month, day.day);
        if (_to != null && _to!.isBefore(_from!)) _to = null;
        _active = _ActiveInput.to;
      } else {
        if (_from != null && day.isBefore(_from!)) {
          _from = DateTime(day.year, day.month, day.day);
          _to = null;
        } else {
          _to = DateTime(day.year, day.month, day.day, 23, 59, 59);
        }
      }
    });
  }

  void _applyPreset(int daysAgo) {
    final now = DateTime.now();
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final fromStart = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: daysAgo));
    widget.onConfirm(DateRangeFilterResult(from: fromStart, to: todayEnd));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isValidRange = _from != null && _to != null && !_from!.isAfter(_to!);

    return Stack(
      children: [
        // Invisible overlay listener to capture tap-outside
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
          targetAnchor: Alignment.bottomRight,
          followerAnchor: Alignment.topRight,
          child: Material(
            elevation: 8,
            shadowColor: Colors.black26,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 340,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE4E6EB)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: SingleChildScrollView(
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
                        label: l10n.last7Days,
                        onTap: () => _applyPreset(7),
                      ),
                      _PresetItem(
                        label: l10n.last30Days,
                        onTap: () => _applyPreset(30),
                      ),
                      _PresetItem(
                        label: l10n.last90Days,
                        onTap: () => _applyPreset(90),
                      ),
                      const SizedBox(height: 4),
                      const Divider(height: 1),
                    ],
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        l10n.selectTimeRange,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _DateField(
                            label: l10n.fromDate,
                            value: _from,
                            active: _active == _ActiveInput.from,
                            onTap: () =>
                                setState(() => _active = _ActiveInput.from),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _DateField(
                            label: l10n.toDate,
                            value: _to,
                            active: _active == _ActiveInput.to,
                            onTap: () =>
                                setState(() => _active = _ActiveInput.to),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _MonthCalendar(
                      focusedMonth: _focusedMonth,
                      from: _from,
                      to: _to,
                      onMonthChange: (m) => setState(() => _focusedMonth = m),
                      onDayTap: _onDayTap,
                    ),
                    const SizedBox(height: 4),
                    OverflowBar(
                      spacing: 4,
                      overflowSpacing: 4,
                      alignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: Size.zero,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () {
                            widget.onConfirm(
                              const DateRangeFilterResult(from: null, to: null),
                            );
                          },
                          child: Text(l10n.dateFilterClear),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: Size.zero,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: widget.onClose,
                          child: Text(l10n.cancel),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: Size.zero,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: !isValidRange
                              ? null
                              : () {
                                  widget.onConfirm(
                                    DateRangeFilterResult(from: _from, to: _to),
                                  );
                                },
                          child: Text(l10n.confirm),
                        ),
                      ],
                    ),
                  ],
                ),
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
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.suggestedTime,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              expanded ? Icons.expand_more : Icons.chevron_right,
              size: 18,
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
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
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
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(
            color: active ? const Color(0xFF0068FF) : const Color(0xFFE4E6EB),
            width: active ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                hasValue ? df.format(value!) : label,
                style: TextStyle(
                  fontSize: 12,
                  color: hasValue
                      ? const Color(0xFF1C1F23)
                      : const Color(0xFF757575),
                ),
              ),
            ),
            const Icon(
              Icons.calendar_today_outlined,
              size: 12,
              color: Color(0xFF757575),
            ),
          ],
        ),
      ),
    );
  }
}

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
    final leadingDays = firstOfMonth.weekday % 7;
    final daysInMonth = DateUtils.getDaysInMonth(
      focusedMonth.year,
      focusedMonth.month,
    );
    final today = DateTime.now();
    final now = DateTime(today.year, today.month, today.day);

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
        Row(
          children: [
            Expanded(
              child: Text(
                _monthLabel(context, focusedMonth),
                style: const TextStyle(
                  fontSize: 13,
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
        const _WeekdayRow(),
        const SizedBox(height: 4),
        GridView.count(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 7,
          mainAxisSpacing: 2,
          crossAxisSpacing: 2,
          childAspectRatio: 1.1,
          children: cells,
        ),
      ],
    );
  }

  static String _monthLabel(BuildContext context, DateTime d) {
    final locale = Localizations.localeOf(context).toString();
    return DateFormat.yMMMM(locale).format(d);
  }
}

class _NavArrow extends StatelessWidget {
  const _NavArrow({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return InkResponse(
      mouseCursor: WidgetStateMouseCursor.clickable,
      radius: 16,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(
          icon,
          size: 18,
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
                  fontSize: 11,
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
        ? const Color(0xFF0068FF)
        : inRange
        ? const Color(0xFFE8F2FF)
        : Colors.transparent;
    final fg = disabled
        ? const Color(0xFF757575).withOpacity(0.4)
        : selected
        ? Colors.white
        : const Color(0xFF1C1F23);
    final borderRadius = selected
        ? BorderRadius.circular(20)
        : BorderRadius.circular(4);

    return Material(
      color: bg,
      borderRadius: borderRadius,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        borderRadius: borderRadius,
        onTap: onTap,
        child: Center(
          child: Text(
            '$day',
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              color: fg,
            ),
          ),
        ),
      ),
    );
  }
}
