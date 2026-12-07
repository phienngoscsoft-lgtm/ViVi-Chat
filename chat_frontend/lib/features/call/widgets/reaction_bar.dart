import 'package:flutter/material.dart';

import '../../../core/call/call_interaction_constants.dart';

/// Feature 021 — Bảng emoji rút gọn để thả reaction (FR-006). Mở dưới dạng
/// bottom sheet tối, một chạm là gửi rồi đóng. Không dùng full emoji picker để
/// thao tác nhanh (nghiên cứu D6).
Future<void> showReactionBar(
  BuildContext context, {
  required ValueChanged<String> onPick,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF1D3038),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final emoji in kReactionEmojis)
                _ReactionButton(
                  emoji: emoji,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onPick(emoji);
                  },
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _ReactionButton extends StatelessWidget {
  final String emoji;
  final VoidCallback onTap;

  const _ReactionButton({required this.emoji, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      key: Key('reaction-emoji-$emoji'),
      borderRadius: BorderRadius.circular(28),
      onTap: onTap,
      child: Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: Colors.white10,
          shape: BoxShape.circle,
        ),
        child: Text(emoji, style: const TextStyle(fontSize: 28)),
      ),
    );
  }
}
