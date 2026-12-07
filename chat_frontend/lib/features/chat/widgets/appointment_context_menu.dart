import 'package:flutter/material.dart';

import 'card_context_menu.dart';
import '../../../l10n/app_localizations.dart';

/// Hành động chọn từ menu ngữ cảnh của một nhắc hẹn.
enum AppointmentMenuAction { edit, cancel }

/// Menu chuột phải / nhấn giữ trên dòng nhắc hẹn trong bảng "Nhắc hẹn" — lối
/// tắt tới sửa và huỷ mà không phải mở hộp thoại chi tiết. Chỉ gọi cho nhắc hẹn
/// còn hiệu lực do chính mình tạo; nơi gọi chịu trách nhiệm kiểm tra điều đó.
Future<AppointmentMenuAction?> showAppointmentContextMenu(
  BuildContext context, {
  required Offset globalPosition,
}) {
  return showCardContextMenu<AppointmentMenuAction>(
    context,
    globalPosition: globalPosition,
    items: [
      CardMenuEntry(
        action: AppointmentMenuAction.edit,
        icon: Icon(Icons.edit_outlined),
        label: AppLocalizations.of(context)!.editAppointment,
      ),
      CardMenuEntry(
        action: AppointmentMenuAction.cancel,
        icon: Icon(Icons.alarm_off_rounded),
        label: AppLocalizations.of(context)!.cancelAppointment,
        destructive: true,
      ),
    ],
  );
}
