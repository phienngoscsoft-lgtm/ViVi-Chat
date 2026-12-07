import 'package:flutter/foundation.dart';

/// Bộ lọc người dùng có thể áp dụng trên tab "Files" của global search.
@immutable
class FileSearchFilter {
  /// Loại file lọc (pdf, word, excel, powerpoint). null nghĩa là tất cả.
  final String? fileType;

  /// Khoảng thời gian [from, to). Cả 2 phải set cùng hoặc cùng null.
  final DateTime? from;
  final DateTime? to;

  const FileSearchFilter({this.fileType, this.from, this.to});

  static const empty = FileSearchFilter();

  bool get hasFileType => fileType != null;
  bool get hasDateRange => from != null && to != null;
  bool get isEmpty => !hasFileType && !hasDateRange;

  FileSearchFilter copyWithFileType(String? type) =>
      FileSearchFilter(fileType: type, from: from, to: to);

  FileSearchFilter copyWithDateRange(DateTime? from, DateTime? to) =>
      FileSearchFilter(fileType: fileType, from: from, to: to);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FileSearchFilter &&
          other.fileType == fileType &&
          other.from == from &&
          other.to == to);

  @override
  int get hashCode => Object.hash(fileType, from, to);
}
