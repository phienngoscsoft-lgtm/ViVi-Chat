import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/avatar.dart';
import 'avatar_with_presence.dart';
import '../../../l10n/app_localizations.dart';

/// Loại gợi ý mention: preset (@All/@GIF/@STICKER) hoặc thành viên nhóm.
enum MentionSuggestionType { preset, member }

/// Một mục trong danh sách gợi ý `@mention` hiện ra khi user gõ `@`.
class MentionSuggestion {
  final MentionSuggestionType type;
  final String id;
  final String displayName;
  final String description;

  /// Chuỗi được chèn vào ô soạn khi chọn (vd `@All`, `@Tên`).
  final String code;
  final Avatar? avatar;

  MentionSuggestion({
    required this.type,
    required this.id,
    required this.displayName,
    required this.description,
    required this.code,
    this.avatar,
  });
}

/// Popover danh sách gợi ý mention, neo phía trên ô soạn qua [link].
///
/// Chỉ chịu trách nhiệm hiển thị + phát sự kiện chọn/đóng; việc lọc danh sách
/// và chèn code mention do composer xử lý.
class MentionSuggestionsPopover extends StatelessWidget {
  const MentionSuggestionsPopover({
    super.key,
    required this.suggestions,
    required this.selectedIndex,
    required this.link,
    required this.onSelect,
    required this.onDismiss,
  });

  final List<MentionSuggestion> suggestions;
  final int selectedIndex;
  final LayerLink link;
  final ValueChanged<MentionSuggestion> onSelect;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();

    final selectedIdx = selectedIndex.clamp(0, suggestions.length - 1);
    const popW = 320.0;

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: onDismiss,
          ),
        ),
        CompositedTransformFollower(
          link: link,
          showWhenUnlinked: false,
          targetAnchor: Alignment.topLeft,
          followerAnchor: Alignment.bottomLeft,
          offset: const Offset(12, -8),
          child: Material(
            elevation: 8,
            color: AppColors.paneBg,
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: Container(
              width: popW,
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.divider, width: 1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    color: const Color(0xFFF9FAFB),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.lightbulb_outline,
                          size: 16,
                          color: Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            AppLocalizations.of(context)!.mentionKeyboardHint,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: onDismiss,
                            child: const Icon(
                              Icons.close,
                              size: 14,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: ListView.builder(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: suggestions.length,
                      itemBuilder: (context, index) {
                        final item = suggestions[index];
                        final isSelected = index == selectedIdx;

                        return InkWell(
                          mouseCursor: WidgetStateMouseCursor.clickable,
                          onTap: () => onSelect(item),
                          child: Container(
                            color: isSelected
                                ? AppColors.hover
                                : Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                _SuggestionAvatar(item: item),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.displayName,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: isSelected
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        item.description,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SuggestionAvatar extends StatelessWidget {
  const _SuggestionAvatar({required this.item});

  final MentionSuggestion item;

  @override
  Widget build(BuildContext context) {
    if (item.type == MentionSuggestionType.preset) {
      IconData icon;
      Color color;
      Color bg;
      if (item.id == '@All') {
        icon = Icons.alternate_email;
        color = const Color(0xFF1D4ED8);
        bg = const Color(0xFFDBEAFE);
      } else if (item.id == '@GIF') {
        icon = Icons.gif;
        color = const Color(0xFF047857);
        bg = const Color(0xFFD1FAE5);
      } else {
        icon = Icons.sentiment_satisfied_alt;
        color = const Color(0xFF6D28D9);
        bg = const Color(0xFFEDE9FE);
      }
      return Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Icon(icon, size: 18, color: color),
      );
    }

    // Dùng chung AvatarWithPresence để ảnh đi qua cache đĩa chia sẻ
    // (CachedNetworkImageProvider) — cùng URL 128px đã được danh sách hội thoại
    // "hâm nóng", popup hiện tức thì thay vì tải lại qua Image.network
    // (cache RAM riêng). Fallback chữ cái cũng đồng nhất với mọi nơi khác.
    return AvatarWithPresence(
      displayName: item.displayName,
      seed: item.id,
      avatar: item.avatar,
      size: 32,
    );
  }
}
