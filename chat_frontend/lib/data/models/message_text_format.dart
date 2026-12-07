import 'package:flutter/foundation.dart';

import '../../core/text/text_format_tokens.dart';

export '../../core/text/text_format_tokens.dart';

/// Bộ kiểu của một đoạn chữ (feature 040).
@immutable
class InlineStyle {
  const InlineStyle({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.code = false,
    this.size,
    this.color,
  });

  static const InlineStyle none = InlineStyle();

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;
  final bool code;
  final TextSizeLevel? size;
  final TextColorToken? color;

  bool get isEmpty =>
      !bold &&
      !italic &&
      !underline &&
      !strike &&
      !code &&
      size == null &&
      color == null;

  InlineStyle copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strike,
    bool? code,
    TextSizeLevel? size,
    bool clearSize = false,
    TextColorToken? color,
    bool clearColor = false,
  }) => InlineStyle(
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    underline: underline ?? this.underline,
    strike: strike ?? this.strike,
    code: code ?? this.code,
    size: clearSize ? null : (size ?? this.size),
    color: clearColor ? null : (color ?? this.color),
  );

  @override
  bool operator ==(Object other) =>
      other is InlineStyle &&
      other.bold == bold &&
      other.italic == italic &&
      other.underline == underline &&
      other.strike == strike &&
      other.code == code &&
      other.size == size &&
      other.color == color;

  @override
  int get hashCode =>
      Object.hash(bold, italic, underline, strike, code, size, color);

  @override
  String toString() => 'InlineStyle(${toJsonFields()})';

  /// Các trường JSON của bộ kiểu — cờ `false` và giá trị mặc định bị bỏ cho gọn.
  Map<String, dynamic> toJsonFields() => {
    if (bold) 'b': true,
    if (italic) 'i': true,
    if (underline) 'u': true,
    if (strike) 'st': true,
    if (code) 'code': true,
    if (size != null) 'size': size!.code,
    if (color != null) 'color': color!.code,
  };

  factory InlineStyle.fromJsonFields(Map<String, dynamic> json) => InlineStyle(
    bold: json['b'] == true,
    italic: json['i'] == true,
    underline: json['u'] == true,
    strike: json['st'] == true,
    code: json['code'] == true,
    size: TextSizeLevel.fromCode(json['size']),
    color: TextColorToken.fromCode(json['color']),
  );
}

/// Một đoạn chữ `[start, end)` mang bộ kiểu [style]. Vị trí tính bằng UTF-16
/// code unit — cùng đơn vị với `String` của Dart và Java nên hai đầu khớp nhau.
@immutable
class TextSpanFormat {
  const TextSpanFormat(this.start, this.end, this.style);

  final int start;
  final int end;
  final InlineStyle style;

  int get length => end - start;

  TextSpanFormat copyWith({int? start, int? end, InlineStyle? style}) =>
      TextSpanFormat(start ?? this.start, end ?? this.end, style ?? this.style);

  Map<String, dynamic> toJson() => {
    's': start,
    'e': end,
    ...style.toJsonFields(),
  };

  /// `null` khi thiếu vị trí — dữ liệu hỏng không được làm hỏng cả tin.
  static TextSpanFormat? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final json = raw.cast<String, dynamic>();
    final start = json['s'];
    final end = json['e'];
    if (start is! num || end is! num) return null;
    return TextSpanFormat(
      start.toInt(),
      end.toInt(),
      InlineStyle.fromJsonFields(json),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TextSpanFormat &&
      other.start == start &&
      other.end == end &&
      other.style == style;

  @override
  int get hashCode => Object.hash(start, end, style);

  @override
  String toString() => 'Span[$start,$end)$style';
}

/// Dòng thứ [line] (tách theo `\n`) là mục danh sách [type] cấp [level].
@immutable
class ListLineFormat {
  const ListLineFormat(this.line, this.type, this.level);

  final int line;
  final ListType type;
  final int level;

  ListLineFormat copyWith({int? line, ListType? type, int? level}) =>
      ListLineFormat(line ?? this.line, type ?? this.type, level ?? this.level);

  Map<String, dynamic> toJson() => {
    'line': line,
    'type': type.code,
    'level': level,
  };

