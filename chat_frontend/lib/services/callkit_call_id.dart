/// Đổi qua lại giữa id cuộc gọi của hệ thống (`call_<ULID>`) và UUID mà CallKit
/// của iOS bắt buộc dùng để gọi tên một cuộc gọi.
///
/// ULID và UUID cùng là 128 bit nên đổi thẳng được cả hai chiều, không cần bảng
/// tra: sự kiện CallKit chỉ mang UUID vẫn suy ra đúng cuộc gọi, kể cả khi app
/// vừa được đánh thức và chưa giữ trạng thái nào. Backend cài đúng phép đổi này
/// ở `CallKitUuid.java` để đặt UUID vào push VoIP — hai bên phải khớp nhau.
library;

const String _callIdPrefix = 'call_';
const String _ulidSymbols = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const int _ulidLength = 26;
const int _bitsPerUlidSymbol = 5;
const int _uuidHexLength = 32;

/// Vị trí các dấu gạch trong dạng viết chuẩn 8-4-4-4-12 của UUID.
const List<int> _uuidGroupEnds = [8, 12, 16, 20];

final BigInt _uuidLimit = BigInt.one << 128;
final BigInt _ulidSymbolMask = BigInt.from(_ulidSymbols.length - 1);

/// UUID (chữ thường) của [callId], hoặc null nếu [callId] không có dạng
/// `call_<ULID>`.
String? callKitUuidForCallId(String callId) {
  if (!callId.startsWith(_callIdPrefix)) return null;
  final ulid = callId.substring(_callIdPrefix.length).toUpperCase();
  if (ulid.length != _ulidLength) return null;

  var bits = BigInt.zero;
  for (final symbol in ulid.split('')) {
    final value = _ulidSymbols.indexOf(symbol);
    if (value < 0) return null;
    bits = (bits << _bitsPerUlidSymbol) | BigInt.from(value);
  }
  // 26 ký tự mang 130 bit; ULID hợp lệ chỉ dùng 128.
  if (bits >= _uuidLimit) return null;

  final hex = bits.toRadixString(16).padLeft(_uuidHexLength, '0');
  final groups = <String>[];
  var start = 0;
  for (final end in [..._uuidGroupEnds, _uuidHexLength]) {
    groups.add(hex.substring(start, end));
    start = end;
  }
  return groups.join('-');
}

/// Id cuộc gọi (`call_<ULID>`) ứng với [uuid], hoặc null nếu [uuid] không phải
/// UUID. iOS trả UUID lúc chữ hoa lúc chữ thường nên không phân biệt.
String? callIdForCallKitUuid(String uuid) {
  final hex = uuid.replaceAll('-', '');
  if (hex.length != _uuidHexLength) return null;
  final parsed = BigInt.tryParse(hex, radix: 16);
  if (parsed == null) return null;

  var bits = parsed;
  final symbols = List<String>.filled(_ulidLength, _ulidSymbols[0]);
  for (var i = _ulidLength - 1; i >= 0; i--) {
    symbols[i] = _ulidSymbols[(bits & _ulidSymbolMask).toInt()];
    bits >>= _bitsPerUlidSymbol;
  }
  return '$_callIdPrefix${symbols.join()}';
}
