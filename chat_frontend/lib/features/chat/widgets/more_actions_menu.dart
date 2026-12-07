import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/widgets/app_toast.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';

/// Bề rộng cố định của thẻ menu — đủ chỗ cho nhãn dài nhất mà không phải đo
/// intrinsic width.
const double _menuWidth = 264;

/// Khoảng hở giữa mép menu và nút neo / mép màn hình.
const double _anchorGap = 8;
const double _screenMargin = 8;

/// Feature 012 — Menu "Tuỳ chọn khác" của composer, thể hiện kiểu Zalo PC:
/// thẻ trắng bo góc nổi **neo ngay trên nút "..."** thay vì hộp thoại giữa
/// màn hình. Hành động xếp dọc thành hai nhóm ngăn bởi kẻ ngang — nhóm tạo
/// nội dung mới (bình chọn / nhắc hẹn) và nhóm chia sẻ (danh thiếp / tin
/// thoại / vị trí). Action chưa có callback (null) hiển thị "Sắp ra mắt" +
/// toast khi tap.
class MoreActionsMenu extends StatelessWidget {
  const MoreActionsMenu({
    super.key,
    required this.onPickContact,
    required this.onCreateAppointment,
    required this.onCreateNote,
    this.isSelfStore = false,
    required this.onStartVoiceRecord,
    required this.onShareLocation,
    this.onCreatePoll,
  });

  /// Callback khi user tap "Chia sẻ danh thiếp". Caller (chat_screen) đóng menu
  /// + mở `ShareNameCardModal`.
  final VoidCallback onPickContact;

  /// Callback khi user tap "Tạo nhắc hẹn".
  /// Feature 029 — null khi trưởng nhóm đã tắt quyền "Tạo mới ghi chú, nhắc
  /// hẹn" với thành viên thường: mục hiện mờ chứ không biến mất, để người dùng
  /// hiểu là có tính năng nhưng nhóm này không cho, không phải app thiếu.
  final VoidCallback? onCreateAppointment;

  /// Callback khi user tap "Tạo ghi chú" — ghi chú của bảng tin hội thoại.
  final VoidCallback? onCreateNote;

  /// Feature 030 — Trong kho cá nhân, ẩn hẳn bình chọn / nhắc hẹn / ghi chú:
  /// cả ba đều giả định có người khác cùng xem (FR-027). Khác với
  /// `onCreatePoll == null` vốn có nghĩa "tính năng sắp ra mắt".
  final bool isSelfStore;

  /// Callback khi user tap "Tin nhắn thoại".
  final VoidCallback onStartVoiceRecord;

  /// Callback khi user tap "Vị trí" — lấy GPS hiện tại và gửi.
  final VoidCallback onShareLocation;

  /// Callback khi user tap "Bình chọn". Null = chưa hỗ trợ ở ngữ cảnh này.
  final VoidCallback? onCreatePoll;

