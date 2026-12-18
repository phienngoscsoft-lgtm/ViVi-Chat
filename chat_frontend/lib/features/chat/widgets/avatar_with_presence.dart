import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/app_assets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/avatar.dart';

/// Avatar tròn với online dot (góc dưới-phải) và verified tick (góc trên-phải).
///
/// Feature 015 — Nếu [avatar] non-null, render Image.network với URL phù hợp
/// kích thước. Khi tải lỗi hoặc avatar = null → fallback chữ cái đầu trên nền
/// màu sinh deterministic từ [seed] (giữ behavior cũ — không bao giờ hiển thị
/// ô trống / "ảnh vỡ"; FR-008, SC-003).
class AvatarWithPresence extends StatelessWidget {
  const AvatarWithPresence({
    super.key,
    required this.displayName,
    required this.seed,
    this.avatar,
    this.size = 48,
    this.isOnline = false,
    this.isVerified = false,
    this.useGenericPersonFallback = false,
  });

  final String displayName;
  final String seed;
  final Avatar? avatar;
  final double size;
  final bool isOnline;
  final bool isVerified;

  /// Chưa có ảnh thì hiện hình người vô diện xám thay cho chữ cái đầu.
  ///
  /// Dành cho màn hình cuộc gọi: ở đó ảnh chiếm gần hết khung nhìn và phải khớp
  /// với UI cuộc gọi native trên mobile (xem `defaultCallAvatarAsset`) — hai
  /// nền tảng hiện hai thứ khác nhau cho cùng một người gọi thì rất lộ. Danh
  /// sách và khung chat vẫn giữ chữ cái đầu vì ở cỡ nhỏ, chữ cái phân biệt
  /// người tốt hơn một hình xám giống hệt nhau.
  final bool useGenericPersonFallback;

  static const List<Color> _palette = [
    Color(0xFF1877F2),
    Color(0xFFEF4444),
    Color(0xFFF59E0B),
    Color(0xFF10B981),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFF14B8A6),
    Color(0xFF6366F1),
  ];

  Color get _bgColor => colorForSeed(seed);

  /// Màu nền chữ cái đầu cho người/nhóm chưa có ảnh — dùng chung cho chỗ vẽ
  /// ảnh lớn (đầu bảng Info) để cùng một người luôn cùng một màu.
  static Color colorForSeed(String seed) {
    final hash = seed.codeUnits.fold<int>(
      0,
      (a, b) => (a * 31 + b) & 0x7fffffff,
    );
    return _palette[hash % _palette.length];
  }

  String get _initial {
    if (displayName.isEmpty) return '?';
    return displayName.characters.first.toUpperCase();
  }

  Widget _fallback() {
    if (useGenericPersonFallback) {
      return Image.asset(
        defaultAvatarAsset,
        width: size,
        height: size,
        fit: BoxFit.cover,
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: _bgColor, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        _initial,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: size * 0.4,
        ),
      ),
    );
  }

  Widget _imageOrFallback() {
    if (displayName == 'My Documents' || displayName == 'Truyền file') {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF68B0FF), Color(0xFF0068FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              Icons.folder_open,
              color: Colors.white.withOpacity(0.9),
              size: size * 0.55,
            ),
            Positioned(
              bottom: size * 0.22,
              child: Icon(Icons.cloud, color: Colors.white, size: size * 0.28),
            ),
          ],
        ),
      );
    }

    if (displayName == 'Media Box') {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Icon(Icons.category, color: Colors.indigo, size: size * 0.55),
      );
    }

    if (displayName == 'Fiza') {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Icon(Icons.widgets, color: Colors.deepPurple, size: size * 0.55),
      );
    }

    final dto = avatar;
    if (dto == null) {
      return _fallback();
    }
    final url = dto.urlForSize(size);
    // Chữ cái đầu LUÔN nằm dưới; ảnh fade-in ĐÈ LÊN TRÊN. Nhờ vậy không bao giờ
    // lộ nền trắng giữa chừng (tránh nháy "chữ → trắng → ảnh"). Ảnh dùng
    // CachedNetworkImageProvider nên vẫn cache đĩa: vào lại hội thoại thì ảnh có
    // sẵn, hiện ngay trên nền chữ cái, không nháy.
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            _fallback(),
            Image(
              image: CachedNetworkImageProvider(url),
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              // Ảnh đã cache (nạp đồng bộ) → hiện ngay, không fade. Ảnh tải mới →
              // fade-in mượt đè lên chữ cái.
              frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                if (wasSynchronouslyLoaded) return child;
                return AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  child: child,
                );
              },
              // Lỗi tải → để trống, chữ cái phía dưới lộ ra (FR-008, SC-003).
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dotSize = (size * 0.25).clamp(8.0, 14.0);
    final tickSize = (size * 0.3).clamp(10.0, 16.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _imageOrFallback(),
          if (isOnline)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: dotSize,
                height: dotSize,
                decoration: BoxDecoration(
                  color: AppColors.onlineGreen,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.paneBg, width: 2),
                ),
              ),
            ),
          if (isVerified)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                width: tickSize,
                height: tickSize,
                decoration: BoxDecoration(
                  color: AppColors.verifiedBlue,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.paneBg, width: 1.5),
                ),
                child: const Icon(Icons.check, color: Colors.white, size: 8),
              ),
            ),
        ],
      ),
    );
  }
}
