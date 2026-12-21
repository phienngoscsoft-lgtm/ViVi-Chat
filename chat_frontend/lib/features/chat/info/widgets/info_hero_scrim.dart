import 'package:flutter/material.dart';

/// Hai dải tối mờ phủ lên ảnh đầu bảng Info, như Viber desktop: dải trên
/// (62px) cho nút ✕ trắng đọc được, dải dưới (134px) cho tên chữ trắng.
class InfoHeroScrim extends StatelessWidget {
  const InfoHeroScrim({super.key});

  static const double _topHeight = 62;
  static const double _bottomHeight = 134;

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: _topHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x4D000000), Color(0x00000000)],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: _bottomHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0x99000000)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
