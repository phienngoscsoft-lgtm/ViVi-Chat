import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/safe_hover_region.dart';
import '../../../data/models/appointment.dart';
import 'appointment_format.dart';
import 'appointment_repeat_badge.dart';

/// Khối lịch tờ rơi: dải màu ghi thứ ở trên, số ngày lớn và tháng ở dưới.
/// Dùng ở dòng danh sách bảng "Nhắc hẹn" và đầu hộp thoại chi tiết.
class AppointmentCalendarBlock extends StatelessWidget {
  final Appointment appointment;

  const AppointmentCalendarBlock({super.key, required this.appointment});

  static const double _width = 74;

  @override
  Widget build(BuildContext context) {
    final status = AppointmentStatusStyle.of(appointment);
    final time = appointmentLocalTime(appointment.appointmentTime);
    final headerColor = status.isActive
        ? AppColors.brandBlue
        : AppColors.textSecondary;

    return Container(
      width: _width,
      decoration: BoxDecoration(
        color: AppColors.paneBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            color: headerColor,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const _BinderDot(),
                Flexible(
                  child: Text(
                    appointmentWeekdayLong(time),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textInverse,
                    ),
                  ),
                ),
                const _BinderDot(),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  appointmentDayNumber(time),
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    height: 1.1,
                    color: status.isActive
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                ),
                Text(
                  appointmentMonthLabel(time),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hai chấm nhỏ hai bên dải thứ, gợi lỗ đóng gáy của tờ lịch.
class _BinderDot extends StatelessWidget {
  const _BinderDot();

  @override
  Widget build(BuildContext context) => Container(
    width: 4,
    height: 4,
    decoration: const BoxDecoration(
      color: AppColors.textInverse,
      shape: BoxShape.circle,
    ),
  );
}

/// Một dòng nhắc hẹn trong bảng "Nhắc hẹn": khối lịch + tiêu đề + thời gian.
/// Chạm để mở hộp thoại chi tiết (nơi chứa hành động sửa / huỷ).
///
/// [onMenuRequested] nhận vị trí toàn cục để nơi gọi mở menu "Sửa / Huỷ nhắc
/// hẹn". Có ba lối gọi: nút "…" hiện ra khi rê chuột vào dòng (lối chính trên
/// desktop), nhấn giữ (mobile — nơi không có hover) và chuột phải. Bỏ trống khi
/// nhắc hẹn không cho thao tác (đã qua, đã huỷ, hoặc do người khác tạo) — lúc đó
/// nút "…" không xuất hiện.
class AppointmentCalendarTile extends StatefulWidget {
  final Appointment appointment;
  final VoidCallback onTap;
  final void Function(Offset globalPosition)? onMenuRequested;

  const AppointmentCalendarTile({
    super.key,
    required this.appointment,
    required this.onTap,
    this.onMenuRequested,
  });

  @override
  State<AppointmentCalendarTile> createState() =>
      _AppointmentCalendarTileState();
}

class _AppointmentCalendarTileState extends State<AppointmentCalendarTile> {
  /// Neo để quy vị trí nút "…" về toạ độ toàn cục khi mở menu.
  final GlobalKey _menuButtonKey = GlobalKey();

  bool _hovered = false;

  Appointment get _appointment => widget.appointment;

  bool get _canOpenMenu => widget.onMenuRequested != null;

  /// Menu bung ra từ **mép dưới-trái** của nút, giống menu ngữ cảnh của tin
  /// nhắn: một góc menu dính vào điểm neo, hướng bung do chỗ trống quyết định.
  void _openMenuFromButton() {
    final box = _menuButtonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    widget.onMenuRequested!(box.localToGlobal(Offset(0, box.size.height)));
  }

  @override
  Widget build(BuildContext context) {
    final status = AppointmentStatusStyle.of(_appointment);
    final appointment = _appointment;

    final tile = InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: widget.onTap,
      hoverColor: AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            AppointmentCalendarBlock(appointment: appointment),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    appointment.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: status.isCancelled
                          ? AppColors.textSecondary
                          : AppColors.textPrimary,
                      decoration: status.isCancelled
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.access_time_rounded,
                        size: 14,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          appointmentWhenLabel(appointment.appointmentTime),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      AppointmentRepeatBadge(
                        repeatType: appointment.repeatType,
                      ),
                      if (!status.isActive) _StatusChip(status: status),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (!_canOpenMenu) return tile;

    return SafeHoverRegion(
      onHoverChanged: (hovered) => setState(() => _hovered = hovered),
      child: GestureDetector(
        behavior: HitTestBehavior.deferToChild,
        // Nhấn giữ cho mobile (không có hover), chuột phải cho desktop — cùng
        // dẫn tới đúng menu mà nút "…" mở.
        onSecondaryTapDown: (details) =>
            widget.onMenuRequested!(details.globalPosition),
        onLongPressStart: (details) =>
            widget.onMenuRequested!(details.globalPosition),
        child: Stack(
          children: [
            tile,
            Positioned(
              top: 6,
              right: 10,
              child: _MenuButton(
                buttonKey: _menuButtonKey,
                visible: _hovered,
                onPressed: _openMenuFromButton,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút "…" ở góc phải trên của dòng. Luôn nằm trong cây (giữ chỗ cho
/// [GlobalKey] đo vị trí) nhưng chỉ hiện khi con trỏ đang ở trong dòng.
class _MenuButton extends StatelessWidget {
  final Key buttonKey;
  final bool visible;
  final VoidCallback onPressed;

  const _MenuButton({
    required this.buttonKey,
    required this.visible,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 120),
        child: Material(
          key: buttonKey,
          color: AppColors.paneBg,
          shape: const CircleBorder(side: BorderSide(color: AppColors.divider)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: onPressed,
            child: const SizedBox(
              width: 28,
              height: 28,
              child: Icon(
                Icons.more_horiz,
                size: 18,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final AppointmentStatusStyle status;
  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: status.color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      status.label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: status.color,
      ),
    ),
  );
}
