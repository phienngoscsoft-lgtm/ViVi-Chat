import 'package:flutter/material.dart';

/// Nền và các mảnh trang trí dùng chung cho màn hình cuộc gọi THOẠI, theo tông
/// xanh quen thuộc của Zalo.
///
/// Gom vào một chỗ vì cùng một cuộc gọi đi qua ba màn hình nối tiếp nhau — UI
/// cuộc gọi đến native (CallKit), lớp phủ đổ chuông trong app, rồi màn hình
/// đang gọi. Ba nơi lệch màu thì mỗi lần chuyển màn lại "nháy" một màu khác.
/// Cuộc gọi VIDEO KHÔNG dùng nền này: khung hình cần nền tối để không bị ám màu.
class CallBackdrop extends StatelessWidget {
  final Widget child;

  const CallBackdrop({super.key, required this.child});

  /// Màu đầu dải — cũng là màu khai cho UI cuộc gọi đến native
  /// (`AndroidParams.backgroundColor`), xem `services/call_push_service.dart`.
  static const Color topColor = Color(0xFF1A73FF);
  static const Color bottomColor = Color(0xFF0055D4);

  /// Nút nhận cuộc gọi / nút kết thúc. Tách hằng số thay vì dùng
  /// `Colors.green`/`Colors.red` để hai màn (đổ chuông, đang gọi) không lệch tông.
  static const Color acceptGreen = Color(0xFF21C063);
  static const Color endRed = Color(0xFFF0453A);

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [topColor, bottomColor],
        ),
      ),
      child: child,
    );
  }
}

/// Vầng sáng tròn quanh avatar người đang gọi — hai lớp trắng mờ đồng tâm, đúng
/// kiểu Zalo. Thuần trang trí: giúp avatar nổi khỏi nền xanh phẳng.
class CallAvatarHalo extends StatelessWidget {
  /// Avatar đã dựng sẵn (thường là `AvatarWithPresence`).
  final Widget child;

  /// Đường kính của [child] — hai vòng sáng tính theo tỉ lệ số này.
  final double avatarSize;

  const CallAvatarHalo({
    super.key,
    required this.child,
    required this.avatarSize,
  });

  @override
  Widget build(BuildContext context) {
    return _haloCircle(
      diameter: avatarSize * 1.5,
      opacity: 0.10,
      child: _haloCircle(
        diameter: avatarSize * 1.24,
        opacity: 0.14,
        child: child,
      ),
    );
  }

  Widget _haloCircle({
    required double diameter,
    required double opacity,
    required Widget child,
  }) {
    return Container(
      width: diameter,
      height: diameter,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: opacity),
      ),
      child: child,
    );
  }
}
