import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/call.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 017 — Bubble lịch sử cuộc gọi (`contentType=call`, FR-007).
/// Hiển thị icon + nhãn theo outcome; chạm để gọi lại (callback từ parent).
class MessageBubbleCall extends StatelessWidget {
  final CallRef call;

  /// Nhãn fallback từ server ("Cuộc gọi thoại · 4:32") — nguồn sự thật hiển thị.
  final String text;
  final bool isMine;
  final VoidCallback? onCallBack;

  const MessageBubbleCall({
    super.key,
    required this.call,
    required this.text,
    required this.isMine,
    this.onCallBack,
  });

  @override
  Widget build(BuildContext context) {
    // Nhỡ/bận với người NHẬN là cuộc gọi lỡ → đỏ để đập vào mắt (khuôn Zalo).
    final missedForViewer =
        (call.outcome == 'missed' || call.outcome == 'busy') && !isMine;
    final iconColor = missedForViewer ? Colors.red : AppColors.brandBlue;

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onCallBack,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              call.isVideo
                  ? Icons.videocam
                  : (missedForViewer ? Icons.phone_missed : Icons.phone),
              size: 20,
              color: iconColor,
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text.isNotEmpty
                    ? text
                    : (call.isVideo
                          ? AppLocalizations.of(context)!.callKindVideo
                          : AppLocalizations.of(context)!.callKindVoice),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: missedForViewer ? Colors.red : AppColors.textPrimary,
                ),
              ),
              if (onCallBack != null)
                Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Text(
                    AppLocalizations.of(context)!.callBack,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.brandBlue,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
