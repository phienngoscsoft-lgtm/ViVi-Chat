import 'package:flutter/material.dart';

import '../../../data/models/message_text_format.dart';
import '../../../data/models/room.dart';
import '../text/formatted_text_spans.dart' show textStyleFor;
import '../text/rich_composer/composer_document.dart';
import '../text/rich_composer/composer_format_state.dart';
import '../text/rich_composer/composer_undo_history.dart';
import '../text/rich_composer/outgoing_message.dart';
import 'mention_text_editing_controller.dart';

/// Controller ô soạn có định dạng thấy ngay khi gõ (feature 040, research QĐ-01).
///
/// Vẫn là `TextEditingController` của `TextField` cũ — bộ gõ tiếng Việt, mention,
/// emoticon, dán ảnh giữ nguyên đường chạy. Lớp này chỉ thêm: một mô hình định
/// dạng dời theo mọi lần sửa chữ ([value] setter), cách vẽ kiểu chữ
/// ([buildTextSpan]), thao tác cho thanh công cụ, và lịch sử hoàn tác riêng.
class RichComposerController extends MentionTextEditingController {
  RichComposerController({required super.getRoomMembers});

  ComposerFormatState _format = ComposerFormatState.empty;

  /// Kiểu cho chữ gõ tiếp khi không bôi đen (bấm B rồi gõ). Mất khi con trỏ
  /// dời đi mà chữ không đổi, hoặc khi đã dùng cho một lần chèn.
  InlineStyle? _typingStyle;

  final ComposerUndoHistory _history = ComposerUndoHistory();

  ComposerFormatState get format => _format;
  bool get canUndo => _history.canUndo;
  bool get canRedo => _history.canRedo;

  /// Vùng chọn dùng cho thao tác định dạng. Ô soạn chưa từng được chạm (hoặc
  /// trình duyệt vừa đặt lại vùng chọn) → coi như con trỏ ở cuối chữ, giống
  /// hành vi cũ của thanh định dạng.
  TextSelection get _effectiveSelection => selection.isValid
      ? selection
      : TextSelection.collapsed(offset: text.length);

  ComposerDocument _document() =>
      ComposerDocument(text, _format, _effectiveSelection);

  ComposerSnapshot _snapshot() => ComposerSnapshot(value, _format);

  void _commit(ComposerDocument document, {TextRange? composing}) {
    _format = document.format;
    super.value = TextEditingValue(
      text: document.text,
      selection: document.selection,
      composing: composing ?? TextRange.empty,
    );
  }

  // ------------------------------------------------------------- Sửa chữ

  @override
  set value(TextEditingValue newValue) {
    final old = value;
    if (old.text == newValue.text) {
      if (old.selection != newValue.selection) _typingStyle = null;
      super.value = newValue;
      return;
    }
    final edit = _TextEdit.between(old, newValue);
    _history.record(_snapshot(), isTyping: edit.isTyping);

    final listShortcut = _listEditShortcut(edit);
    if (listShortcut != null) {
      _commit(listShortcut);
      return;
    }

    final document = _document()
      ..replace(
        edit.start,
        edit.oldEnd,
        edit.inserted,
        insertStyle: _insertStyleFor(edit),
      )
      ..selection = newValue.selection;
    _typingStyle = null;
    _applyStructuralFollowUps(document, edit, newValue);
    document.dropBrokenListLines();
    _commit(
      document,
      composing: document.text == newValue.text ? newValue.composing : null,
    );
  }

  /// Chữ chèn mang kiểu gì: kiểu đang chờ (bấm B rồi gõ) → kiểu của chữ bị thay
  /// (bộ gõ tiếng Việt đổi `a` thành `â`) → kiểu của chữ đứng trước.
  InlineStyle _insertStyleFor(_TextEdit edit) {
    if (_typingStyle != null) return _typingStyle!;
    if (edit.removed.isNotEmpty) return _format.styleAt(edit.start);
    return _inheritedStyleAt(edit.start);
  }

  InlineStyle _inheritedStyleAt(int offset) {
    final atLineStart = offset == 0 || text[offset - 1] == '\n';
    if (!atLineStart) return _format.styleAt(offset - 1);
    final hasFollowingChar = offset < text.length && text[offset] != '\n';
    return hasFollowingChar ? _format.styleAt(offset) : InlineStyle.none;
  }

