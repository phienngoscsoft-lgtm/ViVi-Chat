import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/l10n/current_l10n.dart';

/// Pill xám phân tách các cụm tin nhắn theo ngày (Hôm nay / Hôm qua / dd/MM/yyyy).
/// Cách Zalo gom theo "biên ngày" thay vì cố định mỗi N tin một mốc.
class DateSeparator extends StatefulWidget {
  const DateSeparator({super.key, required this.label, this.registry});

  final String label;

  /// Nơi nhãn đang dựng tự ghi danh, để nhãn ngày nổi biết ngày của phần tin
  /// ở đầu khung (xem [DateSeparatorRegistry]).
  final DateSeparatorRegistry? registry;

  @override
  State<DateSeparator> createState() => _DateSeparatorState();
}

class _DateSeparatorState extends State<DateSeparator> {
  @override
  void initState() {
    super.initState();
    widget.registry?._mounted[this] = widget.label;
  }

  @override
  void didUpdateWidget(DateSeparator oldWidget) {
    super.didUpdateWidget(oldWidget);
    oldWidget.registry?._mounted.remove(this);
    widget.registry?._mounted[this] = widget.label;
  }

  @override
  void dispose() {
    widget.registry?._mounted.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(child: DatePill(label: widget.label)),
    );
  }
}

/// Viên nhãn ngày xám (cao 20) — dùng cho cả nhãn trong dòng tin lẫn nhãn
/// nổi ở đầu khung khi cuộn.
class DatePill extends StatelessWidget {
  const DatePill({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 20,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        // Xám ấm hợp với nền chat #F3F2F0 (nhãn ngày của Viber).
        color: const Color(0xFFBAB8BB),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          color: AppColors.textInverse,
          fontWeight: FontWeight.w500,
          height: 1.0,
        ),
      ),
    );
  }
}

/// Theo dõi các nhãn ngày đang dựng trong danh sách tin để biết **ngày của
/// phần tin ở mép trên khung** — Viber hiện ngày đó nổi ở đầu khung khi cuộn.
class DateSeparatorRegistry {
  final Map<State<DateSeparator>, String> _mounted = {};

  /// [labelsInOrder]: mọi nhãn ngày theo thứ tự thời gian (cũ → mới). Cần để
  /// suy ra ngày khi nhãn của ngày đang ở đầu khung đã cuộn khuất (không dựng).
  String? labelAtTop({
    required double viewportTop,
    required List<String> labelsInOrder,
  }) {
    String? aboveLabel;
    double aboveY = double.negativeInfinity;
    String? belowLabel;
    double belowY = double.infinity;
    for (final entry in _mounted.entries) {
      final box = entry.key.context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final y = box.localToGlobal(Offset.zero).dy;
      if (y <= viewportTop && y > aboveY) {
        aboveY = y;
        aboveLabel = entry.value;
      } else if (y > viewportTop && y < belowY) {
        belowY = y;
        belowLabel = entry.value;
      }
    }
    if (aboveLabel != null) return aboveLabel;
    if (belowLabel == null) return null;
    // Nhãn gần nhất nằm dưới mép trên → phần tin ở đầu khung thuộc ngày ngay
    // trước nó.
    final index = labelsInOrder.indexOf(belowLabel);
    return index > 0 ? labelsInOrder[index - 1] : null;
  }
}

/// Quy ước Zalo: "Hôm nay" / "Hôm qua" / "dd/MM/yyyy" cho các ngày khác.
String formatDateSeparator(DateTime ts, {DateTime? now}) {
  final today = _stripTime(now ?? DateTime.now());
  final date = _stripTime(ts);
  final diff = today.difference(date).inDays;
  if (diff == 0) return currentL10n().today;
  if (diff == 1) return currentL10n().yesterday;
  final dd = date.day.toString().padLeft(2, '0');
  final mm = date.month.toString().padLeft(2, '0');
  return '$dd/$mm/${date.year}';
}

DateTime _stripTime(DateTime dt) => DateTime(dt.year, dt.month, dt.day);
