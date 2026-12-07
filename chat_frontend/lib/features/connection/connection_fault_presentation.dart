import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/connection_monitor.dart';

/// Cách hiển thị một [ConnectionFault]: nói thẳng lỗi thuộc về ai, bằng màu và
/// bằng chữ.
///
/// Tách khỏi widget để câu chữ và màu sắc của từng loại sự cố nằm một chỗ duy
/// nhất — banner, hộp chi tiết và bất kỳ nơi nào cần sau này đều dùng chung.
class ConnectionFaultPresentation {
  final String title;
  final String hint;
  final String blameLabel;
  final IconData icon;
  final Color background;
  final Color foreground;

  const ConnectionFaultPresentation({
    required this.title,
    required this.hint,
    required this.blameLabel,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  static ConnectionFaultPresentation? of(
    BuildContext context,
    ConnectionFault fault,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Đỏ = phía máy chủ (người dùng không tự sửa được, cần báo quản trị viên).
    // Hổ phách = phía người dùng (có thể tự xử lý). Xám lam = chưa kết luận.
    final clientColors = isDark
        ? (bg: const Color(0xFF4A3A12), fg: const Color(0xFFFFE0A3))
        : (bg: const Color(0xFFFFF3D6), fg: const Color(0xFF7A5300));
    final serverColors = isDark
        ? (bg: const Color(0xFF4D1F1F), fg: const Color(0xFFFFC9C9))
        : (bg: const Color(0xFFFFE3E3), fg: const Color(0xFF8C1D1D));
    final neutralColors = isDark
        ? (bg: const Color(0xFF2B3440), fg: const Color(0xFFCBD7E4))
        : (bg: const Color(0xFFE8EEF5), fg: const Color(0xFF35485C));

    return switch (fault) {
      ConnectionFault.none => null,
      ConnectionFault.deviceOffline => ConnectionFaultPresentation(
        title: l10n.connectionDeviceOfflineTitle,
        hint: l10n.connectionDeviceOfflineHint,
        blameLabel: l10n.connectionBlameClient,
        icon: Icons.wifi_off_rounded,
        background: clientColors.bg,
        foreground: clientColors.fg,
      ),
      ConnectionFault.networkPathBroken => ConnectionFaultPresentation(
        title: l10n.connectionNetworkBrokenTitle,
        hint: l10n.connectionNetworkBrokenHint,
        blameLabel: l10n.connectionBlameClient,
        icon: Icons.signal_wifi_statusbar_connected_no_internet_4_rounded,
        background: clientColors.bg,
        foreground: clientColors.fg,
      ),
      ConnectionFault.serverUnavailable => ConnectionFaultPresentation(
        title: l10n.connectionServerUnavailableTitle,
        hint: l10n.connectionServerUnavailableHint,
        blameLabel: l10n.connectionBlameServer,
        icon: Icons.cloud_off_rounded,
        background: serverColors.bg,
        foreground: serverColors.fg,
      ),
      ConnectionFault.serverDegraded => ConnectionFaultPresentation(
        title: l10n.connectionServerDegradedTitle,
        hint: l10n.connectionServerDegradedHint,
        blameLabel: l10n.connectionBlameServer,
        icon: Icons.warning_amber_rounded,
        background: serverColors.bg,
        foreground: serverColors.fg,
      ),
      ConnectionFault.slowLink => ConnectionFaultPresentation(
        title: l10n.connectionSlowLinkTitle,
        hint: l10n.connectionSlowLinkHint,
        // Không dùng nhãn "Do mạng của bạn": bằng chứng chỉ đủ để nghiêng về
        // đường truyền, chưa đủ để khẳng định (xem ConnectionFault.slowLink).
        blameLabel: l10n.connectionBlameLikelyNetwork,
        icon: Icons.network_check_rounded,
        background: clientColors.bg,
        foreground: clientColors.fg,
      ),
      ConnectionFault.realtimeUnavailable => ConnectionFaultPresentation(
        title: l10n.connectionRealtimeUnavailableTitle,
        hint: l10n.connectionRealtimeUnavailableHint,
        blameLabel: l10n.connectionBlameUndetermined,
        icon: Icons.bolt_rounded,
        background: neutralColors.bg,
        foreground: neutralColors.fg,
      ),
      ConnectionFault.undetermined => ConnectionFaultPresentation(
        title: l10n.connectionUndeterminedTitle,
        hint: l10n.connectionUndeterminedHint,
        blameLabel: l10n.connectionBlameUndetermined,
        icon: Icons.help_outline_rounded,
        background: neutralColors.bg,
        foreground: neutralColors.fg,
      ),
    };
  }
}
