import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../services/clipboard_service.dart';

/// Dải preview các file/ảnh đang đính kèm (chưa gửi) phía trên ô soạn.
/// Mỗi mục có nút xoá; [onRemove] nhận index của mục bị xoá.
class DraftAttachmentsPreview extends StatelessWidget {
  const DraftAttachmentsPreview({
    super.key,
    required this.files,
    required this.onRemove,
  });

  final List<ClipboardFile> files;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: AppColors.paneBg,
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      constraints: const BoxConstraints(maxHeight: 90),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: files.length,
        itemBuilder: (context, index) {
          final file = files[index];
          final isImage = file.mimeType.startsWith('image/');
          return Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColors.paneAltBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.divider, width: 1),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: isImage
                        ? Image.memory(file.bytes, fit: BoxFit.cover)
                        : const Center(
                            child: Icon(
                              Icons.insert_drive_file,
                              color: AppColors.textSecondary,
                              size: 28,
                            ),
                          ),
                  ),
                ),
                Positioned(
                  top: -6,
                  right: -6,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => onRemove(index),
                      child: Container(
                        decoration: const BoxDecoration(
                          color: AppColors.unreadRed,
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(3),
                        child: const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 12,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
