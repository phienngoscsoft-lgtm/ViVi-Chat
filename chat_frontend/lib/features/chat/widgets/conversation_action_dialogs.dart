import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

/// Các hộp thoại xác nhận cho hành động trên một hội thoại. Tách khỏi widget
/// gọi chúng vì cả menu chuột phải (desktop) lẫn bảng tùy chọn vuốt (mobile)
/// đều cần đúng những hộp thoại này — hai bản sao sẽ trôi lệch nhau.
///
/// Mọi hàm trả `true` khi người dùng xác nhận, `false` khi hủy hoặc đóng.
import '../state/hidden_chat_pin_service.dart';

/// Hộp thoại ẩn cuộc trò chuyện bảo vệ bằng mã PIN 4 chữ số.
/// - Nếu chưa cài PIN: Cho người dùng tạo PIN 4 số + xác nhận lại PIN.
/// - Nếu đã cài PIN: Yêu cầu nhập đúng PIN để ẩn cuộc trò chuyện.
Future<bool> showHideConversationPinDialog(
  BuildContext context,
  String? accountId,
) async {
  final l10n = AppLocalizations.of(context)!;
  final hasPin = await HiddenChatPinService.hasPin(accountId);

  if (!context.mounted) return false;

  if (!hasPin) {
    // Bước 1: Tạo PIN mới
    final firstPin = await _showSinglePinInputDialog(
      context: context,
      title: l10n.setupPinTitle,
      description: l10n.setupPinDesc,
      actionText: l10n.confirm,
    );
    if (firstPin == null || firstPin.length != 4 || !context.mounted) {
      return false;
    }

    // Bước 2: Xác nhận PIN
    final confirmPin = await _showSinglePinInputDialog(
      context: context,
      title: l10n.confirmPinTitle,
      description: l10n.confirmPinDesc,
      actionText: l10n.hide,
    );
    if (confirmPin == null || !context.mounted) return false;

    if (confirmPin != firstPin) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.pinMismatchError)));
      }
      return false;
    }

    await HiddenChatPinService.savePin(accountId, firstPin);
    return true;
  }

  // Đã có PIN -> Nhập PIN để ẩn
  final pin = await _showSinglePinInputDialog(
    context: context,
    title: l10n.hideConversation,
    description: l10n.hideConversationDesc,
    actionText: l10n.hide,
  );

  if (pin == null || pin.length != 4) return false;

  final isValid = await HiddenChatPinService.verifyPin(accountId, pin);
  if (!isValid) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.incorrectPinError)));
    }
    return false;
  }

  return true;
}

/// Hộp thoại yêu cầu nhập PIN 4 số để mở/xem cuộc trò chuyện bị ẩn.
Future<bool> showVerifyPinDialog(
  BuildContext context,
  String? accountId,
) async {
  final l10n = AppLocalizations.of(context)!;
  final pin = await _showSinglePinInputDialog(
    context: context,
    title: l10n.hideConversation,
    description: l10n.enterPinToUnlock,
    actionText: l10n.confirm,
  );

  if (pin == null || pin.length != 4) return false;

  final isValid = await HiddenChatPinService.verifyPin(accountId, pin);
  if (!isValid) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.incorrectPinError)));
    }
    return false;
  }

  return true;
}

/// Hộp thoại xác nhận bỏ ẩn cuộc trò chuyện
Future<bool> showUnhideConversationConfirmDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.unhideConversation),
      content: Text(l10n.unhideConversationDesc),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancelCaps),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.confirm),
        ),
      ],
    ),
  );
  return result ?? false;
}

Future<bool> showHideConversationConfirmDialog(
  BuildContext context,
  String? accountId,
) => showHideConversationPinDialog(context, accountId);

Future<String?> _showSinglePinInputDialog({
  required BuildContext context,
  required String title,
  required String description,
  required String actionText,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(description),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 4,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                hintText: l10n.enterPin,
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: Text(l10n.cancelCaps),
          ),
          FilledButton(
            onPressed: controller.text.length == 4
                ? () => Navigator.pop(context, controller.text)
                : null,
            child: Text(actionText),
          ),
        ],
      ),
    ),
  );
  return result;
}

/// Xóa hội thoại khỏi danh sách ở phía người dùng — hành động phá hủy nên nút
/// xác nhận dùng màu lỗi của theme.
Future<bool> showDeleteConversationConfirmDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.deleteConversation),
      content: Text(l10n.deleteConversationDesc),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancelCaps),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          child: Text(l10n.delete),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Xóa lịch sử tin nhắn nhưng giữ hội thoại trong danh sách.
Future<bool> showClearHistoryConfirmDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.clearChatHistoryTitle),
      content: Text(l10n.clearChatHistoryDesc),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancelCaps),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          child: Text(l10n.clearChatHistoryConfirm),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Báo xấu hội thoại.
Future<bool> showReportConversationConfirmDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.reportViolation),
      content: Text(l10n.reportViolationDesc),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.cancelCaps),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.report),
        ),
      ],
    ),
  );
  return result ?? false;
}
