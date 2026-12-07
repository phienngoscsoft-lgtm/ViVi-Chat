import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';

/// Hiện hộp thoại chờ trong lúc [task] lấy vị trí — dò GPS có thể mất vài
/// giây đến vài chục giây, không có phản hồi thì người dùng tưởng app bị lỗi.
///
/// Trả kết quả của [task], hoặc `null` nếu người dùng bấm "Huỷ" (kết quả về
/// sau đó bị bỏ qua). Lỗi của [task] được ném lại cho nơi gọi xử lý.
Future<T?> showLocationFetchProgress<T extends Object>(
  BuildContext context,
  Future<T> task,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  var dialogOpen = true;
  Object? taskError;
  StackTrace? taskStackTrace;

  task.then(
    (value) {
      if (dialogOpen) navigator.pop(value);
    },
    onError: (Object error, StackTrace stackTrace) {
      taskError = error;
      taskStackTrace = stackTrace;
      if (dialogOpen) navigator.pop();
    },
  );

  final result = await showDialog<T>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => const _LocationFetchProgressDialog(),
  );
  dialogOpen = false;

  final error = taskError;
  if (error != null) Error.throwWithStackTrace(error, taskStackTrace!);
  return result;
}

class _LocationFetchProgressDialog extends StatelessWidget {
  const _LocationFetchProgressDialog();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            SizedBox(width: 16),
            Expanded(
              child: Text(AppLocalizations.of(context)!.fetchingLocation),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
        ],
      ),
    );
  }
}
