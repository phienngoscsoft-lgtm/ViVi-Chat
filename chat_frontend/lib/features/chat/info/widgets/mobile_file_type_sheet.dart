import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/l10n/current_l10n.dart';
import '../../../../l10n/app_localizations.dart';

/// Nhóm loại tệp cho bộ lọc ở tab Tệp của kho lưu trữ.
///
/// [wireValue] phải khớp tên hằng của `ConversationFileType` ở backend — lọc
/// chạy trong câu truy vấn chứ không lọc sau khi phân trang, nên client chỉ gửi
/// nhãn nhóm chứ không tự quyết định tệp nào thuộc nhóm nào.
enum FileTypeFilter {
  all(null, Icons.description_outlined),
  document('DOCUMENT', Icons.article_outlined),
  spreadsheet('SPREADSHEET', Icons.table_chart_outlined),
  presentation('PRESENTATION', Icons.slideshow_outlined),
  pdf('PDF', Icons.picture_as_pdf_outlined),
  archive('ARCHIVE', Icons.folder_zip_outlined),
  other('OTHER', Icons.insert_drive_file_outlined);

  const FileTypeFilter(this.wireValue, this.icon);

  String get label => switch (this) {
    all => currentL10n().fileTypeAll,
    document => currentL10n().fileTypeDocument,
    spreadsheet => currentL10n().fileTypeSpreadsheet,
    presentation => currentL10n().fileTypePresentation,
    pdf => 'PDF',
    archive => currentL10n().fileTypeArchive,
    other => currentL10n().tabOther,
  };

  /// Null nghĩa là không gửi tham số lọc nào lên server.
  final String? wireValue;

  final IconData icon;
}

/// Bảng chọn loại tệp, mở từ chip "Loại tệp" trên tab Tệp.
class MobileFileTypeSheet extends StatelessWidget {
  const MobileFileTypeSheet({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final FileTypeFilter selected;
  final ValueChanged<FileTypeFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.divider,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              AppLocalizations.of(context)!.filterByFileType,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
          // Bảy nhóm không vừa chiều cao mặc định của bottom sheet trên màn
          // ngắn hoặc khi người dùng phóng to cỡ chữ — cho cuộn thay vì để
          // tràn và mất mấy nhóm cuối.
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final type in FileTypeFilter.values)
                  ListTile(
                    leading: Icon(
                      type.icon,
                      color: type == selected
                          ? AppColors.brandBlue
                          : AppColors.textSecondary,
                    ),
                    title: Text(
                      // Mục "tất cả" dùng nhãn khác trong danh sách: "Loại tệp"
                      // là chữ trên chip khi chưa lọc, đọc trong danh sách sẽ
                      // khó hiểu.
                      type == FileTypeFilter.all
                          ? AppLocalizations.of(context)!.all
                          : type.label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: type == selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: type == selected
                            ? AppColors.brandBlue
                            : AppColors.textPrimary,
                      ),
                    ),
                    trailing: type == selected
                        ? const Icon(Icons.check, color: AppColors.brandBlue)
                        : null,
                    onTap: () {
                      onSelected(type);
                      Navigator.pop(context);
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
