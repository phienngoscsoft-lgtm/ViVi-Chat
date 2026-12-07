import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/sticker.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 011 — Render sticker trong bubble. Không khung bubble, không
/// padding, kích thước theo [Sticker.renderSize] (FR-007).
/// Fallback placeholder khi `sticker = null` (sticker đã bị hard-delete —
/// FR-015) hoặc khi network/URL lỗi.
///
/// Khi tin sticker xuất hiện lần đầu trong phiên, sticker "nảy" nhẹ vào
/// (scale-in + fade). Hiệu ứng chỉ chạy đúng một lần cho mỗi tin nhờ
/// [animationKey] — cuộn qua lại làm ListView dựng lại bubble cũng không nảy lại.
class MessageBubbleSticker extends StatefulWidget {
  const MessageBubbleSticker({
    super.key,
    required this.sticker,
    this.animationKey,
  });

  /// Key nhận diện wrapper hiệu ứng xuất hiện (dùng trong widget test).
  /// `CachedNetworkImage` cũng có ScaleTransition/FadeTransition nội bộ nên
  /// không thể phân biệt bằng byType.
  static const Key appearWrapperKey = ValueKey('sticker-appear');

  /// Null = sticker không khả dụng (đã bị admin xoá khỏi DB).
  final Sticker? sticker;

  /// Khóa ổn định (thường là message id) để hiệu ứng xuất hiện chỉ chạy một
  /// lần cho mỗi tin. Null → không chạy hiệu ứng (hiển thị tĩnh ngay).
  final String? animationKey;

  @override
  State<MessageBubbleSticker> createState() => _MessageBubbleStickerState();
}

class _MessageBubbleStickerState extends State<MessageBubbleSticker>
    with SingleTickerProviderStateMixin {
  /// Các tin đã phát hiệu ứng xuất hiện trong phiên này. Static để sống sót
  /// qua việc ListView dispose/tái dựng bubble khi cuộn → không nảy lại.
  static final Set<String> _animatedKeys = {};

  static const Duration _appearDuration = Duration(milliseconds: 280);

  AnimationController? _controller;
  Animation<double>? _scale;
  Animation<double>? _fade;

  @override
  void initState() {
    super.initState();
    final key = widget.animationKey;
    if (key == null || _animatedKeys.contains(key)) return;

    _animatedKeys.add(key);
    final controller = AnimationController(
      vsync: this,
      duration: _appearDuration,
    );
    _scale = Tween<double>(
      begin: 0.5,
      end: 1.0,
    ).animate(CurvedAnimation(parent: controller, curve: Curves.easeOutBack));
    _fade = CurvedAnimation(parent: controller, curve: Curves.easeOut);
    _controller = controller;
    controller.forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sticker = widget.sticker;
    if (sticker == null) {
      return const _UnavailablePlaceholder();
    }
    final size = sticker.renderSize();
    // Giải mã theo pixel vật lý — dùng kích thước logic thì màn Retina bị mờ.
    // Chỉ đặt chiều rộng để ảnh giữ tỉ lệ gốc.
    final decodeWidth = (size.width * MediaQuery.devicePixelRatioOf(context))
        .round();
    final Widget image = CachedNetworkImage(
      imageUrl: sticker.url,
      width: size.width,
      height: size.height,
      fit: BoxFit.contain,
      memCacheWidth: decodeWidth,
      placeholder: (_, _) => SizedBox(
        width: size.width,
        height: size.height,
        child: const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      errorWidget: (_, _, _) => const _UnavailablePlaceholder(),
    );

    final controller = _controller;
    if (controller == null) return image;
    return FadeTransition(
      key: MessageBubbleSticker.appearWrapperKey,
      opacity: _fade!,
      child: ScaleTransition(scale: _scale!, child: image),
    );
  }
}

class _UnavailablePlaceholder extends StatelessWidget {
  const _UnavailablePlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: Sticker.targetSide,
      height: Sticker.targetSide,
      decoration: BoxDecoration(
        color: AppColors.paneAltBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.image_not_supported_outlined,
            size: 28,
            color: AppColors.textSecondary,
          ),
          SizedBox(height: 4),
          Text(
            AppLocalizations.of(context)!.stickerUnavailable,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