  /// Sau lần sửa: nối tiếp danh sách khi xuống dòng, phủ danh sách lên các
  /// dòng vừa dán, hoặc tự đổi cặp dấu vừa gõ xong.
  void _applyStructuralFollowUps(
    ComposerDocument document,
    _TextEdit edit,
    TextEditingValue newValue,
  ) {
    if (edit.inserted == '\n') {
      document.continueListAfterNewline(edit.start);
      return;
    }
    final insertedNewlines = '\n'.allMatches(edit.inserted).length;
    if (insertedNewlines > 0) {
      document.extendListOverInsertedLines(edit.start, insertedNewlines);
      return;
    }
    if (edit.isSingleDelimiter && !newValue.composing.isValid) {
      final typedRaw = ComposerSnapshot(
        TextEditingValue(text: document.text, selection: document.selection),
        document.format,
      );
      if (document.applyDelimiterAutoFormat()) {
        // Bước riêng: hoàn tác ngay sau đó trả lại đúng dấu thô vừa gõ (FR-007).
        _history.record(typedRaw, isTyping: false);
        _typingStyle = document.styleAfterAutoFormat;
      }
    }
  }

  /// Backspace ngay sau ký hiệu đầu dòng → bỏ trọn ký hiệu; xoá dấu xuống dòng
  /// trước một mục danh sách → gộp dòng và bỏ ký hiệu của mục đó.
  ComposerDocument? _listEditShortcut(_TextEdit edit) {
    if (edit.inserted.isNotEmpty || edit.removed.isEmpty) return null;
    final document = _document();
    final line = document.lineOf(edit.start);
    final prefixEnd =
        document.lineStartOf(line) + document.prefixLengthOf(line);
    final deletesInsidePrefix =
        document.format.listAt(line) != null &&
        !edit.removed.contains('\n') &&
        edit.oldEnd <= prefixEnd;
    if (deletesInsidePrefix) return document..removeListPrefix(line);

    final nextLine = line + 1;
    if (edit.removed == '\n' && document.format.listAt(nextLine) != null) {
      final nextPrefix = document.prefixLengthOf(nextLine);
      document
        ..replace(edit.start, edit.oldEnd + nextPrefix, '')
        ..setCursor(edit.start)
        ..renumberOrderedLists();
      return document;
    }
    return null;
  }

  // ----------------------------------------------------- Trạng thái cho nút

  /// Kiểu tại con trỏ (không bôi đen) hoặc kiểu chung của vùng chọn.
  InlineStyle get activeStyle {
    final current = _effectiveSelection;
    if (current.isCollapsed) {
      return _typingStyle ?? _inheritedStyleAt(current.baseOffset);
    }
    final first = _format.styleAt(current.start);
    bool uniform(bool Function(InlineStyle style) test) =>
        _format.everyCharMatches(current.start, current.end, test);
    return InlineStyle(
      bold: uniform((style) => style.bold),
      italic: uniform((style) => style.italic),
      underline: uniform((style) => style.underline),
      strike: uniform((style) => style.strike),
      code: uniform((style) => style.code),
      size: uniform((style) => style.size == first.size) ? first.size : null,
      color: uniform((style) => style.color == first.color)
          ? first.color
          : null,
    );
  }

  /// Mục danh sách của dòng chứa con trỏ.
  ListLineFormat? get activeListLine {
    final document = _document();
    return _format.listAt(document.lineOf(_effectiveSelection.baseOffset));
  }

  bool get isInListItem => activeListLine != null;

  // ------------------------------------------------------ Thao tác kiểu chữ

  void toggleFlag(InlineFlag flag) {
    final current = _effectiveSelection;
    if (current.isCollapsed) {
      final active = activeStyle;
      _setTypingStyle(active.withFlag(flag, !active.has(flag)));
      return;
    }
    final enable = !_format.everyCharMatches(
      current.start,
      current.end,
      (style) => style.has(flag),
    );
    _restyleSelection((style) => style.withFlag(flag, enable));
  }

  void setSize(TextSizeLevel? size) => _applyToSelectionOrTyping(
    (style) => style.copyWith(size: size, clearSize: size == null),
  );

  void setColor(TextColorToken? color) => _applyToSelectionOrTyping(
    (style) => style.copyWith(color: color, clearColor: color == null),
  );

  /// Bỏ mọi kiểu chữ của vùng chọn; danh sách giữ nguyên (FR-012).
  void clearFormatting() => _applyToSelectionOrTyping((_) => InlineStyle.none);

  void _applyToSelectionOrTyping(InlineStyle Function(InlineStyle) transform) {
    final current = _effectiveSelection;
    if (current.isCollapsed) {
      _setTypingStyle(transform(activeStyle));
    } else {
      _restyleSelection(transform);
    }
  }

  void _setTypingStyle(InlineStyle style) {
    _typingStyle = style;
    notifyListeners();
  }

  void _restyleSelection(InlineStyle Function(InlineStyle) transform) {
    _history.record(_snapshot(), isTyping: false);
    final current = _effectiveSelection;
    _format = _format.restyle(current.start, current.end, transform);
    notifyListeners();
  }

  // ------------------------------------------------------- Thao tác danh sách

  void toggleList(ListType type) =>
      _editStructure((doc) => doc.toggleList(type));

  void indentList() => _editStructure((doc) => doc.shiftListLevel(1));

  void outdentList() => _editStructure((doc) => doc.shiftListLevel(-1));