  /// Mở menu từ composer. [anchor] là rect (toạ độ màn hình) của nút "..." —
  /// menu bung lên phía trên nút đó. Không có anchor (nút chưa gắn vào cây,
  /// hoặc gọi từ ngữ cảnh khác) → menu nằm giữa màn hình.
  static Future<void> open({
    required BuildContext context,
    required VoidCallback onPickContact,
    required VoidCallback? onCreateAppointment,
    required VoidCallback? onCreateNote,
    bool isSelfStore = false,
    required VoidCallback onStartVoiceRecord,
    required VoidCallback onShareLocation,
    VoidCallback? onCreatePoll,
    Rect? anchor,
  }) {
    return showDialog<void>(
      context: context,
      // Menu neo vào nút nên không làm tối cả màn hình như hộp thoại — chỉ cần
      // lớp chắn trong suốt để click ra ngoài là đóng.
      barrierColor: Colors.transparent,
      builder: (ctx) {
        final menu = MoreActionsMenu(
          onPickContact: onPickContact,
          onCreateAppointment: onCreateAppointment,
          onCreateNote: onCreateNote,
          isSelfStore: isSelfStore,
          onStartVoiceRecord: onStartVoiceRecord,
          onShareLocation: onShareLocation,
          onCreatePoll: onCreatePoll,
        );
        if (anchor == null) return Center(child: menu);
        return CustomSingleChildLayout(
          delegate: _AnchoredMenuLayout(anchor),
          child: menu,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        width: _menuWidth,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.divider),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 24,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Feature 030 — Trong kho cá nhân ba mục này bị ẩn hẳn chứ không
            // hiện rồi báo lỗi: cả ba đều cần người khác cùng xem (FR-027).
            _MenuItem(
              icon: Icons.alarm_outlined,
              label: AppLocalizations.of(context)!.createAppointment,
              active: onCreateAppointment != null,
              inactiveLabel: AppLocalizations.of(context)!.turnedOff,
              onTap: onCreateAppointment == null
                  ? () => _showRestrictedByRoom(
                      context,
                      AppLocalizations.of(context)!.createAppointment,
                    )
                  : () {
                      Navigator.of(context).pop();
                      onCreateAppointment!();
                    },
            ),
            if (!isSelfStore) ...[
              _MenuItem(
                icon: Icons.bar_chart_outlined,
                label: AppLocalizations.of(context)!.poll,
                active: onCreatePoll != null,
                onTap: onCreatePoll == null
                    ? () => _showComingSoon(
                        context,
                        AppLocalizations.of(context)!.poll,
                      )
                    : () {
                        Navigator.of(context).pop();
                        onCreatePoll!();
                      },
              ),
              _MenuItem(
                icon: Icons.description_outlined,
                label: AppLocalizations.of(context)!.createNoteButton,
                active: onCreateNote != null,
                inactiveLabel: AppLocalizations.of(context)!.turnedOff,
                onTap: onCreateNote == null
                    ? () => _showRestrictedByRoom(
                        context,
                        AppLocalizations.of(context)!.createNoteButton,
                      )
                    : () {
                        Navigator.of(context).pop();
                        onCreateNote!();
                      },
              ),
            ],
            const Divider(height: 9, thickness: 1, color: AppColors.divider),
            _MenuItem(
              icon: Icons.contact_page_outlined,
              label: AppLocalizations.of(context)!.shareContact,
              active: true,
              onTap: () {
                Navigator.of(context).pop();
                onPickContact();
              },
            ),
            _MenuItem(
              icon: Icons.mic_none_outlined,
              label: AppLocalizations.of(context)!.voiceMessage,
              active: true,
              onTap: () {
                Navigator.of(context).pop();
                onStartVoiceRecord();
              },
            ),
            _MenuItem(
              icon: Icons.location_on_outlined,
              label: AppLocalizations.of(context)!.location,
              active: true,
              onTap: () {
                Navigator.of(context).pop();
                onShareLocation();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showComingSoon(BuildContext context, String label) {
    AppToast.show(
      context,
      AppLocalizations.of(context)!.featureInDevelopment(label),
    );
  }

  /// Feature 029 — Khác hẳn "đang phát triển": tính năng có đủ, nhưng trưởng
  /// nhóm đã tắt quyền này với thành viên thường.
  void _showRestrictedByRoom(BuildContext context, String label) {
    AppToast.show(
      context,
      AppLocalizations.of(context)!.featureRestrictedByOwner(label),
    );
  }
}

/// Một dòng hành động trong menu: icon outline + nhãn, nền sáng lên khi hover.
class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.inactiveLabel,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  /// Nhãn bên phải khi mục không dùng được. Mặc định là "Sắp ra mắt" (tính năng
  /// chưa có); Feature 029 dùng "Đã tắt" cho trường hợp khác hẳn: tính năng có
  /// đủ, nhưng trưởng nhóm đã tắt quyền đó với thành viên thường.
  /// null → "Sắp ra mắt" theo ngôn ngữ đang chọn.
  final String? inactiveLabel;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.textPrimary : AppColors.textSecondary;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      hoverColor: AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 14.5, color: color),
              ),
            ),
            if (!active)
              Text(
                inactiveLabel ?? AppLocalizations.of(context)!.comingSoonShort,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Đặt menu ngay **trên** nút neo, căn mép trái với nút. Không đủ chỗ phía
/// trên (nút nằm sát đỉnh màn hình) → lật xuống dưới; sát mép ngang → kéo vào
/// trong viewport.
class _AnchoredMenuLayout extends SingleChildLayoutDelegate {
  const _AnchoredMenuLayout(this.anchor);

  final Rect anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints.loose(
      Size(
        constraints.maxWidth - _screenMargin * 2,
        constraints.maxHeight - _screenMargin * 2,
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxLeft = math.max(
      _screenMargin,
      size.width - childSize.width - _screenMargin,
    );
    final left = anchor.left.clamp(_screenMargin, maxLeft);

    final above = anchor.top - _anchorGap - childSize.height;
    final top = above >= _screenMargin
        ? above
        : math.min(
            anchor.bottom + _anchorGap,
            size.height - childSize.height - _screenMargin,
          );
    return Offset(left, math.max(_screenMargin, top));
  }

  @override
  bool shouldRelayout(_AnchoredMenuLayout oldDelegate) =>
      oldDelegate.anchor != anchor;
}
