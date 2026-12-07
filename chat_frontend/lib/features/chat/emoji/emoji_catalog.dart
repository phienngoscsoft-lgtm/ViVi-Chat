import 'package:emoji_picker_flutter/emoji_picker_flutter.dart'
    show Category, defaultEmojiSet;
import 'package:flutter/material.dart';

import '../../../core/l10n/current_l10n.dart';
import '../../../l10n/app_localizations.dart';

/// Một nhóm emoji trên bảng chọn: tiêu đề hiển thị, biểu tượng đại diện trên
/// thanh nhóm và các ký tự thuộc nhóm.
class EmojiSection {
  const EmojiSection({
    required this.title,
    required this.icon,
    required this.emojis,
  });

  final String title;
  final IconData icon;
  final List<String> emojis;
}

/// Tên (theo ngôn ngữ đang chọn) + biểu tượng cho từng nhóm của bộ dữ liệu
/// `emoji_picker_flutter`. Nhóm không có trong map (vd [Category.RECENT] — do
/// app tự quản lý) sẽ bị bỏ qua khi dựng [emojiSections].
final Map<Category, ({String Function(AppLocalizations) title, IconData icon})>
_sectionMeta = {
  Category.SMILEYS: (
    title: (l10n) => l10n.emojiSmileys,
    icon: Icons.emoji_emotions_outlined,
  ),
  Category.ANIMALS: (
    title: (l10n) => l10n.emojiAnimals,
    icon: Icons.emoji_nature_outlined,
  ),
  Category.FOODS: (
    title: (l10n) => l10n.emojiFoods,
    icon: Icons.emoji_food_beverage_outlined,
  ),
  Category.ACTIVITIES: (
    title: (l10n) => l10n.emojiActivities,
    icon: Icons.sports_soccer,
  ),
  Category.TRAVEL: (
    title: (l10n) => l10n.emojiTravel,
    icon: Icons.flight_outlined,
  ),
  Category.OBJECTS: (
    title: (l10n) => l10n.emojiObjects,
    icon: Icons.lightbulb_outline,
  ),
  Category.SYMBOLS: (
    title: (l10n) => l10n.emojiSymbols,
    icon: Icons.emoji_symbols_outlined,
  ),
  Category.FLAGS: (title: (l10n) => l10n.emojiFlags, icon: Icons.flag_outlined),
};

/// Danh sách ký tự của từng nhóm — dựng một lần cho cả vòng đời app vì bộ dữ
/// liệu lớn; chỉ tiêu đề được dịch lại mỗi lần đọc [emojiSections].
final List<(Category, List<String>)> _emojiByCategory = [
  for (final category in defaultEmojiSet)
    if (_sectionMeta.containsKey(category.category))
      (category.category, [for (final emoji in category.emoji) emoji.emoji]),
];

/// Toàn bộ emoji chia theo nhóm, tiêu đề theo ngôn ngữ đang chọn.
List<EmojiSection> get emojiSections {
  final l10n = currentL10n();
  return [
    for (final (category, emojis) in _emojiByCategory)
      EmojiSection(
        title: _sectionMeta[category]!.title(l10n),
        icon: _sectionMeta[category]!.icon,
        emojis: emojis,
      ),
  ];
}
