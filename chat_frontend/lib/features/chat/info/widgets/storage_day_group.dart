import '../../../../l10n/app_localizations.dart';

// ─── Helpers ────────────────────────────────────────────────────────────

class DayGroup<T> {
  DayGroup(this.day, this.items);
  final DateTime day;
  final List<T> items;
}

List<DayGroup<T>> groupByDay<T>(List<T> items, DateTime Function(T) tsOf) {
  final groups = <DayGroup<T>>[];
  DateTime? currentKey;
  for (final it in items) {
    final ts = tsOf(it).toLocal();
    final key = DateTime(ts.year, ts.month, ts.day);
    if (currentKey == null || currentKey != key) {
      groups.add(DayGroup<T>(key, [it]));
      currentKey = key;
    } else {
      groups.last.items.add(it);
    }
  }
  return groups;
}

String formatDayHeaderMobile(DateTime day, AppLocalizations l10n) {
  final months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final monthStr = months[day.month - 1];
  return '$monthStr ${day.day}, ${day.year}';
}