  void _editStructure(void Function(ComposerDocument document) edit) {
    _history.record(_snapshot(), isTyping: false);
    final document = _document();
    edit(document);
    _commit(document);
  }

  // ------------------------------------------------------ Hoàn tác / làm lại

  void undo() => _restore(_history.undo(_snapshot()));

  void redo() => _restore(_history.redo(_snapshot()));

  void _restore(ComposerSnapshot? snapshot) {
    if (snapshot == null) return;
    _typingStyle = null;
    _format = snapshot.format;
    super.value = snapshot.value.copyWith(composing: TextRange.empty);
  }

  /// Gọi sau khi gửi tin / đổi hội thoại: hoàn tác không được mang tin đã gửi
  /// quay lại ô soạn (US6 #5).
  void resetHistory() => _history.clear();

  /// Trả định dạng của một nháp — gọi SAU khi đã gán đúng chữ của nháp đó.
  void restoreFormat(ComposerFormatState format) {
    _format = format;
    _history.clear();
    notifyListeners();
  }

  // ---------------------------------------------------------------- Gửi

  OutgoingFormattedMessage buildOutgoing({
    required List<RoomMember> members,
    required String Function(String plainText) transformPlainText,
  }) => buildOutgoingMessage(
    text,
    _format,
    picked: pickedMentions,
    members: members,
    transformPlainText: transformPlainText,
  );

  // ---------------------------------------------------------------- Vẽ

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    if (_format.spans.isEmpty || text.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final mentions = mentionHighlightRanges();
    final boundaries = <int>{
      0,
      text.length,
      for (final span in _format.spans) ...[span.start, span.end],
      for (final mention in mentions) ...[mention.start, mention.end],
    }.where((offset) => offset >= 0 && offset <= text.length).toList()..sort();

    final children = <InlineSpan>[];
    for (var index = 0; index + 1 < boundaries.length; index++) {
      final start = boundaries[index];
      final end = boundaries[index + 1];
      if (start >= end) continue;
      final formatStyle = _format.styleAt(start);
      final styled = formatStyle.isEmpty
          ? base
          : textStyleFor(formatStyle, base);
      final segment = text.substring(start, end);
      final inMention = mentions.any((m) => m.start <= start && end <= m.end);
      if (inMention) {
        children.add(TextSpan(text: segment, style: mentionStyle(styled)));
      } else {
        children.addAll(plainSegmentSpans(segment, styled));
      }
    }
    return TextSpan(children: children, style: base);
  }
}

/// Một lần sửa chữ: thay `[start, oldEnd)` của chữ cũ bằng [inserted].
class _TextEdit {
  const _TextEdit(this.start, this.oldEnd, this.removed, this.inserted);

  final int start;
  final int oldEnd;
  final String removed;
  final String inserted;

  static const _delimiters = {'*', '_', '~', '`'};

  /// Gõ/xoá từng chút — gộp được trong lịch sử hoàn tác.
  bool get isTyping =>
      inserted.length <= 2 &&
      removed.length <= 2 &&
      !inserted.contains('\n') &&
      !removed.contains('\n');

  bool get isSingleDelimiter =>
      removed.isEmpty && _delimiters.contains(inserted);

  /// Ưu tiên suy từ vùng chọn (đúng chỗ người dùng gõ kể cả khi chữ lặp, vd
  /// "aa" → "aaa"); không khớp thì so phần đầu và phần cuối chung.
  factory _TextEdit.between(TextEditingValue old, TextEditingValue updated) {
    final fromSelection = _fromSelection(old, updated);
    if (fromSelection != null) return fromSelection;
    final oldText = old.text;
    final newText = updated.text;
    final maxCommon = oldText.length < newText.length
        ? oldText.length
        : newText.length;
    var prefix = 0;
    while (prefix < maxCommon && oldText[prefix] == newText[prefix]) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < maxCommon - prefix &&
        oldText[oldText.length - 1 - suffix] ==
            newText[newText.length - 1 - suffix]) {
      suffix++;
    }
    final oldEnd = oldText.length - suffix;
    return _TextEdit(
      prefix,
      oldEnd,
      oldText.substring(prefix, oldEnd),
      newText.substring(prefix, newText.length - suffix),
    );
  }

  static _TextEdit? _fromSelection(
    TextEditingValue old,
    TextEditingValue updated,
  ) {
    final before = old.selection;
    final after = updated.selection;
    if (!before.isValid || !after.isValid || !after.isCollapsed) return null;
    final start = before.start;
    final insertedEnd = after.baseOffset;
    if (insertedEnd < start || start > old.text.length) return null;
    if (insertedEnd > updated.text.length) return null;
    final inserted = updated.text.substring(start, insertedEnd);
    final rebuilt = old.text.replaceRange(start, before.end, inserted);
    if (rebuilt != updated.text) return null;
    return _TextEdit(
      start,
      before.end,
      old.text.substring(start, before.end),
      inserted,
    );
  }
}
