import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/l10n/current_l10n.dart';

/// Feature 030 (FR-015 → FR-018) — Các nhánh nội dung của kho cá nhân.
///
/// [all] không phải một bộ lọc: nó là chính dòng thời gian hội thoại. Bốn giá
/// trị còn lại chọn một loại nội dung để hiển thị thay chỗ dòng thời gian đó.
enum MyDocumentsTab {
  all,
  media,
  files,
  links,
  texts;

  String get label => switch (this) {
    all => currentL10n().all,
    media => currentL10n().storageKindImage,
    files => currentL10n().storageKindFile,
    links => currentL10n().tabLinks,
    texts => currentL10n().tabTexts,
  };
}

/// Feature 030 (FR-015 → FR-018) — Thanh lọc theo loại nội dung của kho.
///
/// Đây là tab **thật**: bấm vào đổi nội dung ngay tại chỗ, tiêu đề và thanh tab
/// đứng yên. Trước đây mỗi tab đẩy sang màn "Kho lưu trữ" dùng chung, nên bấm
/// hai tab liên tiếp là chồng hai màn lên nhau và phải bấm back đúng số lần mới
/// về được kho.
class MyDocumentsTabBar extends StatelessWidget {
  const MyDocumentsTabBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final MyDocumentsTab selected;
  final ValueChanged<MyDocumentsTab> onSelected;

  static const double height = 44;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: [
          for (final tab in MyDocumentsTab.values)
            _Tab(
              label: tab.label,
              selected: tab == selected,
              onTap: () => onSelected(tab),
            ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? AppColors.textPrimary : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
