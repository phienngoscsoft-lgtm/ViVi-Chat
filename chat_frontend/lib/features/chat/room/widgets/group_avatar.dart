import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../data/models/avatar.dart';

/// Feature 014 — Avatar composite cho group room: ghép ảnh (hoặc chữ cái đầu
/// nếu thành viên chưa có ảnh) của tối đa 4 thành viên đầu vào 1 vòng tròn.
/// - 1 member: avatar tròn full (rare, room luôn ≥3)
/// - 2 members: 2 nửa (left/right)
/// - 3 members: 1 to top + 2 nhỏ dưới
/// - ≥4 members: lưới 2×2
///
/// Mỗi ô ưu tiên ảnh đại diện thật của thành viên; thiếu ảnh thì rơi về 1 ký tự
/// đầu của displayName (uppercase) trên nền màu deterministic theo userId.
class GroupAvatar extends StatelessWidget {
  const GroupAvatar({super.key, required this.members, this.size = 48});

  /// Danh sách thành viên — sort theo joinedAt ASC ở caller để avatar
  /// deterministic giữa các thiết bị.
  final List<GroupAvatarMember> members;
  final double size;

  static const List<Color> _palette = [
    Color(0xFF6366F1), // indigo
    Color(0xFFEC4899), // pink
    Color(0xFF22C55E), // green
    Color(0xFFF59E0B), // amber
    Color(0xFF06B6D4), // cyan
    Color(0xFFEF4444), // red
    Color(0xFF8B5CF6), // purple
    Color(0xFF14B8A6), // teal
  ];

  static Color _colorFor(String userId) {
    final h = userId.codeUnits.fold<int>(0, (a, b) => (a + b) & 0xFFFFFF);
    return _palette[h % _palette.length];
  }

  static String _initialOf(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    // Lấy chữ cái cuối của displayName (Việt Nam style: "Ngô Văn Phiên" → "P").
    final parts = trimmed.split(RegExp(r'\s+'));
    final last = parts.last;
    return last.isEmpty ? '?' : last.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) {
      return _Circle(
        size: size,
        bg: const Color(0xFF94A3B8),
        child: Icon(Icons.group, size: size * 0.5, color: Colors.white),
      );
    }
    if (members.length == 1) {
      return _AvatarCell(member: members[0], size: size);
    }
    if (members.length == 2) {
      return ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: Row(
            children: [
              Expanded(
                child: _AvatarCell(
                  member: members[0],
                  size: size,
                  square: true,
                ),
              ),
              Expanded(
                child: _AvatarCell(
                  member: members[1],
                  size: size,
                  square: true,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (members.length == 3) {
      return ClipOval(
        child: SizedBox(
          width: size,
          height: size,
          child: Column(
            children: [
              Expanded(
                child: _AvatarCell(
                  member: members[0],
                  size: size,
                  square: true,
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: _AvatarCell(
                        member: members[1],
                        size: size,
                        square: true,
                      ),
                    ),
                    Expanded(
                      child: _AvatarCell(
                        member: members[2],
                        size: size,
                        square: true,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    // ≥4 thành viên: lưới 2×2 với 4 thành viên đầu
    final m = members.take(4).toList();
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: _AvatarCell(member: m[0], size: size, square: true),
                  ),
                  Expanded(
                    child: _AvatarCell(member: m[1], size: size, square: true),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: _AvatarCell(member: m[2], size: size, square: true),
                  ),
                  Expanded(
                    child: _AvatarCell(member: m[3], size: size, square: true),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AvatarCell extends StatelessWidget {
  const _AvatarCell({
    required this.member,
    required this.size,
    this.square = false,
  });

  final GroupAvatarMember member;
  final double size;

  /// Khi false → render vòng tròn full (1 member). Khi true → render
  /// rectangle (cho cell trong composite).
  final bool square;

  @override
  Widget build(BuildContext context) {
    final bg = GroupAvatar._colorFor(member.userId);
    final initial = GroupAvatar._initialOf(member.displayName);
    final fontSize = (square ? size * 0.32 : size * 0.42)
        .clamp(8.0, 32.0)
        .toDouble();
    // Ô ghép nhỏ hơn ảnh gốc nhiều lần nên xin đúng size ô, không phải size cả
    // vòng tròn — tiết kiệm băng thông và dùng lại cache của danh sách.
    final cellSize = square ? size / 2 : size;
    final letter = Container(
      color: bg,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: square ? fontSize : size * 0.42,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    // Chữ cái nằm dưới, ảnh fade-in đè lên — cùng cách với AvatarWithPresence
    // nên không bao giờ lộ ô trống khi ảnh đang tải hoặc tải hỏng.
    final avatar = member.avatar;
    final cell = avatar == null
        ? letter
        : Stack(
            fit: StackFit.expand,
            children: [
              letter,
              Image(
                image: CachedNetworkImageProvider(avatar.urlForSize(cellSize)),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ],
          );

    if (square) return cell;
    return ClipOval(
      child: SizedBox(width: size, height: size, child: cell),
    );
  }
}

/// Một ô trong avatar ghép: id để chọn màu nền, tên để lấy chữ cái, ảnh nếu có.
typedef GroupAvatarMember = ({
  String userId,
  String displayName,
  Avatar? avatar,
});

class _Circle extends StatelessWidget {
  const _Circle({required this.size, required this.bg, required this.child});
  final double size;
  final Color bg;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: child,
    );
  }
}
