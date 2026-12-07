import 'dart:async';
import 'package:flutter/material.dart';

import '../../data/models/avatar.dart';
import '../../features/chat/emoji/chomp_emoticon.dart';
import '../../features/chat/widgets/avatar_with_presence.dart';

/// In-App Notification Banner style Zalo - slides down from the top of the screen
/// when a message is received in the foreground.
/// Supports swipe-up to dismiss, tap to navigate, and auto-dismiss after 4 seconds.
class InAppNotificationBanner {
  InAppNotificationBanner._();

  static OverlayEntry? _current;

  static void show({
    required BuildContext context,
    required String title,
    required String body,
    required VoidCallback onTap,
    Avatar? avatar,
    required String seed,
  }) {
    // Dismiss the current banner instantly if visible to display the new message immediately
    _current?.remove();
    _current = null;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) {
        return Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          left: 16,
          right: 16,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: _NotificationBannerWidget(
                title: title,
                body: body,
                avatar: avatar,
                seed: seed,
                onTap: onTap,
                onDismiss: () {
                  if (_current == entry) {
                    entry.remove();
                    _current = null;
                  }
                },
              ),
            ),
          ),
        );
      },
    );

    overlay.insert(entry);
    _current = entry;
  }

  static void dismissCurrent() {
    _current?.remove();
    _current = null;
  }
}

class _NotificationBannerWidget extends StatefulWidget {
  const _NotificationBannerWidget({
    required this.title,
    required this.body,
    this.avatar,
    required this.seed,
    required this.onTap,
    required this.onDismiss,
  });

  final String title;
  final String body;
  final Avatar? avatar;
  final String seed;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  State<_NotificationBannerWidget> createState() =>
      _NotificationBannerWidgetState();
}

class _NotificationBannerWidgetState extends State<_NotificationBannerWidget>
    with SingleTickerProviderStateMixin {
  static const TextStyle _bodyStyle = TextStyle(
    color: Color(0xFF7589A3), // Style matching AppColors.textSecondary
    fontSize: 13,
  );

  late final AnimationController _ctrl;
  late final Animation<Offset> _offsetAnimation;
  late final Animation<double> _fadeAnimation;
  bool _dismissing = false;
  Timer? _autoDismissTimer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    _offsetAnimation = Tween<Offset>(
      begin: const Offset(0, -1.2), // starts above the screen view boundary
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));

    _fadeAnimation = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);

    _ctrl.forward();

    // Auto-dismiss after 4 seconds
    _autoDismissTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !_dismissing) {
        _animateOutAndDismiss();
      }
    });
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _animateOutAndDismiss() async {
    if (_dismissing) return;
    setState(() {
      _dismissing = true;
    });
    _autoDismissTimer?.cancel();
    await _ctrl.reverse();
    widget.onDismiss();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _offsetAnimation,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: Dismissible(
          key: UniqueKey(),
          direction: DismissDirection.up,
          onDismissed: (_) {
            widget.onDismiss();
          },
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              mouseCursor: WidgetStateMouseCursor.clickable,
              onTap: () {
                _animateOutAndDismiss();
                widget.onTap();
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFEBECF0), width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    AvatarWithPresence(
                      displayName: widget.title,
                      seed: widget.seed,
                      avatar: widget.avatar,
                      size: 40,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Color(
                                0xFF081C36,
                              ), // Style matching AppColors.textPrimary
                              fontSize: 14,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text.rich(
                            TextSpan(
                              // `:v` vẽ thành biểu tượng như trong bong bóng chat.
                              children: splitChompEmoticons(
                                widget.body,
                                style: _bodyStyle,
                                token: standaloneChompEmoticonPattern,
                              ),
                            ),
                            style: _bodyStyle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: Color(0xFF7589A3),
                      ),
                      onPressed: _animateOutAndDismiss,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      splashRadius: 18,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