  static ListLineFormat? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final line = raw['line'];
    final level = raw['level'];
    final type = ListType.fromCode(raw['type']);
    if (line is! num || level is! num || type == null) return null;
    final levelValue = level.toInt();
    if (levelValue < kMinListLevel || levelValue > kMaxListLevel) return null;
    return ListLineFormat(line.toInt(), type, levelValue);
  }

  @override
  bool operator ==(Object other) =>
      other is ListLineFormat &&
      other.line == line &&
      other.type == type &&
      other.level == level;

  @override
  int get hashCode => Object.hash(line, type, level);

  @override
  String toString() => 'List(line $line, $type, L$level)';
}

/// Định dạng chữ của một tin (feature 040) — trường `format` trên payload.
///
/// Sự có mặt của nó (kể cả khi rỗng) nghĩa là: KHÔNG áp luật cặp dấu `*…*` cũ
/// lên chữ của tin. Xem `specs/040-rich-text-formatting/data-model.md`.
@immutable
class MessageTextFormat {
  const MessageTextFormat({
    this.version = currentVersion,
    this.spans = const [],
    this.lists = const [],
  });

  static const int currentVersion = 1;

  final int version;
  final List<TextSpanFormat> spans;
  final List<ListLineFormat> lists;

  bool get isEmpty => spans.isEmpty && lists.isEmpty;

  /// Phiên bản app này hiểu được. Phiên bản lạ → vẽ chữ như chữ thuần.
  bool get isSupportedVersion => version == currentVersion;

  ListLineFormat? listLineAt(int line) =>
      lists.where((entry) => entry.line == line).firstOrNull;

  /// Đọc khoan dung: phần tử hỏng bị bỏ, không ném lỗi.
  static MessageTextFormat? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final version = raw['v'];
    if (version is! num) return null;
    return MessageTextFormat(
      version: version.toInt(),
      spans: [
        for (final entry in (raw['spans'] as List?) ?? const [])
          ?TextSpanFormat.tryParse(entry),
      ],
      lists: [
        for (final entry in (raw['lists'] as List?) ?? const [])
          ?ListLineFormat.tryParse(entry),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
    'v': version,
    if (spans.isNotEmpty) 'spans': [for (final span in spans) span.toJson()],
    if (lists.isNotEmpty) 'lists': [for (final line in lists) line.toJson()],
  };

  /// Bản đã chuẩn hoá theo chữ dài [textLength] và có [lineCount] dòng:
  /// kẹp vị trí, bỏ đoạn rỗng/không kiểu, bỏ đoạn chồng lên đoạn trước, gộp đoạn
  /// liền kề cùng kiểu; bỏ dòng danh sách ngoài phạm vi hoặc trùng dòng.
  MessageTextFormat normalized({
    required int textLength,
    required int lineCount,
  }) {
    final sortedSpans = [
      for (final span in spans)
        span.copyWith(
          start: span.start.clamp(0, textLength),
          end: span.end.clamp(0, textLength),
        ),
    ]..sort((a, b) => a.start.compareTo(b.start));

    final keptSpans = <TextSpanFormat>[];
    for (final span in sortedSpans) {
      if (span.length <= 0 || span.style.isEmpty) continue;
      final previous = keptSpans.lastOrNull;
      if (previous != null && span.start < previous.end) continue;
      if (previous != null &&
          previous.end == span.start &&
          previous.style == span.style) {
        keptSpans[keptSpans.length - 1] = previous.copyWith(end: span.end);
        continue;
      }
      keptSpans.add(span);
    }

    final seenLines = <int>{};
    final keptLists = [
      for (final entry in [...lists]..sort((a, b) => a.line.compareTo(b.line)))
        if (entry.line >= 0 &&
            entry.line < lineCount &&
            seenLines.add(entry.line))
          entry,
    ];

    return MessageTextFormat(
      version: version,
      spans: keptSpans,
      lists: keptLists,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MessageTextFormat &&
      other.version == version &&
      listEquals(other.spans, spans) &&
      listEquals(other.lists, lists);

  @override
  int get hashCode =>
      Object.hash(version, Object.hashAll(spans), Object.hashAll(lists));

  @override
  String toString() => 'MessageTextFormat(v$version, $spans, $lists)';
}
