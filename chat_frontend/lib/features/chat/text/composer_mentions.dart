/// Nhận diện @mention trong ô soạn theo **người** (userId), không theo tên.
///
/// Vì sao không dò tên như trước: hai thành viên có thể trùng tên hiển thị,
/// và một tên có thể là tiền tố của tên khác ("An" / "Anh"). Dò tên thì nhắc
/// nhầm người, nhắc cả hai, hoặc làm hỏng chữ khi thay `@Tên` → `<@userId>`.
///
/// Hai nguồn mention:
///   - **Đã chọn** từ danh sách gợi ý: ô soạn ghi lại đoạn `@Tên` cùng userId
///     ([MentionSpan]) và dời vị trí theo mỗi lần sửa chữ
///     ([shiftPickedMentions]). Đây là nguồn duy nhất phân biệt được người trùng
///     tên.
///   - **Gõ tay**: chỉ được nhận khi tên/username đó thuộc đúng MỘT người trong
///     nhóm — không đoán khi có nhiều người trùng tên.
library;

import 'dart:math' as math;

import '../../../data/models/room.dart';
import 'inline_markdown_parser.dart' show toNfd;
import 'mention_matcher.dart';

/// Một đoạn `@Tên` trong text ô soạn trỏ tới [userId]. [label] là chính đoạn
/// chữ đó (gồm `@`) lúc được nhận diện — dùng để biết đoạn chữ còn nguyên
/// vẹn hay đã bị sửa dở.
class MentionSpan {
  const MentionSpan({
    required this.start,
    required this.userId,
    required this.label,
  });

  final int start;
  final String userId;
  final String label;

  int get end => start + label.length;

  MentionSpan _shiftedBy(int delta) =>
      MentionSpan(start: start + delta, userId: userId, label: label);

  bool overlaps(int rangeStart, int rangeEnd) =>
      start < rangeEnd && rangeStart < end;
}

/// Kết quả chuẩn bị một tin để gửi: text đã thay mention bằng `<@userId>`,
/// danh sách người được nhắc (không trùng, theo thứ tự xuất hiện) và cờ nhắc
/// cả nhóm.
class OutgoingMentions {
  const OutgoingMentions({
    required this.text,
    required this.mentionedUserIds,
    required this.mentionsAll,
  });

  final String text;
  final List<String> mentionedUserIds;
  final bool mentionsAll;
}

const _mentionAllName = 'All';

/// Dời các mention đã chọn theo một lần sửa text [oldText] → [newText].
///
/// So phần đầu và phần cuối chung để tìm đoạn bị sửa, nên đúng với mọi kiểu
/// sửa (gõ, xoá, dán, undo, bộ gõ tiếng Việt, emoticon tự đổi) mà không cần
/// biết thao tác cụ thể. Mention nằm trong đoạn bị sửa thì bỏ — chữ đã thành
/// chữ thường.
List<MentionSpan> shiftPickedMentions(
  String oldText,
  String newText,
  List<MentionSpan> mentions,
) {
  if (mentions.isEmpty || oldText == newText) return mentions;

  final shorterLength = math.min(oldText.length, newText.length);
  var prefix = 0;
  while (prefix < shorterLength &&
      oldText.codeUnitAt(prefix) == newText.codeUnitAt(prefix)) {
    prefix++;
  }
  var suffix = 0;
  while (suffix < shorterLength - prefix &&
      oldText.codeUnitAt(oldText.length - 1 - suffix) ==
          newText.codeUnitAt(newText.length - 1 - suffix)) {
    suffix++;
  }
  final editedOldEnd = oldText.length - suffix;
  final delta = newText.length - oldText.length;

  return [
    for (final mention in mentions)
      if (mention.end <= prefix)
        mention
      else if (mention.start >= editedOldEnd)
        mention._shiftedBy(delta)
      else
        ?_relocate(newText, mention, delta),
  ];
}

/// Mention nằm trong đoạn "bị sửa" theo phép so đầu/cuối vẫn có thể còn
/// nguyên: chữ lặp làm phép so lệch chỗ (gõ `@` ngay trước `@An` → `@@An`).
/// Giữ lại nếu đoạn chữ vẫn đứng nguyên ở vị trí cũ hoặc vị trí đã dời.
MentionSpan? _relocate(String newText, MentionSpan mention, int delta) {
  for (final candidate in [mention._shiftedBy(delta), mention]) {
    if (candidate.start >= 0 &&
        candidate.end <= newText.length &&
        newText.substring(candidate.start, candidate.end) == mention.label) {
      return candidate;
    }
  }
  return null;
}

