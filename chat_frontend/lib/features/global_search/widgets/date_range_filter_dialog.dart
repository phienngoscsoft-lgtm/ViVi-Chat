import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';

/// Khoảng thời gian được dialog trả về.
///
/// `null` (giá trị return của [Navigator.pop] không có argument) = user đóng
/// dialog không chọn gì → caller giữ nguyên filter cũ.
///
/// `DateRangeFilterResult.cleared` = user bấm "Xoá" → caller phải clear filter.
///
/// Có `from` + `to` = user chọn xong khoảng cụ thể.
class DateRangeFilterResult {
  final DateTime? from;
  final DateTime? to;

  const DateRangeFilterResult({this.from, this.to});

  static const cleared = DateRangeFilterResult();
  bool get isCleared => from == null && to == null;
}

/// Preset thời gian gợi ý (Zalo-style). Tính `from` lùi từ thời điểm hiện
/// tại; `to` luôn là cuối ngày hôm nay (end-of-day để bao trùm tin nhắn vừa
/// gửi).
class _Preset {
  final String Function(AppLocalizations l10n) getLabel;
  final Duration window;
  const _Preset(this.getLabel, this.window);

  DateTime fromOf(DateTime now) {
    final start = DateTime(now.year, now.month, now.day);
    return start.subtract(window);
  }
}

final _presets = <_Preset>[
  _Preset((l10n) => l10n.last7Days, const Duration(days: 7)),
  _Preset((l10n) => l10n.last30Days, const Duration(days: 30)),
  _Preset((l10n) => l10n.last90Days, const Duration(days: 90)),
  _Preset((l10n) => l10n.last365Days, const Duration(days: 365)),
];

/// Mở dialog chọn khoảng thời gian. Trả `null` nếu user dismiss, hoặc một
/// [DateRangeFilterResult] khi user xác nhận (chọn preset / áp dụng range tuỳ
/// chọn / bấm xoá).
Future<DateRangeFilterResult?> showDateRangeFilterDialog(
  BuildContext context, {
  DateTime? initialFrom,
  DateTime? initialTo,
}) {
  return showDialog<DateRangeFilterResult>(
    context: context,
    builder: (_) =>
        DateRangeFilterDialog(initialFrom: initialFrom, initialTo: initialTo),
  );
}

class DateRangeFilterDialog extends StatefulWidget {
  const DateRangeFilterDialog({super.key, this.initialFrom, this.initialTo});

  final DateTime? initialFrom;
  final DateTime? initialTo;

  @override
  State<DateRangeFilterDialog> createState() => _DateRangeFilterDialogState();
}

class _DateRangeFilterDialogState extends State<DateRangeFilterDialog> {
  DateTime? _from;
  DateTime? _to;

  @override
  void initState() {
    super.initState();
    _from = widget.initialFrom;
    _to = widget.initialTo;
  }

  bool get _isValidRange =>
      _from != null && _to != null && !_from!.isAfter(_to!);

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final initial = isFrom ? (_from ?? now) : (_to ?? now);
    final first = DateTime(now.year - 5);
    // KHÔNG truyền `locale:` vì app chưa khai báo `flutter_localizations` —
    // nếu truyền 'vi' không có delegate sẽ throw. Tạm dùng default (en); khi
    // app bật localizations thì đổi cùng MaterialApp.
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: now,
      locale: Localizations.localeOf(context),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = DateTime(picked.year, picked.month, picked.day);
      } else {
        // End-of-day để khoảng [from, to) bao trùm trọn ngày được chọn.
        _to = DateTime(picked.year, picked.month, picked.day, 23, 59, 59);
      }
    });
  }

  void _applyPreset(_Preset preset) {
    final now = DateTime.now();
    final from = preset.fromOf(now);
    final to = DateTime(now.year, now.month, now.day, 23, 59, 59);
    Navigator.of(context).pop(DateRangeFilterResult(from: from, to: to));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SuggestionSection(onPick: _applyPreset),
              const Divider(height: 24, color: AppColors.divider),
              _SectionTitle(l10n.selectTimeRange),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _DateField(
                      hint: l10n.fromDate,
                      value: _from,
                      onTap: () => _pickDate(isFrom: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DateField(
                      hint: l10n.toDate,
                      value: _to,
                      onTap: () => _pickDate(isFrom: false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(DateRangeFilterResult.cleared),
                    child: Text(l10n.dateFilterClear),
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    onPressed: _isValidRange
                        ? () => Navigator.of(
                            context,
                          ).pop(DateRangeFilterResult(from: _from, to: _to))
                        : null,
                    child: Text(l10n.dateFilterApply),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: AppColors.textPrimary,
    ),
  );
}

/// Section "Gợi ý thời gian" — Zalo design là một tile với chevron right.
/// Khi tap mở list các preset (ở đây inline thay vì submenu để giảm clicks).
class _SuggestionSection extends StatefulWidget {
  const _SuggestionSection({required this.onPick});
  final void Function(_Preset) onPick;

  @override
  State<_SuggestionSection> createState() => _SuggestionSectionState();
}

class _SuggestionSectionState extends State<_SuggestionSection> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(child: _SectionTitle(l10n.suggestedTime)),
                Icon(
                  _expanded
                      ? Icons.keyboard_arrow_down
                      : Icons.keyboard_arrow_right,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        if (_expanded)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in _presets)
                ActionChip(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  label: Text(p.getLabel(AppLocalizations.of(context)!)),
                  onPressed: () => widget.onPick(p),
                  backgroundColor: AppColors.paneAltBg,
                  side: const BorderSide(color: AppColors.divider),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.hint,
    required this.value,
    required this.onTap,
  });

  final String hint;
  final DateTime? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.divider),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value == null ? hint : _formatDate(value!),
                style: TextStyle(
                  fontSize: 13,
                  color: value == null
                      ? AppColors.textSecondary
                      : AppColors.textPrimary,
                ),
              ),
            ),
            const Icon(
              Icons.calendar_today_outlined,
              size: 16,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }

  static String _formatDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}';
  }
}
