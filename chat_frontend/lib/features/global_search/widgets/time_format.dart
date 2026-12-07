import '../../../core/l10n/current_l10n.dart';

/// Format thời gian tin nhắn theo phong cách Zalo:
///   - Trong ngày: "HH:mm"
///   - Trong tuần (≤ 7 ngày): "N ngày"
///   - Cùng năm: "dd/MM"
///   - Năm khác: "dd/MM/yyyy"
String formatHitTime(DateTime ts, {DateTime? now}) {
  final ref = now ?? DateTime.now();
  final diff = ref.difference(ts);
  final sameDay =
      ts.year == ref.year && ts.month == ref.month && ts.day == ref.day;
  if (sameDay) {
    final h = ts.hour.toString().padLeft(2, '0');
    final m = ts.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
  if (diff.inDays >= 1 && diff.inDays <= 7) {
    return currentL10n().daysShort(diff.inDays);
  }
  final dd = ts.day.toString().padLeft(2, '0');
  final mm = ts.month.toString().padLeft(2, '0');
  if (ts.year == ref.year) return '$dd/$mm';
  return '$dd/$mm/${ts.year}';
}