/// Mọi mention người dùng trong [text], sắp theo vị trí: các mention đã chọn
/// còn nguyên vẹn, cộng các `@Tên` / `@username` gõ tay thuộc đúng một người.
List<MentionSpan> findMentionSpans(
  String text, {
  required List<MentionSpan> picked,
  required List<RoomMember> members,
}) {
  final spans = picked.where((m) => _isIntact(text, m)).toList();
  for (final typed in _findTypedMentions(text, members)) {
    if (!spans.any((m) => typed.overlaps(m.start, m.end))) spans.add(typed);
  }
  spans.sort((a, b) => a.start.compareTo(b.start));
  return spans;
}

/// [name] có thuộc về nhiều hơn một người trong nhóm không — khi đó gõ tay
/// `@name` không xác định được là ai.
bool isAmbiguousMentionName(String name, List<RoomMember> members) =>
    (_userIdsByNameKey(members)[_nameKey(name)]?.length ?? 0) > 1;

/// Chuẩn bị text ô soạn để gửi: thay từng mention bằng `<@userId>`, gộp các
/// mention cùng một người đứng liền nhau (`@An @An` → `@An`).
///
/// [transformPlainText] áp lên phần chữ thường giữa các mention (đổi emoticon),
/// tách riêng để không làm lệch vị trí mention hay đụng vào `<@userId>`.
OutgoingMentions resolveOutgoingMentions(
  String text, {
  required List<MentionSpan> picked,
  required List<RoomMember> members,
  String Function(String plainText) transformPlainText = _unchanged,
}) {
  final spans = findMentionSpans(text, picked: picked, members: members);
  final buffer = StringBuffer();
  final mentionedUserIds = <String>[];
  MentionSpan? previous;
  var cursor = 0;
  for (final span in spans) {
    final gap = text.substring(cursor, span.start);
    final repeatsPrevious =
        previous != null &&
        previous.userId == span.userId &&
        cursor == previous.end &&
        gap.trim().isEmpty &&
        !gap.contains('\n');
    if (!repeatsPrevious) {
      buffer
        ..write(transformPlainText(gap))
        ..write('<@${span.userId}>');
      if (!mentionedUserIds.contains(span.userId)) {
        mentionedUserIds.add(span.userId);
      }
      previous = span;
    }
    cursor = span.end;
  }
  buffer.write(transformPlainText(text.substring(cursor)));

  return OutgoingMentions(
    text: buffer.toString(),
    mentionedUserIds: mentionedUserIds,
    // `@All` chỉ có nghĩa trong nhóm.
    mentionsAll: members.isNotEmpty && textMentionsName(text, _mentionAllName),
  );
}

String _unchanged(String text) => text;

bool _isIntact(String text, MentionSpan mention) {
  if (mention.end > text.length) return false;
  if (text.substring(mention.start, mention.end) != mention.label) {
    return false;
  }
  // Gõ dính chữ vào trước/sau ("x@An", "@Anh" từ "@An") thì không còn là
  // mention.
  final touchesBefore =
      mention.start > 0 &&
      _isNameChar(text.substring(mention.start - 1, mention.start));
  final touchesAfter =
      mention.end < text.length &&
      _isNameChar(text.substring(mention.end, mention.end + 1));
  return !touchesBefore && !touchesAfter;
}

final _nameCharPattern = RegExp('[$mentionNameChars]');

bool _isNameChar(String char) => _nameCharPattern.hasMatch(char);

/// Khoá so khớp tên: bỏ phân biệt hoa/thường và số dấu cách.
String _nameKey(String name) =>
    name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// Khoá tên (tên hiển thị, username, cả dạng NFD) → các userId mang tên đó.
Map<String, Set<String>> _userIdsByNameKey(List<RoomMember> members) {
  final userIdsByKey = <String, Set<String>>{};
  void register(String name, String userId) {
    if (name.trim().isEmpty) return;
    for (final key in {_nameKey(name), _nameKey(toNfd(name))}) {
      userIdsByKey.putIfAbsent(key, () => <String>{}).add(userId);
    }
  }

  for (final member in members) {
    register(member.displayName, member.userId);
    register(member.username, member.userId);
  }
  return userIdsByKey;
}

List<MentionSpan> _findTypedMentions(String text, List<RoomMember> members) {
  if (members.isEmpty || !text.contains('@')) return const [];
  final userIdByUniqueKey = {
    for (final entry in _userIdsByNameKey(members).entries)
      if (entry.value.length == 1) entry.key: entry.value.single,
  };
  if (userIdByUniqueKey.isEmpty) return const [];

  // Tên dài trước để "@Anh" không bị bắt thành "@An".
  final alternatives = userIdByUniqueKey.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  final pattern = RegExp(
    '(?<![$mentionNameChars])@(${alternatives.map(escapeMentionName).join('|')})'
    '(?![$mentionNameChars])',
    caseSensitive: false,
    unicode: true,
  );
  return [
    for (final match in pattern.allMatches(text))
      if (userIdByUniqueKey[_nameKey(match.group(1)!)] case final userId?)
        MentionSpan(start: match.start, userId: userId, label: match.group(0)!),
  ];
}
