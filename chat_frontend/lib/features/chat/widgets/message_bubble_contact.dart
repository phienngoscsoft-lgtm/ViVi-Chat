import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/widgets/app_toast.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/avatar.dart';
import '../../../data/models/contact_ref.dart';
import 'avatar_with_presence.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 012 — Thẻ danh thiếp (name card) kiểu Zalo: thẻ xanh gradient với
/// avatar + tên + @username + mã QR (sinh từ username), phần dưới là nút "Chat"
/// mở hội thoại với người trong thẻ. (App chưa có tính năng gọi nên ẩn nút Call.)
class MessageBubbleContact extends StatelessWidget {
  const MessageBubbleContact({
    super.key,
    required this.contact,
    required this.isMine,
    required this.myUserId,
    this.onOpenChat,
  });

  /// Snapshot info user trong card.
  final ContactRef contact;

  /// Tin được gửi bởi caller — giữ để tương thích; thẻ luôn màu xanh như Zalo.
  final bool isMine;

  /// User hiện tại — nếu `contact.userId` trùng thì tap "Chat" báo "Đây là
  /// chính bạn" (FR-015 defense-in-depth).
  final String myUserId;

  /// Callback khi user tap "Chat". Caller (chat_screen) push `/chat/<userId>`.
  /// Null = nút disable (vd preview ở màn forward).
  final ValueChanged<String>? onOpenChat;

  static const Color _cardTop = Color(0xFF2F6BF3);
  static const Color _cardBottom = Color(0xFF2D5FE0);

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 260, maxWidth: 300),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_cardBody(), _chatBar(context)],
        ),
      ),
    );
  }

  Widget _cardBody() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_cardTop, _cardBottom],
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              border: Border.fromBorderSide(
                BorderSide(color: Colors.white, width: 2),
              ),
            ),
            child: AvatarWithPresence(
              displayName: contact.displayName,
              seed: contact.userId,
              avatar: contact.avatarUrl != null
                  ? Avatar(
                      smallUrl: contact.avatarUrl!,
                      mediumUrl: contact.avatarUrl!,
                      largeUrl: contact.avatarUrl!,
                      xlargeUrl: contact.avatarUrl!,
                    )
                  : null,
              size: 46,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  contact.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '@${contact.username}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: Colors.white70),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
            ),
            child: QrImageView(
              data: '@${contact.username}',
              size: 56,
              padding: EdgeInsets.zero,
              backgroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _chatBar(BuildContext context) {
    return Material(
      color: AppColors.brandBlueSoft,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onOpenChat == null ? null : () => _onChat(context),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          child: Text(
            'Chat',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: onOpenChat == null
                  ? AppColors.textSecondary
                  : AppColors.brandBlue,
            ),
          ),
        ),
      ),
    );
  }

  void _onChat(BuildContext context) {
    if (contact.userId == myUserId) {
      AppToast.show(context, AppLocalizations.of(context)!.thisIsYou);
      return;
    }
    onOpenChat?.call(contact.userId);
  }
}
