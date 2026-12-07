import '../../../../data/models/user_summary.dart';

/// Feature 014 — Helper grouping users theo chữ cái đầu cho list "Thêm
/// thành viên" / "Tạo nhóm" (UX Zalo).
///
/// Normalize tiếng Việt:
/// - "Ái Bùi" → 'A' (Á → A)
/// - "Đỗ Văn Nam" → 'D' (Đ → D)
/// - "Ưu" → 'U'
/// - Ký tự ngoài bảng chữ Latin → '#' (số / ký tự đặc biệt)
class MemberLetterGroups {
  MemberLetterGroups._();

  /// Strip dấu tiếng Việt + uppercase letter đầu của [displayName].
  /// Rỗng / không phải A-Z → '#'.
  static String letterKeyOf(String displayName) {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) return '#';
    final first = trimmed.substring(0, 1).toUpperCase();
    final normalized = _vietnameseMap[first] ?? first;
    if (RegExp(r'^[A-Z]$').hasMatch(normalized)) return normalized;
    return '#';
  }

  /// Group users theo letter key, return entries SORTED theo letter A→Z,
  /// nhóm '#' cuối cùng. Mỗi nhóm member sort theo displayName.
  static List<({String letter, List<UserSummary> members})> groupByInitial(
    List<UserSummary> users,
  ) {
    final groups = <String, List<UserSummary>>{};
    for (final u in users) {
      final key = letterKeyOf(u.displayName);
      groups.putIfAbsent(key, () => []).add(u);
    }
    // Sort entries trong từng group theo displayName (case-insensitive, vietnamese).
    for (final list in groups.values) {
      list.sort(
        (a, b) =>
            a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      );
    }
    // Sort sections: letters A→Z trước, '#' cuối.
    final letters = groups.keys.toList()
      ..sort((a, b) {
        if (a == '#' && b != '#') return 1;
        if (b == '#' && a != '#') return -1;
        return a.compareTo(b);
      });
    return letters.map((l) => (letter: l, members: groups[l]!)).toList();
  }

  /// Bảng map các ký tự tiếng Việt có dấu → chữ Latin không dấu (uppercase).
  static const Map<String, String> _vietnameseMap = {
    'À': 'A',
    'Á': 'A',
    'Ạ': 'A',
    'Ả': 'A',
    'Ã': 'A',
    'Â': 'A',
    'Ầ': 'A',
    'Ấ': 'A',
    'Ậ': 'A',
    'Ẩ': 'A',
    'Ẫ': 'A',
    'Ă': 'A',
    'Ằ': 'A',
    'Ắ': 'A',
    'Ặ': 'A',
    'Ẳ': 'A',
    'Ẵ': 'A',
    'È': 'E',
    'É': 'E',
    'Ẹ': 'E',
    'Ẻ': 'E',
    'Ẽ': 'E',
    'Ê': 'E',
    'Ề': 'E',
    'Ế': 'E',
    'Ệ': 'E',
    'Ể': 'E',
    'Ễ': 'E',
    'Ì': 'I',
    'Í': 'I',
    'Ị': 'I',
    'Ỉ': 'I',
    'Ĩ': 'I',
    'Ò': 'O',
    'Ó': 'O',
    'Ọ': 'O',
    'Ỏ': 'O',
    'Õ': 'O',
    'Ô': 'O',
    'Ồ': 'O',
    'Ố': 'O',
    'Ộ': 'O',
    'Ổ': 'O',
    'Ỗ': 'O',
    'Ơ': 'O',
    'Ờ': 'O',
    'Ớ': 'O',
    'Ợ': 'O',
    'Ở': 'O',
    'Ỡ': 'O',
    'Ù': 'U',
    'Ú': 'U',
    'Ụ': 'U',
    'Ủ': 'U',
    'Ũ': 'U',
    'Ư': 'U',
    'Ừ': 'U',
    'Ứ': 'U',
    'Ự': 'U',
    'Ử': 'U',
    'Ữ': 'U',
    'Ỳ': 'Y',
    'Ý': 'Y',
    'Ỵ': 'Y',
    'Ỷ': 'Y',
    'Ỹ': 'Y',
    'Đ': 'D',
  };
}
