import '../../data/models/message.dart';
import '../../data/models/pin.dart';
import 'message_album.dart';

/// Item trong chat list — date separator, bubble tin, cụm ảnh (album) và bong
/// bóng lời nhắn của nó, system message (pin event log), hoặc vạch ngăn "Tin
/// nhắn chưa đọc".
class ChatItem {
  ChatItem.dateSep(this.dateLabel)
    : isAlbumHeader = false,
      message = null,
      albumMessages = null,
      pinEvent = null,
      unreadDividerCount = null,
      isClusterHead = false,
      isClusterTail = false,
      isLastFromMe = false;
  ChatItem.bubble(
    this.message, {
    required this.isClusterHead,
    required this.isClusterTail,
    required this.isLastFromMe,
  }) : isAlbumHeader = false,
       dateLabel = null,
       albumMessages = null,
       pinEvent = null,
       unreadDividerCount = null;

  /// Nhiều tin ảnh gửi liền nhau, gộp thành một khối lưới (xem
  /// `message_album.dart`). [message] giữ tin CUỐI cụm để mọi đường đi chung
  /// theo "tin của item này" (giờ hiển thị, mốc đã đọc, dò item đang dựng) vẫn
  /// chạy như với một bubble thường.
  ChatItem.album(
    List<ChatMessage> messages, {
    required this.isClusterHead,
    required this.isClusterTail,
    required this.isLastFromMe,
  }) : isAlbumHeader = false,
       albumMessages = messages,
       message = messages.last,
       dateLabel = null,
       pinEvent = null,
       unreadDividerCount = null;

  /// Lời nhắn và trích dẫn gửi kèm một cụm ảnh, đứng ngay trên cụm đó. [message]
  /// là ảnh MỞ ĐẦU cụm — tin thật sự mang lời nhắn — nên cùng một tin có mặt ở
  /// hai item; mọi đường tra "tin này nằm ở item nào" đều trỏ về cụm ảnh.
  ChatItem.albumHeader(this.message, {required this.isClusterHead})
    : isAlbumHeader = true,
      dateLabel = null,
      albumMessages = null,
      pinEvent = null,
      unreadDividerCount = null,
      isClusterTail = false,
      isLastFromMe = false;

  ChatItem.pinEvent(this.pinEvent)
    : isAlbumHeader = false,
      dateLabel = null,
      message = null,
      albumMessages = null,
      unreadDividerCount = null,
      isClusterHead = false,
      isClusterTail = false,
      isLastFromMe = false;

  /// Vạch ngăn hiển thị ngay phía trên tin chưa đọc đầu tiên khi mở hội thoại.
  /// [count] = số tin chưa đọc để hiện nhãn ("N tin nhắn chưa đọc").
  ChatItem.unreadDivider(this.unreadDividerCount)
    : isAlbumHeader = false,
      dateLabel = null,
      message = null,
      albumMessages = null,
      pinEvent = null,
      isClusterHead = false,
      isClusterTail = false,
      isLastFromMe = false;

  final String? dateLabel;
  final ChatMessage? message;
  final List<ChatMessage>? albumMessages;
  final PinEventEntry? pinEvent;
  final int? unreadDividerCount;
  final bool isAlbumHeader;
  final bool isClusterHead;
  final bool isClusterTail;
  final bool isLastFromMe;

  bool get isDateSep => dateLabel != null;
  bool get isPinEvent => pinEvent != null;
  bool get isUnreadDivider => unreadDividerCount != null;
  bool get isAlbum => albumMessages != null;

  /// Item này có chứa tin [messageId] không — album chứa nhiều tin nên không
  /// thể chỉ so với [message].
  bool containsMessage(String messageId) {
    if (isAlbumHeader) return false;
    final album = albumMessages;
    if (album != null) {
      return album.any((m) => m.id == messageId);
    }
    return message?.id == messageId;
  }

  /// Id của tin CÓ widget thật trên màn để neo thao tác cuộn tới [messageId].
  ///
  /// Album dài hơn số ô lưới vẽ được thì phần dư nằm sau nhãn "+N", không có
  /// widget nào để `ensureVisible` bám vào — neo tạm vào ô cuối còn hiện, cuộn
  /// tới cụm vẫn hơn là đứng yên.
  String visibleAnchorIdFor(String messageId) {
    final album = albumMessages;
    if (album == null) return messageId;
    final index = album.indexWhere((m) => m.id == messageId);
    if (index < 0 || index < kAlbumMaxVisibleImages) return messageId;
    return album[kAlbumMaxVisibleImages - 1].id;
  }

  /// Tin đại diện cho việc dò xem item này có đang được dựng hay không — luôn
  /// là một tin có ô/bong bóng thật trên màn.
  String? get renderedMessageId {
    if (isAlbumHeader) return null;
    final album = albumMessages;
    if (album == null) return message?.id;
    final lastVisible = album.length > kAlbumMaxVisibleImages
        ? kAlbumMaxVisibleImages - 1
        : album.length - 1;
    return album[lastVisible].id;
  }
}
