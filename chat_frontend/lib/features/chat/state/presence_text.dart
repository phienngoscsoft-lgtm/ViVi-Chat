import '../../../data/models/user_presence.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 036 — Dòng chữ trạng thái kiểu Zalo.
///
/// Đặt cạnh state presence thay vì gom vào một file tiện ích chung: luật này
/// chỉ thuộc về trạng thái hoạt động, không thuộc về đâu khác.
String presenceLabel(
  UserPresence presence,
  AppLocalizations l10n, {
  required DateTime serverNow,
}) {
  if (presence.online) return l10n.active;

  final lastActiveAt = presence.lastActiveAt;
  if (lastActiveAt == null) return l10n.inactive;

  final elapsed = serverNow.difference(lastActiveAt);

  // Khoảng âm = đồng hồ thiết bị chạy nhanh hơn máy chủ nhiều hơn phần đã bù
  // được. Đọc an toàn nhất là coi như vừa mới truy cập, thay vì hiện một con
  // số vô lý.
  if (elapsed.isNegative) return l10n.active;

  if (elapsed.inMinutes < 1) return l10n.active;
  if (elapsed.inMinutes < Duration.minutesPerHour) {
    return l10n.lastSeenMinutesAgo(elapsed.inMinutes);
  }
  if (elapsed.inHours < Duration.hoursPerDay) {
    return l10n.lastSeenHoursAgo(elapsed.inHours);
  }
  return l10n.lastSeenDaysAgo(elapsed.inDays);
}
