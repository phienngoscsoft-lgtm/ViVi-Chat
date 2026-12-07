import 'package:flutter/material.dart';

/// Hộp thoại chờ trong lúc trình chọn tệp sao chép tệp vừa chọn về máy.
///
/// Tệp nằm trên dịch vụ đám mây (Google Drive, OneDrive…) phải tải về hết
/// trước khi app nhận được — có thể mất cả phút với tệp lớn. Không có phản hồi
/// thì người dùng tưởng bấm gửi không ăn. Không có nút huỷ vì plugin không cho
/// dừng việc sao chép giữa chừng.
class PickedFileLoadingDialog extends StatelessWidget {
  const PickedFileLoadingDialog({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}
