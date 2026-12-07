/// Quy ước tên kênh Centrifugo phía client, đối xứng với `ChannelNames` ở
/// backend: `chat:dm:<a>_<b>` cho DM và `chat:room:<conversationId>` cho nhóm.
///
/// Tách riêng vì "khoá chat" mà client dùng cho cache/route (peerId với DM,
/// conversationId với nhóm) KHÔNG trùng với tên kênh — chỗ nào cũng tự tách
/// chuỗi thì mỗi nơi sai một kiểu.
library;

const String _dmPrefix = 'chat:dm:';
const String _roomPrefix = 'chat:room:';

/// Id hội thoại nhóm của một kênh nhóm; null khi kênh không phải kênh nhóm
/// (DM, kênh hệ thống) — nơi gọi phân biệt được "nhóm nào" với "không phải
/// nhóm" mà không phải tự cắt chuỗi.
String? roomIdFromChannel(String channel) {
  if (!channel.startsWith(_roomPrefix)) return null;
  final roomId = channel.substring(_roomPrefix.length);
  return roomId.isEmpty ? null : roomId;
}

/// Khoá chat tương ứng một kênh: id nhóm với kênh nhóm, id người đối diện với
/// kênh DM. Trả null khi kênh không phải kênh chat, hoặc khi không tách được
/// (thiếu [myUserId], hoặc kênh DM của hai người khác).
///
/// Không tách bằng `split('_')` vì bản thân user id đã chứa "_" (tiền tố "u_"),
/// nên phải so khớp theo tiền tố / hậu tố như backend làm.
String? chatIdFromChannel(String channel, String? myUserId) {
  if (channel.startsWith(_roomPrefix)) {
    final roomId = channel.substring(_roomPrefix.length);
    return roomId.isEmpty ? null : roomId;
  }
  if (!channel.startsWith(_dmPrefix) || myUserId == null || myUserId.isEmpty) {
    return null;
  }
  final pair = channel.substring(_dmPrefix.length);
  if (pair.startsWith('${myUserId}_')) {
    return pair.substring(myUserId.length + 1);
  }
  if (pair.endsWith('_$myUserId')) {
    return pair.substring(0, pair.length - myUserId.length - 1);
  }
  return null;
}
