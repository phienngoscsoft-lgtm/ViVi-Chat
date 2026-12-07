import '../../data/models/avatar.dart';

/// Tham số truyền qua router `extra` khi mở một cuộc trò chuyện từ danh sách.
///
/// Mục đích: đưa sẵn tên hiển thị + avatar (mà dòng danh sách ĐÃ hiển thị) vào
/// [ChatScreen] ngay từ frame đầu, để header hiện avatar tức thì (ảnh đã nằm
/// trong cache) thay vì chờ resolve async rồi mới hiện — tránh cảnh "chữ cái →
/// 1s → avatar".
class ChatOpenArgs {
  const ChatOpenArgs({this.displayName, this.avatar});

  final String? displayName;
  final Avatar? avatar;
}
