import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/user_facing_error.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_toast.dart';
import '../../../../l10n/app_localizations.dart';
import '../nickname_actions.dart';

/// Độ dài tối đa của tên gợi nhớ — khớp cột `user_nicknames.nickname`.
const int _nicknameMaxLength = 128;

/// Hỏi tên gợi nhớ mới, lưu lên server rồi báo kết quả bằng toast.
///
/// Dùng chung cho panel Thông tin (PC + mobile) và popup hồ sơ. Toast được
/// hiện bằng [context] của nơi gọi — không phải context của hộp thoại, vì hộp
/// thoại đã đóng (unmounted) khi lượt lưu trả về.
Future<void> editNicknameWithFeedback(
  BuildContext context,
  WidgetRef ref, {
  required String conversationId,
  required String targetUserId,
  required String currentName,
}) async {
  final newNickname = await _askNickname(context, currentName: currentName);
  if (newNickname == null) return;
  try {
    await updateNicknameAndRefresh(
      ref,
      conversationId: conversationId,
      targetUserId: targetUserId,
      nickname: newNickname.isEmpty ? null : newNickname,
    );
    if (context.mounted) {
      AppToast.show(context, AppLocalizations.of(context)!.nicknameUpdated);
    }
  } catch (e) {
    if (context.mounted) {
      showErrorToast(
        context,
        e,
        action: AppLocalizations.of(context)!.updateFailedAction,
      );
    }
  }
}

/// Trả tên đã nhập (đã trim; chuỗi rỗng = xoá tên gợi nhớ), null khi huỷ.
Future<String?> _askNickname(
  BuildContext context, {
  required String currentName,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _EditNicknameDialog(currentName: currentName),
  );
}

class _EditNicknameDialog extends StatefulWidget {
  const _EditNicknameDialog({required this.currentName});

  final String currentName;

  @override
  State<_EditNicknameDialog> createState() => _EditNicknameDialogState();
}

class _EditNicknameDialogState extends State<_EditNicknameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.currentName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      backgroundColor: AppColors.paneBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        l10n.editNicknameTooltip,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.nicknameExplanation,
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: _nicknameMaxLength,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: l10n.nicknameHint,
              hintStyle: const TextStyle(color: AppColors.textSecondary),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.brandBlue),
              ),
            ),
            style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
          ),
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            l10n.cancel,
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brandBlue,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          ),
          onPressed: _submit,
          child: Text(
            l10n.confirm,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
