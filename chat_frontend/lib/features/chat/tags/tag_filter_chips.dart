import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/tag_localization.dart';
import '../../../data/models/user_tag.dart';
import '../../../l10n/app_localizations.dart';
import '../state/tags_notifier.dart';

/// Feature 028 — hàng chip lọc theo thẻ ("Tất cả" + các thẻ của người dùng).
///
/// Dùng chung cho màn tạo nhóm và hộp thoại mời vào nhóm — trước đây hai nơi
/// tự lặp cùng một mảng thẻ hard-code.
class TagFilterChips extends ConsumerWidget {
  const TagFilterChips({
    super.key,
    required this.selectedTagId,
    required this.onChanged,
    this.scrollController,
    this.chipHeight = 26,
  });

  /// null = đang chọn "Tất cả".
  final String? selectedTagId;
  final ValueChanged<String?> onChanged;
  final ScrollController? scrollController;
  final double chipHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final tags = ref.watch(tagsProvider).valueOrNull ?? const <UserTag>[];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      controller: scrollController,
      child: Row(
        children: [
          _buildChip(
            label: l10n.all,
            isSelected: selectedTagId == null,
            onTap: () => onChanged(null),
          ),
          for (final tag in tags)
            _buildChip(
              label: getLocalizedTagName(context, tag.name),
              isSelected: selectedTagId == tag.id,
              onTap: () => onChanged(tag.id),
            ),
        ],
      ),
    );
  }

  Widget _buildChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: chipHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? AppColors.brandBlue : const Color(0xFFF1F2F4),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              color: isSelected ? Colors.white : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
