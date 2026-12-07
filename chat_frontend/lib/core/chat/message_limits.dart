import 'package:flutter/services.dart';

/// Số ký tự tối đa của phần text một tin nhắn. Phải khớp với
/// `@Size(max = 4000)` trên `DmDtos.SendMessageRequest` ở backend (DM và tin
/// nhóm dùng chung DTO đó) — lệch số sẽ khiến composer cho gõ nhưng server
/// từ chối.
///
/// Đơn vị đếm là UTF-16 code unit, đúng đơn vị `String.length` của Java mà
/// Bean Validation dùng.
const int kMessageTextMaxLength = 4000;

/// Còn bao nhiêu ký tự thì composer bắt đầu hiện bộ đếm. Dưới ngưỡng này bộ
/// đếm ẩn đi để ô soạn không bị nhiễu trong phần lớn thời gian gõ.
const int kMessageTextCounterThreshold = 200;

/// Cắt [text] về tối đa [kMessageTextMaxLength] code unit, lùi thêm 1 nếu điểm
/// cắt rơi vào giữa một cặp surrogate — emoji chiếm 2 code unit, cắt đôi sẽ
/// sinh ký tự rác không render được.
String truncateMessageText(String text) {
  if (text.length <= kMessageTextMaxLength) return text;

  final lastKept = text.codeUnitAt(kMessageTextMaxLength - 1);
  final splitsSurrogatePair = lastKept >= 0xD800 && lastKept <= 0xDBFF;
  return text.substring(
    0,
    splitsSurrogatePair ? kMessageTextMaxLength - 1 : kMessageTextMaxLength,
  );
}

/// Chặn ô soạn vượt [kMessageTextMaxLength] ngay khi gõ hoặc dán, thay cho
/// `TextField.maxLength` — `maxLength` đếm theo grapheme nên 4000 emoji vẫn
/// lọt qua rồi bị server trả 400.
class MessageLengthLimitingFormatter extends TextInputFormatter {
  const MessageLengthLimitingFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.length <= kMessageTextMaxLength) return newValue;

    final truncated = truncateMessageText(newValue.text);
    return TextEditingValue(
      text: truncated,
      selection: TextSelection.collapsed(offset: truncated.length),
    );
  }
}
