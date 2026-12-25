import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../emoji/chomp_emoticon.dart';
import '../emoji/emoji_only_text.dart';
import '../outbox/unsent_message_actions.dart';
import '../../../core/widgets/safe_hover_region.dart';
import '../../../data/models/avatar.dart';
import '../../../data/models/message.dart';
import '../../../data/models/room.dart';
import '../../../core/text/inline_format_delimiters.dart';
import '../text/inline_markdown_parser.dart';
import 'avatar_with_presence.dart';
import 'bubble_anchor.dart';
import 'bubble_content_column.dart';
import 'emoji_image.dart';
import 'formatted_message_text.dart';
import 'media_viewer.dart';
import 'message_album_grid.dart';
import 'message_bubble_contact.dart';
import 'message_bubble_file.dart';
import 'message_mark_icons.dart';
import 'message_bubble_video.dart';
import 'single_media_box.dart';
import 'message_bubble_image.dart';
import 'message_bubble_sticker.dart';
import 'message_bubble_appointment.dart';
import 'message_bubble_audio.dart';
import 'message_bubble_location.dart';
import 'message_bubble_call.dart';
import 'link_preview_card.dart';
import 'message_hover_actions.dart';
import 'overlay_anchor.dart';
import 'reaction_burst.dart';
import 'reaction_picker.dart';
import 'share_arrow_icon.dart';
import 'reaction_users_sheet.dart';
import 'reactions_badge.dart';
import 'selectable_message_text.dart';
import '../../../l10n/app_localizations.dart';

/// Bubble tin nhắn theo style Zalo PC:
/// - Bubble peer: thẻ trắng + shadow nhẹ; bubble mình: thẻ xanh nhạt.
/// - Bubble **ôm sát nội dung**, có **min-width** để cân với timestamp.
/// - Timestamp 11px xám **bên trong** bubble, dưới text, căn trái.
/// - Avatar peer chỉ hiện ở **đầu cụm**; các tin sau trong cụm chừa khoảng
///   trống bằng avatar — visually thẳng hàng nhưng không lặp avatar.
/// - "Đã gửi" hiển thị dưới bubble cuối cùng của mình (mock receipt).
/// - Long-press / right-click → gọi `onLongPressAt` với **neo bubble** (rect
///   global + ảnh chụp) để parent neo menu theo bubble: popup dọc trên
///   desktop, lớp phủ lưới trên mobile (style Zalo).
/// - Hover (web/desktop) → render hover toolbar (3 nút action + like) qua
///   **root overlay**, vị trí được anchor theo bubble — không gây layout
///   shift cho các tin nhắn khác trong list. Hover vào like → mở
///   reaction picker cũng qua root overlay.
class MessageBubble extends StatefulWidget {
  const MessageBubble({
    super.key,
    required this.text,
    this.format,
    required this.timestamp,
    required this.isMe,
    required this.isClusterHead,
    required this.isClusterTail,
    required this.isLastFromMe,
    this.peerDisplayName = '',
    this.peerSeed = '',
    this.isRoom = false,
    this.senderHeaderName,
    this.senderRoleLabel,
    this.senderLeftRoom = false,
    this.senderSeed,
    this.senderAvatar,
    this.onSenderAvatarTap,
    this.reactionEmojis = const [],
    this.reactionCount = 0,
    this.reactionUsers = const [],
    this.isBookmarked = false,
    this.isPinned = false,
    this.isSelected = false,
    this.selectionMode = false,
    this.isRecalled = false,
    this.isForwarded = false,
    this.replyTo,
    this.attachment,
    this.albumCells,
    this.sticker,
    this.messageId,
    this.contact,
    this.location,
    this.call,
    this.onCallBack,
    this.linkPreview,
    this.isHighlighted = false,
    this.myUserId = '',
    this.onOpenChat,
    this.contentType = 'text',
    this.mySelectedEmoji,
    this.onLongPressAt,
    this.onTap,
    this.onTapQuote,
    this.onReply,
    this.onForward,
    this.onReactionSelect,
    this.onOpenMedia,
    this.mentionNames = const [],
    this.roomMembers = const [],
    this.readers = const [],
    this.isSeen = false,
    this.showDeliveryTick = true,
    this.appointment,
    this.onViewAppointment,
    this.status = MessageStatus.sent,
    this.onRetry,
  });

  final String text;

  /// Feature 040 — định dạng chữ của tin (cả chú thích tệp). Null → luật cặp
  /// dấu `*…*` cũ.
  final MessageTextFormat? format;
  final DateTime timestamp;
  final bool isMe;
  final MessageStatus status;
  final VoidCallback? onRetry;
  final List<String> mentionNames;
  final List<RoomMember> roomMembers;

  /// Đầu cụm peer → hiển thị avatar; không thì chừa space.
  final bool isClusterHead;

  /// Cuối cụm → tăng padding dưới để tách cụm.
  final bool isClusterTail;

  /// Tin nhắn của mình mới nhất → render "Đã gửi" bên dưới (mock).
  final bool isLastFromMe;
  final List<RoomMember> readers;

  /// Tin của mình đã được người kia (hoặc ít nhất một thành viên nhóm) xem tới
  /// → dấu ✓✓ cạnh giờ; chưa thì ✓.
  final bool isSeen;

  /// Tắt cho bong bóng lời nhắn đứng trên cụm ảnh: lúc ảnh còn đang tải lên mà
  /// bong bóng này đã hiện ✓ thì người gửi tưởng cả lượt đã gửi xong.
  final bool showDeliveryTick;

  final String peerDisplayName;
  final String peerSeed;

  /// Tin thuộc hội thoại nhóm. Bubble người khác trong nhóm dùng viền đậm hơn
  /// DM để tách tin giữa nhiều người gửi xen kẽ.
  final bool isRoom;

  /// Feature 014 — Tên người gửi hiển thị phía trên bubble ở đầu cụm cho ROOM
  /// (non-self). Null cho DM hoặc không phải đầu cụm.
  final String? senderHeaderName;

  /// Feature 029 — Nhãn vai trò ("Trưởng nhóm" / "Phó nhóm") đi kèm tên người
  /// gửi. Null khi nhóm tắt cờ đánh dấu, khi người gửi là thành viên thường,
  /// hoặc khi đây là hội thoại 1-1.
  final String? senderRoleLabel;

  /// Người gửi không còn trong nhóm — đổi tông của [senderRoleLabel].
  final bool senderLeftRoom;

  /// Feature 014 — Seed riêng cho avatar sender ở đầu cụm ROOM (thường là
  /// userId của sender). Null → fallback dùng peerSeed.
  final String? senderSeed;

  /// Feature 015 — Avatar của người gửi tin nhắn (top avatar trong cụm).
  final Avatar? senderAvatar;

  /// Bấm avatar người gửi (đầu cụm, tin của người khác) — mở hồ sơ kiểu Zalo.
  /// Null = avatar tĩnh (bản xem trước trong menu ngữ cảnh, kết quả tìm kiếm…).
  final VoidCallback? onSenderAvatarTap;

  /// Danh sách emoji distinct đã thả; rỗng = không hiển thị badge.
  final List<String> reactionEmojis;
  final int reactionCount;

  /// Ai đã thả emoji nào — caller tra sẵn tên/avatar. Dùng cho tooltip hover
  /// và danh sách mở khi chạm badge. Rỗng → badge chỉ hiển thị số.
  final List<ReactionUser> reactionUsers;

  final bool isBookmarked;
  final bool isPinned;

  /// Bubble đang ở trạng thái "đã chọn" (chế độ chọn nhiều tin).
  final bool isSelected;

  /// Toàn màn đang ở chế độ chọn nhiều → tap = toggle select; bỏ qua context menu.
  final bool selectionMode;

  /// Emoji đang được chính người dùng phản ứng — truyền vào reaction picker
  /// để highlight đúng emoji đang chọn.
  final String? mySelectedEmoji;

  /// Feature 003 — Tin đã thu hồi: bubble render placeholder "Tin nhắn đã thu
  /// hồi" thay text; bỏ quote panel, bỏ forward label, bỏ reactions footer.
  final bool isRecalled;

  /// Feature 003 — Tin được tạo qua forward: render nhãn "Đã chuyển tiếp"
  /// phía trên text bubble.
  final bool isForwarded;

  /// Feature 003 — Reply ref đã được server trả về cùng message. Non-null →
  /// render quote panel phía trên text. Nếu `replyTo.isRecalled`, panel hiển
  /// thị placeholder "Tin nhắn đã thu hồi" thay vì snippet.
  final ReplyToRef? replyTo;

  /// Feature 008 — Attachment đính kèm (ảnh/video). Non-null → bubble render
  /// preview (image inline cho `contentType=image`, placeholder play cho
  /// `video`). Tap → mở [MediaViewer] fullscreen.
  final Attachment? attachment;

  /// Nhiều ảnh gửi liền nhau được gộp thành một **album** (xem
  /// [MessageAlbumGrid]): bubble giữ nguyên phần khung ngoài (avatar, tên
  /// người gửi, giờ, trạng thái gửi) nhưng thân là lưới ảnh. Mỗi ô trong lưới
  /// vẫn là một tin nhắn riêng và tự xử lý chạm / menu của nó, nên các callback
  /// mức bubble (`onReply`, `onForward`, `onLongPressAt`…) không dùng ở đây.
  final List<AlbumImageCell>? albumCells;

  /// Feature 011 — Sticker đính kèm. Non-null + `contentType=sticker` → bubble
  /// render `MessageBubbleSticker` (cỡ theo [Sticker.renderSize], không khung). Null khi tin
  /// sticker mà sticker đã bị admin hard-delete → render fallback placeholder.
  final Sticker? sticker;

  /// Id tin nhắn — dùng làm khóa cho hiệu ứng xuất hiện của sticker (chỉ nảy
  /// một lần mỗi tin). Null cho tin không cần hiệu ứng.
  final String? messageId;

  /// Feature 012 — Contact card snapshot. Non-null + `contentType=contact` →
  /// bubble render `MessageBubbleContact`.
  final ContactRef? contact;

  /// Feature Vị trí — snapshot toạ độ. Non-null + `contentType=location` →
  /// bubble render `MessageBubbleLocation`.
  final LocationRef? location;

  /// Feature 017 — Lịch sử cuộc gọi. Non-null + `contentType=call` →
  /// bubble render `MessageBubbleCall`.
  final CallRef? call;

  /// Feature 017 — chạm bubble call để gọi lại.
  final VoidCallback? onCallBack;

  /// Feature 017 — Rich link preview cho tin text có URL. Non-null →
  /// render [LinkPreviewCard] thay vì plain text. Null khi tin không có
  /// URL hoặc fetcher chưa chạy/lỗi (FE fallback plain text + auto-link).
  final LinkPreview? linkPreview;

  /// Feature 015 — Lịch nhắc hẹn
  final Appointment? appointment;

  /// Feature 015 — Mở hộp thoại chi tiết nhắc hẹn (nơi có sửa / huỷ hẹn)
  final VoidCallback? onViewAppointment;

  /// Khi ChatScreen nhảy tới tin này (kết quả tìm kiếm — feature 018, hoặc
  /// thanh ghim — feature 025) thì bật cờ trong ~2s: **cả hàng** của tin được
  /// phủ dải vàng nhạt để mắt bắt được vị trí ngay.
  final bool isHighlighted;

  /// Feature 012 — User hiện tại (caller). Truyền vào `MessageBubbleContact`
  /// để defense-in-depth: tap "Mở chat" trên card chính mình → snackbar.
  final String myUserId;

  /// Feature 012 — Callback khi user tap "Mở chat" trên contact card.
  /// Parent (chat_screen) push `/chat/<userId>`.
  final ValueChanged<String>? onOpenChat;

  /// "text" | "image" | "video" | "file" | "sticker" | "contact" — switch
  /// widget render trong bubble.
  final String contentType;

  /// Tap vào quote panel → callback parent cuộn về tin gốc (nếu còn trong scope).
  final void Function(String parentMessageId)? onTapQuote;

  /// Mở context menu — truyền **neo bubble** (rect global + ảnh chụp), KHÔNG
  /// phải vị trí cursor. Menu neo theo bubble: căn left nếu peer, căn right
  /// nếu me; trên mobile lớp phủ vẽ lại bubble từ ảnh chụp.
  final void Function(BubbleAnchor anchor)? onLongPressAt;

  /// Tap bubble — dùng cho selection mode.
  final VoidCallback? onTap;

  /// Hover-toolbar callbacks (web/desktop). Mobile dùng context menu để
  /// truy cập cùng action; các callback này có thể null.
  final VoidCallback? onReply;
  final VoidCallback? onForward;
  final ValueChanged<String>? onReactionSelect;

  final VoidCallback? onOpenMedia;

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  static const TextStyle _bubbleTextStyle = TextStyle(
    fontSize: 14.5,
    color: AppColors.textPrimary,
    height: 1.35,
  );

  /// Chữ hiển thị trong bong bóng: bỏ khoảng trắng thừa cuối tin. Vị trí định
  /// dạng vượt độ dài mới được kẹp lại khi vẽ.
  String get _bubbleText => widget.text.trimRight();

  /// Key đặt trực tiếp lên Container của bubble (cái thẻ ôm sát text) để
  /// `findRenderObject()` trả về đúng RenderBox của bubble — không lẫn với
  /// Align/Expanded bao quanh.
  final GlobalKey _bubbleKey = GlobalKey();

  /// Key của nút 👍 nằm TRONG lớp phủ thanh hover — dùng để neo picker 6 emoji
  /// lên trên nút.
  final GlobalKey _overlayLikeKey = GlobalKey();

  /// Key của nút 👍 vẽ THẲNG trong bubble (cụm reaction, hoặc chế độ dự phòng
  /// khi overlay hỏng). Phải là key RIÊNG, không dùng chung với
  /// [_overlayLikeKey]: hai nút sống ở hai cây khác nhau (lớp phủ vs cây
  /// chính), và chỉ cần một nhịp cả hai cùng tồn tại — tin vừa nhận cảm xúc
  /// trong lúc thanh hover đang mở — là Flutter báo "Duplicate GlobalKey", gỡ
  /// nút khỏi lớp phủ và để lại một `MouseRegion` không con → vùng đỏ giữa
  /// khung chat.
  final GlobalKey _inlineLikeKey = GlobalKey();

  /// Nút ❤️ thả nhanh (mobile) — để pháo hoa bắn đúng từ nút.
  final GlobalKey _heartButtonKey = GlobalKey();

  /// Key của phần nội dung (không tính dòng giờ) — nút thả nhanh neo theo đây
  /// khi tin không có khung bubble (ảnh/video/sticker).
  final GlobalKey _contentKey = GlobalKey();

  /// Tin không có khung → neo nút thả nhanh vào đáy nội dung thay vì đáy thẻ.
  /// Gán trong `build`, đọc lại trong overlay builder.
  bool _anchorLikeToContent = false;

  // ─── Hover state (4 vùng độc lập) ────────────────────────────────────────
  // Chia ra để cho phép cursor đi qua các khe trống giữa bubble / toolbar /
  // like / picker mà overlay không vụt biến mất. Toolbar visible khi BẤT KỲ
  // vùng nào đang hover; picker visible khi cursor trên like hoặc trên picker.
  bool _onBubble = false;
  bool _onActions = false;
  bool _onLike = false;
  bool _onPicker = false;

  /// Cụm ảnh: ô ảnh con trỏ vừa đi qua.
  ///
  /// Thanh hover thuộc về CẢ cụm, còn mỗi ô lại là một tin riêng — không nhớ ô
  /// vừa trỏ thì trả lời / chuyển tiếp / "…" đều rơi vào ảnh cuối cụm, dù người
  /// dùng đang nhắm ảnh nào. Quên đi khi thanh hover ẩn (con trỏ rời hẳn cụm).
  AlbumImageCell? _hoveredAlbumCell;

  OverlayEntry? _toolbarEntry;
  OverlayEntry? _pickerEntry;

  /// Key đặt ở gốc lớp phủ thanh hover — để sau khi chèn còn soi được RenderBox
  /// của nó đã layout chưa (xem [_dropToolbarIfNotLaidOut]).
  GlobalKey _toolbarRootKey = GlobalKey();

  /// Số lần đã chèn lại vì entry lọt vào overlay mà không được layout. Chặn
  /// trần để một overlay hỏng hẳn không kéo theo vòng lặp chèn–gỡ mỗi frame.
  int _toolbarReinsertCount = 0;
  static const int _maxToolbarReinserts = 2;

  /// Overlay đã chứng minh là không dùng được: chèn lại mấy lần mà theater vẫn
  /// không layout lớp phủ (xem [_dropToolbarIfNotLaidOut]). Lúc đó thanh hover
  /// không bao giờ hiện, nên bubble tự vẽ nút thả nhanh **trong luồng bố cục**
  /// để người dùng vẫn bày tỏ cảm xúc được — thà một nút còn hơn không gì.
  bool _overlayUnusable = false;

  /// ScrollPosition của list đang chứa bubble, chỉ giữ khi có overlay đang mở.
  ScrollPosition? _syncedScrollPosition;

  /// Đã hẹn cập nhật vị trí overlay ở cuối frame — gộp nhiều lần notify của
  /// một nhịp cuộn thành một lần dựng lại.
  bool _repositionScheduled = false;
  Timer? _hideToolbarTimer;
  Timer? _hidePickerTimer;
  Timer? _showToolbarTimer;

  static const _hideDelay = Duration(milliseconds: 220);

  /// Trễ trước khi hiện toolbar hover. Chỉ đủ dài để rê chuột lướt qua nhiều
  /// bubble không làm toolbar nhấp nháy liên tục — dài hơn thì người dùng
  /// cảm giác giao diện phản hồi chậm.
  static const _showDelay = Duration(milliseconds: 120);

  /// Khe ngang giữa bubble và hàng 3 nút action.
  static const double _toolbarGap = 12;

  /// Hàng 3 nút nhấc lên khỏi mép dưới bubble bấy nhiêu pixel. Neo sát đáy
  /// tuyệt đối trông như nút bị tụt ra khỏi thẻ; nhấc nhẹ để nút nằm ngang
  /// dòng giờ mà vẫn thuộc về thẻ.
  static const double _toolbarBottomLift = 10;

  /// Tin không khung (card nhắc hẹn / danh thiếp / vị trí, ảnh, sticker) nhấc
  /// cao hơn: các thẻ này không có dòng giờ ở đáy để nút bám ngang, lại thường
  /// cao nên nút đặt sát mép dưới trông như rơi ra khỏi thẻ.
  static const double _toolbarBottomLiftNoFrame = 26;

  /// Tỉ lệ phần like button **nằm trong** bubble theo chiều dọc. 0.7 = phần lớn
  /// nút nằm trong bubble, chỉ ló một góc nhỏ xuống dưới — nút dán nửa-nửa ở
  /// đúng góc bubble trông như bị rơi ra khỏi thẻ.
  static const double _likeOverlapY = 0.7;

  /// Tương tự theo chiều ngang, tính từ mép phải bubble. Vượt 1.0 nghĩa là nút
  /// nằm trọn trong bubble và còn thụt vào thêm — ở đây thụt vào ~6px, ngang
  /// với lề phải của nội dung.
  static const double _likeOverlapX = 1.25;

  /// Phần cụm reaction tràn xuống **dưới** mép bubble (kiểu Zalo: badge nằm
  /// vắt qua mép, nửa trong nửa ngoài). Cũng chính là khoảng phải cộng thêm
  /// vào padding đáy để phần tràn không đè lên tin nhắn kế tiếp.
  static const double _reactionsOverflow = kReactionsBarHeight / 2;

  /// Khoảng cách từ cụm reaction tới mép phải bubble.
  static const double _reactionsInset = 6;

  /// Nút ❤️ thả nhanh trên tin tệp/link/sticker (mobile) cố ý to hơn cụm
  /// reaction: đây là đích chạm bằng ngón tay, cỡ 22px của cụm quá nhỏ để
  /// thấy và bấm trúng trên điện thoại.
  static const double _heartButtonSize = 28;
  static const double _heartIconSize = 18;

  /// Nút tim lùi hẳn vào trong mép phải thẻ/ảnh: sát mép quá trông như rơi
  /// ra ngoài tin, và ngón tay dễ chạm hụt ra khoảng trống cạnh bubble.
  static const double _heartInset = 12;

  static const double _avatarSize = 32;
  static const double _avatarGutter = 4;

  /// Bề rộng tối đa của thẻ xem trước liên kết: ảnh og:image tỉ lệ ngang nên
  /// thẻ giãn theo cả bubble rộng sẽ cao lấn hết khung chat.
  static const double _linkPreviewMaxWidth = 280;

  /// Trần tuyệt đối của bubble: khung chat trên màn rất rộng vẫn không để
  /// một dòng chữ dài quá tầm mắt đọc.
  static const double _maxBubbleWidth = 760;
  static const double _minBubbleWidth = 72;

  /// Lề ngang của hàng tin nhắn, áp cho cả hai phía.
  static const double _rowHorizontalPadding = 12;

  /// Phần bề ngang còn lại của hàng mà một bubble được phép chiếm trên giao
  /// diện điện thoại. Tin nhiều chữ kéo hết bề ngang thì nhìn qua không phân
  /// biệt được tin của mình với tin người khác — chừa lại một khoảng ở phía
  /// đối diện để lề lệch tự nói lên ai là người gửi.
  static const double _mobileBubbleWidthRatio = 0.8;

  /// Như [_mobileBubbleWidthRatio] nhưng cho máy tính, tính trên bề ngang
  /// khung chat (không phải cả cửa sổ — còn danh sách hội thoại / panel
  /// Thông tin). Trần cố định cũ (520) chỉ chiếm nửa khung chat trên màn PC
  /// thường, tin dài bị bẻ thành cột hẹp; Zalo PC để bubble chiếm ~3/4 khung.
  static const double _desktopBubbleWidthRatio = 0.6;

  /// Trần bề rộng bubble trên máy tính: Viber desktop cho tin chữ 60% bề
  /// ngang khung tin, khung tin tối đa 1000px → bubble tối đa 600px.
  static const double _desktopMaxBubbleWidth = 600;

  /// Sàn bề rộng cho khung trích dẫn. Trích dẫn bám theo bề rộng nội dung nên
  /// một câu trả lời cực ngắn ("ok") sẽ ép nó co lại chỉ còn dấu "…".
  static const double _minQuoteWidth = 160;

  /// Bo góc bubble như Viber (16). Tin đầu cụm có góc trên phía người gửi
  /// vuông — xem [_bubbleBorderRadius].
  static const double _bubbleRadius = 16;

  /// Đệm trong bong bóng, gọn như Viber.
  static const double _bubblePaddingX = 12;
  static const double _bubblePaddingY = 9;

  /// Ảnh rộng từ chừng này thì chữ xuống dòng theo bề ngang ảnh là vừa đọc.
  /// Hẹp hơn (ảnh dọc), bó chữ theo ảnh sẽ thành một cột dài rất khó đọc.
  static const double _minReadableCaptionWidth = 400;

  /// Cụm ảnh (album) không nhận cảm xúc ở tầng cụm — mỗi ô lưới tự lo phần
  /// đó — nhưng vẫn cần hàng nút trả lời / chuyển tiếp, nên toolbar không
  /// phụ thuộc vào [MessageBubble.onReactionSelect].
  bool get _canShow =>
      !widget.selectionMode &&
      widget.status == MessageStatus.sent &&
      widget.onReply != null;

  bool get _canReact => widget.onReactionSelect != null;

  /// Kiểu Viber trên máy tính: không có thanh nút nổi khi rê chuột — ♡/↪
  /// thường trực cạnh tin, nút Trả lời thế chỗ hàng giờ, còn lại ở menu chuột
  /// phải. Album vẫn giữ thanh nút vì mỗi ô ảnh có thao tác riêng.
  bool get _viberHoverMode => _sideHeartShown && widget.albumCells == null;

  bool get _toolbarVisible =>
      _canShow &&
      !_viberHoverMode &&
      (_onBubble || _onActions || _onLike || _onPicker);

  /// Chuột đang nằm trên tin (chế độ Viber) → hàng giờ đổi thành nút Trả lời.
  bool _replySlotHovered = false;

  void _onBubbleHoverChanged(bool hovered) {
    _setHover(() => _onBubble = hovered);
    if (!_viberHoverMode || _replySlotHovered == hovered || !mounted) return;
    setState(() => _replySlotHovered = hovered);
  }

  bool get _pickerVisible => _canShow && _canReact && (_onLike || _onPicker);

  Rect? _bubbleRect() =>
      finiteGlobalRectOf(_bubbleKey.currentContext?.findRenderObject());

  /// Khung nhìn của danh sách tin đang chứa bubble. Thanh hover nằm ở root
  /// overlay — phủ cả màn hình — nên phải tự cắt theo khung này, nếu không tin
  /// nằm sát mép (bị khung soạn tin / header che dở) sẽ bày nút đè lên đó.
  Rect? _listViewportRect() => finiteGlobalRectOf(
    Scrollable.maybeOf(context)?.context.findRenderObject(),
  );

  /// Lời nhắn xuống dòng theo bề ngang ảnh phía trên; để tự do thì câu dài kéo
  /// khung rộng hơn ảnh và ảnh trông như bị thu nhỏ lại.
  ///
  /// Riêng ảnh hẹp thì ngược lại, kiểu Zalo: chữ được trải rộng, ảnh nằm giữa
  /// khung (xem `frameCaptionedMedia` trong [build]).
  double _captionMaxWidthUnderMedia() {
    final attachment = widget.attachment!;
    final mediaWidth = singleMediaBoxSize(
      aspectRatio: attachment.aspectRatio ?? 1,
      naturalWidth: attachment.width,
    ).width;
    return mediaWidth < _minReadableCaptionWidth
        ? kSingleMediaMaxWidth
        : mediaWidth;
  }

  /// Trần chiều rộng bubble: một tỉ lệ bề ngang còn lại của hàng (khung chat
  /// trừ lề + avatar) để luôn chừa lề ở phía đối diện, chặn trên bởi
  /// [_maxBubbleWidth].
  double _maxBubbleWidthFor(
    BuildContext context, {
    required double availableWidth,
    required bool hasAvatarGutter,
  }) {
    // Cha không giới hạn bề ngang → lấy bề ngang màn làm khung chat.
    final chatWidth = availableWidth.isFinite
        ? availableWidth
        : MediaQuery.sizeOf(context).width;
    final rowWidth =
        chatWidth -
        2 * _rowHorizontalPadding -
        (hasAvatarGutter ? _avatarSize + _avatarGutter : 0);
    // Chưa có kích thước thật (size zero trong một số widget test) → giữ trần
    // cố định thay vì bóp bubble xuống gần 0.
    if (rowWidth <= _minBubbleWidth) return _maxBubbleWidth;
    final isMobile = usesMobileUi(context);
    final ratio = isMobile ? _mobileBubbleWidthRatio : _desktopBubbleWidthRatio;
    final cap = isMobile ? _maxBubbleWidth : _desktopMaxBubbleWidth;
    return math.min(rowWidth * ratio, cap);
  }

  /// Kiểu Viber: tin đầu cụm có góc trên phía người gửi vuông (trên-phải với
  /// tin của mình, trên-trái với tin người khác) thay cho đuôi bong bóng; các
  /// tin sau trong cụm bo đủ 4 góc.
  BorderRadius _bubbleBorderRadius() {
    const round = Radius.circular(_bubbleRadius);
    if (!widget.isClusterHead) return const BorderRadius.all(round);
    return BorderRadius.only(
      topLeft: widget.isMe ? round : Radius.zero,
      topRight: widget.isMe ? Radius.zero : round,
      bottomLeft: round,
      bottomRight: round,
    );
  }

  /// Góc trên của ảnh dán sát mép bong bóng — theo đúng góc bong bóng, kể cả
  /// góc vuông của tin đầu cụm; nhỏ hơn 1px để không đè lên viền.
  BorderRadius _captionedMediaTopRadius() {
    final bubble = _bubbleBorderRadius();
    Radius inner(Radius outer) => outer == Radius.zero
        ? Radius.zero
        : const Radius.circular(_bubbleRadius - 1);
    return BorderRadius.only(
      topLeft: inner(bubble.topLeft),
      topRight: inner(bubble.topRight),
    );
  }

  /// ✓ đã gửi, ✓✓ đã xem, đồng hồ khi đang gửi — đặt ngay sau giờ.
  Widget _buildDeliveryTick({
    required bool onSolid,
    required Color mutedColor,
  }) {
    final IconData icon;
    Color color = mutedColor;
    if (widget.status == MessageStatus.sending) {
      icon = AppIcons.sendingClock;
    } else if (widget.isSeen) {
      icon = AppIcons.seenTicks;
      color = onSolid ? AppColors.seenTicksOnSolid : AppColors.brandBlue;
    } else {
      icon = AppIcons.sentTick;
    }
    return Icon(icon, size: 13, color: color);
  }

  /// Vùng để dán nút thả nhanh: đáy **nội dung** với tin không khung (ảnh),
  /// đáy thẻ với bubble thường. Fallback về rect thẻ nếu chưa layout xong.
  Rect _likeAnchorRect(Rect bubbleRect) {
    if (!_anchorLikeToContent) return bubbleRect;
    return finiteGlobalRectOf(_contentKey.currentContext?.findRenderObject()) ??
        bubbleRect;
  }

  /// Rect + ảnh chụp bubble để lớp phủ tương tác vẽ lại bubble nổi trên nền mờ.
  ///
  /// `toImageSync` trả ảnh ngay trong frame hiện tại (không await) nên gọi
  /// được thẳng trong handler long-press mà không nhấp nháy. Ảnh chụp ở
  /// devicePixelRatio để nét trên màn hình HiDPI.
  BubbleAnchor? _captureBubbleAnchor({Offset? pointer}) =>
      captureBubbleAnchor(context, _bubbleKey, pointer: pointer);

  /// Mở menu tin nhắn tại vị trí con trỏ / ngón tay. Dùng chung cho long-press,
  /// chuột phải trên bubble và chuột phải rơi vào vùng bôi đen chữ.
  void _openMessageMenuAt(Offset pointer) {
    // Cụm ảnh: điểm bấm rơi vào ô nào thì menu thuộc về ảnh đó. Từng ô cũng tự
    // bắt chuột phải / nhấn giữ, nhưng thao tác trúng khe hở giữa các ô hoặc lề
    // của cụm sẽ rơi xuống đây — không tra lại theo toạ độ thì cả cụm âm thầm
    // dùng ảnh cuối làm đại diện.
    final cell = _albumCellNearest(pointer);
    if (cell != null) {
      _openAlbumCellMenu(cell, pointer: pointer);
      return;
    }

    final openMenu = widget.onLongPressAt;
    if (openMenu == null) return;
    final anchor = _captureBubbleAnchor(pointer: pointer);
    if (anchor != null) openMenu(anchor);
  }

  /// Ô ảnh **gần [pointer] nhất**; null khi tin không phải cụm ảnh, hoặc chưa
  /// ô nào layout xong (lúc đó lùi về ô vừa được rê chuột).
  ///
  /// Ô chứa điểm bấm luôn thắng vì khoảng cách bằng 0. Chọn theo khoảng cách
  /// thay vì chỉ "ô chứa điểm" để thao tác trúng khe 2px giữa các ô hay lề cụm
  /// vẫn nhắm đúng ảnh người dùng đang chỉ vào — thay vì lặng lẽ rơi vào ảnh
  /// cuối cụm.
  AlbumImageCell? _albumCellNearest(Offset pointer) {
    final cells = widget.albumCells;
    if (cells == null || cells.isEmpty) return null;

    AlbumImageCell? nearest;
    var nearestDistance = double.infinity;
    for (final cell in cells) {
      if (cell.onLongPressAt == null || cell.cellKey == null) continue;
      final rect = finiteGlobalRectOf(
        cell.cellKey!.currentContext?.findRenderObject(),
      );
      if (rect == null) continue;
      final distance = _distanceFromRect(rect, pointer);
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearest = cell;
      }
    }
    return nearest ?? _hoveredAlbumCell;
  }

  /// Mở menu tương tác của một ô ảnh, neo vào chính ô đó. [pointer] null khi
  /// menu mở từ nút "…" — lúc đó menu neo theo ô thay vì theo con trỏ.
  void _openAlbumCellMenu(AlbumImageCell cell, {Offset? pointer}) {
    final openCellMenu = cell.onLongPressAt;
    if (openCellMenu == null) return;
    final cellKey = cell.cellKey;
    final anchor = cellKey == null
        ? _captureBubbleAnchor(pointer: pointer)
        : captureBubbleAnchor(context, cellKey, pointer: pointer);
    if (anchor != null) openCellMenu(anchor);
  }

  /// Single entry-point cho mọi thay đổi cờ hover — đảm bảo show/hide của
  /// toolbar & picker luôn synced với state, không bị race giữa các vùng hover.
  ///
  /// Hàm này chèn/xoá OverlayEntry nên **chỉ được gọi từ [SafeHoverRegion]**,
  /// không gắn trực tiếp vào `MouseRegion.onEnter/onExit`: đổi cây widget ngay
  /// trong pha device-update của `MouseTracker` là đường dẫn tới assertion
  /// `mouse_tracker.dart:199` (xem tài liệu của [SafeHoverRegion]).
  void _setHover(VoidCallback mutate) {
    if (!mounted) return;
    mutate();
    // Chế độ dự phòng vẽ nút ngay trong bubble nên phải dựng lại theo hover;
    // đường bình thường thì không, overlay tự lo phần hiện/ẩn.
    if (_overlayUnusable) setState(() {});
    _hideToolbarTimer?.cancel();
    _hidePickerTimer?.cancel();
    _showToolbarTimer?.cancel(); // Hủy mọi timer cũ tránh trùng lặp

    if (_toolbarVisible) {
      if (_toolbarEntry != null) {
        // Nếu đã hiển thị rồi thì cập nhật ngay lập tức (không trễ)
        _showToolbar();
      } else {
        // Trì hoãn ngắn trước khi hiện thanh công cụ khi di chuột vào tin nhắn
        _showToolbarTimer = Timer(_showDelay, () {
          if (mounted && _toolbarVisible) {
            _showToolbar();
          }
        });
      }
    } else if (_toolbarEntry != null) {
      _hideToolbarTimer = Timer(_hideDelay, _hideToolbarNow);
    }

    if (_pickerVisible) {
      _showPicker();
    } else if (_pickerEntry != null) {
      _hidePickerTimer = Timer(_hideDelay, _hidePickerNow);
    }
  }

  void _showToolbar() {
    if (!mounted || !_canShow) return;
    // Overlay đã chứng minh là không dùng được → bubble tự vẽ nút thả nhanh
    // trong luồng bố cục. Chèn thêm lớp phủ lúc này chỉ tạo bản sao thứ hai
    // của nút 👍 (xem [_inlineLikeKey]).
    if (_overlayUnusable) return;
    if (_toolbarEntry != null) {
      _toolbarEntry!.markNeedsBuild();
      return;
    }
    // maybeOf: `Overlay.of` NÉM khi không tìm thấy overlay. Đây là code chạy từ
    // callback hover, mà một ngoại lệ trên đường đó làm chết toàn bộ xử lý
    // chuột (xem [SafeHoverRegion]) — thà không hiện toolbar còn hơn.
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null || overlay.context.findRenderObject() == null) return;

    // Key mới cho mỗi lần chèn: entry cũ có thể chưa kịp rời cây widget, dùng
    // lại key sẽ thành "duplicate GlobalKey".
    _toolbarRootKey = GlobalKey();
    _toolbarEntry = OverlayEntry(
      builder: (ctx) {
        // Đo lại overlay + bubble ở **mỗi** lần build: list cuộn thì bubble
        // trôi, toạ độ chốt lúc insert sẽ để overlay đứng lại giữa màn hình.
        final overlayRect = finiteGlobalRectOf(
          overlay.context.findRenderObject(),
        );
        final rect = _bubbleRect();
        if (overlayRect == null || rect == null) {
          return const HitTestSafeOverlayRoot(child: SizedBox.shrink());
        }
        final overlayOrigin = overlayRect.topLeft;
        final overlaySize = overlayRect.size;
        final local = rect.shift(-overlayOrigin);
        // Hàng 3 nút bám thẻ (neo mép dưới), riêng nút thả nhanh bám nội dung
        // để dán được lên góc ảnh.
        final likeLocal = _likeAnchorRect(rect).shift(-overlayOrigin);
        final isMe = widget.isMe;

        // Neo hàng nút vào đáy bubble: mắt luôn tìm nút ở ngang dòng giờ,
        // không phải rà theo chiều cao thẻ — tin dài mấy chục dòng thì canh
        // giữa đẩy nút lên tận đâu.
        final bottomLift = _anchorLikeToContent
            ? _toolbarBottomLiftNoFrame
            : _toolbarBottomLift;
        final actionTop = local.bottom - HoverActionRow.height - bottomLift;
        final likeTop = likeLocal.bottom - HoverLikeButton.size * _likeOverlapY;
        final likeInset = HoverLikeButton.size * _likeOverlapX;
        // Chỉ cắt theo chiều dọc: bề ngang hàng nút đã tự canh theo bubble, còn
        // danh sách có thể hẹp hơn vùng chat (cột giới hạn bề rộng).
        final viewport = _listViewportRect()?.shift(-overlayOrigin);
        final visibleBand = viewport == null
            ? Offset.zero & overlaySize
            : Rect.fromLTRB(
                0,
                viewport.top,
                overlaySize.width,
                viewport.bottom,
              );

        return HitTestSafeOverlayRoot(
          key: _toolbarRootKey,
          // ClipRect cắt cả hit test, nên phần nút bị giấu cũng không bắt chuột
          // thay cho khung soạn tin bên dưới.
          child: ClipRect(
            clipper: _FixedRectClipper(visibleBand),
            child: SizedBox.expand(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // ── Hàng 3 nút action ──
                  // Nhường chỗ khi picker đang mở: picker neo trên nút 👍 ở mép
                  // dưới bubble và rộng ~232px, nên với bubble một dòng nó phủ
                  // đúng dải giữa thẻ — chỗ hàng nút này đứng — thành hai cụm
                  // icon lồng vào nhau. Bám `_pickerEntry` chứ không phải
                  // `_pickerVisible` để lúc cursor rời nút 👍 sang picker (cờ
                  // hover tắt/bật lệch nhau một frame) hàng nút không loé lên.
                  if (_pickerEntry == null)
                    Positioned(
                      left: isMe ? null : local.right + _toolbarGap,
                      right: isMe
                          ? overlaySize.width - local.left + _toolbarGap
                          : null,
                      top: actionTop,
                      child: SafeHoverRegion(
                        onHoverChanged: (hovered) =>
                            _setHover(() => _onActions = hovered),
                        child: HoverActionRow(
                          // Ba nút dưới đây thuộc về CẢ cụm ảnh, nên với album
                          // chúng phải nhắm ô con trỏ vừa đi qua — `_hoveredCell`
                          // đọc TRƯỚC `_dismissAll()` vì hàm đó xoá ô đang nhớ.
                          onReply: () {
                            final cell = _hoveredAlbumCell;
                            _dismissAll();
                            (cell?.onReply ?? widget.onReply)?.call();
                          },
                          onForward: widget.onForward == null
                              ? null
                              : () {
                                  final cell = _hoveredAlbumCell;
                                  _dismissAll();
                                  (cell?.onForward ?? widget.onForward)?.call();
                                },
                          onMore: () {
                            final cell = _hoveredAlbumCell;
                            _dismissAll();
                            if (cell != null) {
                              _openAlbumCellMenu(cell);
                              return;
                            }
                            final anchor = _captureBubbleAnchor();
                            if (anchor != null) {
                              widget.onLongPressAt?.call(anchor);
                            }
                          },
                        ),
                      ),
                    ),
                  // ── Like dán góc dưới-phải bubble ──
                  // Luôn ở mép PHẢI, kể cả tin của mình: đó cũng là chỗ cụm
                  // reaction xuất hiện sau khi thả, nên nút không "nhảy" từ trái
                  // sang phải khi tin có reaction đầu tiên.
                  // Tin đã có reaction thì nút 👍 thường trực trong cụm reaction
                  // đã đảm nhiệm vai trò này — render thêm ở đây sẽ chồng lên nó.
                  // Kiểu Viber: ♡ đã thường trực cạnh tin (_withViberSideActions)
                  // thì lớp phủ hover không vẽ thêm nút thích.
                  if (!_sideHeartShown &&
                      widget.reactionEmojis.isEmpty &&
                      _canReact)
                    Positioned(
                      left: likeLocal.right - likeInset,
                      top: likeTop,
                      child: SafeHoverRegion(
                        onHoverChanged: (hovered) =>
                            _setHover(() => _onLike = hovered),
                        child: KeyedSubtree(
                          key: _overlayLikeKey,
                          child: HoverLikeButton(
                            onTap: () => _selectReaction(kQuickReactionEmoji),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_toolbarEntry!);
    _attachScrollSync();
    // Callback này đăng ký TRƯỚC callback cập nhật của `MouseTracker` (cái đó
    // chỉ sinh ra trong lúc dựng frame) nên chạy trước nó — kịp gỡ entry hỏng
    // ra khỏi overlay trước khi bị hit test.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _dropToolbarIfNotLaidOut(),
    );
  }

  /// Gỡ lớp phủ thanh hover nếu nó đã dựng xong mà overlay **chưa hề layout**
  /// nó, rồi chèn lại ở frame sau.
  ///
  /// Vì sao cần: entry chèn tay thỉnh thoảng lọt vào overlay ở trạng thái chưa
  /// layout (quan sát được trên macOS debug). Để nguyên thì hit test của
  /// `MouseTracker` ở cuối frame gặp một RenderBox không có size — bản debug
  /// ném "Cannot hit test a render box that has never been laid out" **ngay
  /// trong pha device-update** nên chết luôn chuột (xem `MouseTrackerWatchdog`),
  /// bản release thì nổ ở `_size!`. Gỡ ra là hit test không còn thấy nó nữa.
  void _dropToolbarIfNotLaidOut() {
    final entry = _toolbarEntry;
    if (!mounted || entry == null) return;
    final root = _toolbarRootKey.currentContext?.findRenderObject();
    // Chưa dựng (currentContext null) thì cũng chưa có gì trong overlay để hit
    // test — không phải ca hỏng.
    if (root is! RenderBox || root.hasSize) {
      _toolbarReinsertCount = 0;
      return;
    }

    assert(() {
      debugPrint(
        '[hover-toolbar] lớp phủ chưa được layout — gỡ ra chèn lại '
        '(lần ${_toolbarReinsertCount + 1})',
      );
      return true;
    }());
    entry.remove();
    _toolbarEntry = null;
    if (_toolbarReinsertCount >= _maxToolbarReinserts) {
      if (!_overlayUnusable) setState(() => _overlayUnusable = true);
      return;
    }
    _toolbarReinsertCount++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _toolbarVisible) _showToolbar();
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  void _showPicker() {
    if (!mounted || !_canShow) return;
    if (_pickerEntry != null) {
      _pickerEntry!.markNeedsBuild();
      return;
    }
    // Picker neo theo like button — like nằm trong toolbar overlay nên có
    // thể vừa được insert chưa kịp layout. Defer 1 frame để chắc chắn
    // `_overlayLikeKey.currentContext` có RenderBox với size.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pickerVisible || _pickerEntry != null) return;
      _insertPickerEntry();
    });
  }

  /// Chỗ đặt picker, tính từ nút 👍 đang hiện. Null khi nút chưa layout xong
  /// hoặc overlay biến mất — caller bỏ qua frame đó.
  ({double left, double bottom, double maxWidth})? _pickerGeometry(
    OverlayState overlay,
  ) {
    final overlayRect = finiteGlobalRectOf(overlay.context.findRenderObject());
    // Tin đã có cảm xúc thì nút 👍 nằm trong cụm reaction (cây chính); chưa có
    // thì nút nằm trong lớp phủ. Đọc cái nào đang thật sự trên màn hình.
    final likeRect = _likeButtonRect();
    if (overlayRect == null || likeRect == null) return null;

    final likeLocal = likeRect.shift(-overlayRect.topLeft);
    final overlaySize = overlayRect.size;

    // 6 emoji × 36 + padding ≈ 232. Picker tự intrinsic, hằng số này chỉ
    // dùng để clamp vị trí khi like sát mép viewport.
    const pickerWidthEstimate = 232.0;
    const edgePad = 8.0;
    // Khe dọc giữa picker và nút 👍 — chỉ đủ để hai khối không dính liền.
    // Rộng hơn thì picker trông như đang lơ lửng, không thuộc về nút nào.
    const pickerGap = 2.0;

    // Zalo-style: picker căn giữa theo nút 👍 chứ không dính một mép theo
    // phía tin nhắn. Chỉ khi căn giữa làm picker tràn mép viewport thì clamp
    // bên dưới mới trượt nó vào trong.
    final rawLeft = likeLocal.center.dx - pickerWidthEstimate / 2;
    final maxLeft = overlaySize.width - pickerWidthEstimate - edgePad;
    return (
      left: rawLeft.clamp(edgePad, maxLeft < edgePad ? edgePad : maxLeft),
      // Anchor mép dưới picker cách top của like 1 khe nhỏ — dùng `bottom` để
      // Flutter tự tính chiều cao theo intrinsic picker, không phụ thuộc hằng
      // số tiềm tàng sai khi đổi font scale.
      bottom: overlaySize.height - likeLocal.top + pickerGap,
      maxWidth: overlaySize.width - 2 * edgePad,
    );
  }

  void _insertPickerEntry() {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null || _pickerGeometry(overlay) == null) return;

    _pickerEntry = OverlayEntry(
      builder: (ctx) {
        // Tính lại mỗi build — nút 👍 trôi theo bubble khi list cuộn.
        final geometry = _pickerGeometry(overlay);
        if (geometry == null) {
          return const HitTestSafeOverlayRoot(child: SizedBox.shrink());
        }
        return Positioned(
          left: geometry.left,
          bottom: geometry.bottom,
          child: HitTestSafeOverlayRoot(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: geometry.maxWidth),
              child: SafeHoverRegion(
                onHoverChanged: (hovered) =>
                    _setHover(() => _onPicker = hovered),
                child: ReactionPicker(
                  selectedEmoji: widget.mySelectedEmoji,
                  onSelect: _selectReaction,
                ),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_pickerEntry!);
    // Toolbar phải vẽ lại để giấu hàng 3 nút — nó không tự biết picker vừa mở.
    _toolbarEntry?.markNeedsBuild();
  }

  /// Bám vị trí cuộn của list đang chứa bubble: mỗi nhịp cuộn, overlay phải vẽ
  /// lại để đi theo thẻ. Thiếu bước này thì hàng 3 nút và nút 👍 đứng nguyên
  /// toạ độ cũ trong lúc tin nhắn trôi qua — nút dính sang tin khác.
  ///
  /// Dùng chung cho mọi lý do "lớp phủ phải dựng lại ở frame sau", kể cả khi
  /// nội dung tin đổi chứ không chỉ khi cuộn.
  void _attachScrollSync() {
    final position = Scrollable.maybeOf(context)?.position;
    if (identical(position, _syncedScrollPosition)) return;
    _detachScrollSync();
    position?.addListener(_rebuildOverlaysAfterFrame);
    _syncedScrollPosition = position;
  }

  void _detachScrollSync() {
    _syncedScrollPosition?.removeListener(_rebuildOverlaysAfterFrame);
    _syncedScrollPosition = null;
  }

  void _rebuildOverlaysAfterFrame() {
    if (_toolbarEntry == null && _pickerEntry == null) return;
    if (_repositionScheduled) return;
    _repositionScheduled = true;
    // Phải đợi hết frame rồi mới đánh dấu dựng lại: builder đọc toạ độ bubble
    // qua `localToGlobal`, mà trong pha build của frame đang chạy render object
    // vẫn giữ vị trí CŨ (layout chưa tới lượt). Đo sau layout thì overlay bám
    // đúng chỗ — trong lúc cuộn nó chậm một nhịp, dừng tay là khớp.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _repositionScheduled = false;
      _toolbarEntry?.markNeedsBuild();
      _pickerEntry?.markNeedsBuild();
    });
    // Frame kế tiếp không tự đến khi cuộn bằng con lăn (mỗi nấc là một frame
    // rời rạc) — yêu cầu tường minh, nếu không markNeedsBuild nằm chờ vô hạn.
    SchedulerBinding.instance.scheduleFrame();
  }

  void _hideToolbarNow() {
    _toolbarEntry?.remove();
    _toolbarEntry = null;
    _toolbarReinsertCount = 0;
    // Thanh hover ẩn = con trỏ đã rời hẳn cụm; ô ảnh nhớ được cũng hết hạn.
    _hoveredAlbumCell = null;
    if (_pickerEntry == null) _detachScrollSync();
  }

  void _hidePickerNow() {
    _pickerEntry?.remove();
    _pickerEntry = null;
    // Picker đóng → hàng 3 nút được trả lại chỗ.
    _toolbarEntry?.markNeedsBuild();
    if (_toolbarEntry == null) _detachScrollSync();
  }

  /// Rect screen-global của nút 👍 đang hiện. Tin đã có cảm xúc thì nút nằm
  /// trong cụm reaction (cây chính); chưa có thì nằm trong lớp phủ.
  Rect? _likeButtonRect() =>
      finiteGlobalRectOf(_inlineLikeKey.currentContext?.findRenderObject()) ??
      finiteGlobalRectOf(_overlayLikeKey.currentContext?.findRenderObject());

  /// Mọi đường thả cảm xúc trên bubble đổ về đây. Pháo hoa bắn từ [origin]
  /// (mặc định nút 👍 — cũng là chỗ cụm reaction hiện ra). Đo rect TRƯỚC
  /// [_dismissAll] vì nút 👍 lớp phủ rời cây ngay khi lớp phủ đóng.
  void _selectReaction(String emoji, {Rect? origin}) {
    celebrateReactionIfAdded(
      context,
      pickedEmoji: emoji,
      currentEmoji: widget.mySelectedEmoji,
      origin: origin ?? _likeButtonRect(),
    );
    _dismissAll();
    widget.onReactionSelect?.call(emoji);
  }

  /// Dùng khi user vừa chọn 1 action / emoji — ẩn ngay tất cả, không chờ
  /// timer, để UX phản hồi tức thì.
  void _dismissAll() {
    _showToolbarTimer?.cancel();
    _hideToolbarTimer?.cancel();
    _hidePickerTimer?.cancel();
    _onBubble = false;
    _onActions = false;
    _onLike = false;
    _onPicker = false;
    _hoveredAlbumCell = null;
    _hidePickerNow();
    _hideToolbarNow();
  }

  @override
  void didUpdateWidget(covariant MessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_canShow) {
      _dismissAll();
      return;
    }
    if (oldWidget.mySelectedEmoji != widget.mySelectedEmoji) {
      _pickerEntry?.markNeedsBuild();
    }
    // Có/mất cảm xúc là lúc nút 👍 đổi nhà giữa lớp phủ và cụm reaction. Lớp
    // phủ không tự biết — không dựng lại thì nó giữ một nút thừa, và picker
    // neo nhầm vào nút đã rời màn hình.
    // Hẹn tới cuối frame: `didUpdateWidget` chạy TRONG pha build, mà đánh dấu
    // một OverlayEntry cần dựng lại ở đó là ngoại lệ "markNeedsBuild() called
    // during build".
    if (oldWidget.reactionEmojis.isEmpty != widget.reactionEmojis.isEmpty) {
      _rebuildOverlaysAfterFrame();
    }
  }

  @override
  void dispose() {
    _showToolbarTimer?.cancel();
    _hideToolbarTimer?.cancel();
    _hidePickerTimer?.cancel();
    _detachScrollSync();
    _pickerEntry?.remove();
    _toolbarEntry?.remove();
    _pickerEntry = null;
    _toolbarEntry = null;
    super.dispose();
  }

  // Trần bubble tính theo bề ngang khung chat thật, không theo cả cửa sổ: trên
  // máy tính khung chat chỉ là một phần cửa sổ.
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildMessage(context, availableWidth: constraints.maxWidth),
  );

  /// Kiểu Viber desktop: nút ♡ tròn **luôn hiện** cạnh mỗi tin (bên trái tin
  /// của mình, bên phải tin người khác), không phải chờ rê chuột. Tin đã có
  /// cảm xúc thì cụm cảm xúc đảm nhiệm, không vẽ thêm.
  /// Lần dựng gần nhất có vẽ ♡ thường trực cạnh tin không — lớp phủ hover
  /// đọc cờ này để khỏi vẽ trùng nút thích.
  bool _sideHeartShown = false;

  bool _showViberSideActions(bool isMobileLayout, bool isAttachment) =>
      !isMobileLayout &&
      !widget.selectionMode &&
      !widget.isRecalled &&
      widget.contentType != 'system' &&
      widget.reactionEmojis.isEmpty &&
      _canReact;

  Widget _withViberSideActions(Widget bubble, bool isAttachment) {
    // Rê lên ♡ mở bảng chọn cảm xúc (như Viber); bấm thẳng là thả tim. Key
    // `_inlineLikeKey` để bảng neo đúng nút này — cụm cảm xúc (nơi key này
    // cũng được dùng) chỉ hiện khi tin đã có cảm xúc, lúc đó ♡ này không vẽ.
    final heart = SafeHoverRegion(
      onHoverChanged: (hovered) => _setHover(() => _onLike = hovered),
      child: KeyedSubtree(
        key: _inlineLikeKey,
        child: _ViberSideButton(
          icon: AppIcons.react,
          tooltip: AppLocalizations.of(context)!.addReaction,
          onTap: () => _selectReaction(kQuickReactionEmoji),
        ),
      ),
    );
    // Viber chỉ có nút ↪ cạnh ảnh / video / tệp.
    final forward = isAttachment && widget.onForward != null
        ? _ViberSideButton(
            icon: AppIcons.forward,
            tooltip: AppLocalizations.of(context)!.forwardShort,
            onTap: widget.onForward!,
          )
        : null;
    const gap = SizedBox(width: 6);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: widget.isMe
          ? [
              ?forward,
              if (forward != null) gap,
              heart,
              gap,
              Flexible(child: bubble),
            ]
          : [
              Flexible(child: bubble),
              gap,
              heart,
              if (forward != null) gap,
              ?forward,
            ],
    );
  }

  /// Nút ❤️ thả nhanh (mobile) trên tin tệp/link/ảnh chưa ai thả.
  Widget _buildQuickHeartButton() => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: () => _selectReaction(
        '❤️',
        origin: finiteGlobalRectOf(
          _heartButtonKey.currentContext?.findRenderObject(),
        ),
      ),
      child: Container(
        key: _heartButtonKey,
        width: _heartButtonSize,
        height: _heartButtonSize,
        decoration: const BoxDecoration(
          color: AppColors.paneBg,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Color(0x26000000),
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
          border: Border.fromBorderSide(
            BorderSide(color: AppColors.divider, width: 1),
          ),
        ),
        alignment: Alignment.center,
        // Nét viền đơn sắc, KHÔNG tô đỏ: nút này là "mời thả tim", chưa phải
        // biểu cảm đã thả. Tô màu sẽ đọc nhầm thành mình đã thả rồi. Cùng ngôn
        // ngữ với nút 👍 nét viền trong cụm reaction — khi thả xong, tim mới
        // hiện màu trong badge.
        child: const Icon(
          Icons.favorite_border_rounded,
          size: _heartIconSize,
          color: AppColors.textSecondary,
        ),
      ),
    ),
  );

  Widget _buildMessage(BuildContext context, {required double availableWidth}) {
    // Feature 005/007 — Tin chỉ chứa emoji (1 hoặc nhiều, KHÔNG có chữ/số)
    // → render to NHƯNG vẫn nằm trong khung bubble như tin chữ, giống Zalo:
    // icon trần trên nền khung chat trông như rơi ra ngoài tin. Detect
    // "emoji-only" qua
    // regex Unicode: text trim không chứa Letter/Number → coi như không có
    // chữ/số tiếng nào. Loại trừ recall/reply/forward — các trạng thái này
    // cần khung bubble để hiện label/quote/placeholder.
    final trimmed = widget.text.trim();
    // Feature 008/009 — Tin có attachment. Ảnh/video render preview lớn → bỏ
    // khung bubble; file generic vẫn nằm trong bubble (card có icon + size).
    final hasAttachment = widget.attachment != null && !widget.isRecalled;
    // Ảnh/tệp kèm lời nhắn (caption). Có caption thì ảnh/video phải nằm TRONG
    // khung bubble — chữ trần dán dưới ảnh không có nền trông như rơi ra ngoài
    // tin.
    final hasCaption = hasAttachment && trimmed.isNotEmpty;
    final isMediaAttachment =
        hasAttachment &&
        !hasCaption &&
        (widget.contentType == 'image' || widget.contentType == 'video');
    // Kiểu Zalo: ảnh/video có lời nhắn dán sát mép khung, chỉ chữ mới có lề.
    final isCaptionedMedia =
        hasCaption &&
        (widget.contentType == 'image' || widget.contentType == 'video');
    // Album ảnh: lưới tự bo góc nên cũng thuộc nhóm "không khung" như ảnh đơn.
    final isAlbum = widget.albumCells?.isNotEmpty ?? false;
    // Feature 011 — Tin sticker: render `MessageBubbleSticker` (cap 120), không
    // khung bubble. Áp dụng cả khi sticker đã bị hard-delete (placeholder
    // vẫn ko cần khung — UX đồng nhất).
    final isStickerMessage =
        widget.contentType == 'sticker' && !widget.isRecalled;
    final isAppointmentMessage =
        widget.contentType == 'appointment' && !widget.isRecalled;
    final isContactCard =
        widget.contact != null &&
        widget.contentType == 'contact' &&
        !widget.isRecalled;
    final isLocationCard =
        widget.location != null &&
        widget.contentType == 'location' &&
        !widget.isRecalled;
    final isEmojiOnly =
        !hasAttachment &&
        !isStickerMessage &&
        !isAppointmentMessage &&
        !widget.isRecalled &&
        widget.replyTo == null &&
        !widget.isForwarded &&
        isEmojiOnlyText(trimmed);
    // Single emoji thuộc preset 6 emoji → render bằng Fluent UI Emoji 3D image
    // (đẹp nhất). Các emoji khác (vd 🐢) hoặc chuỗi nhiều emoji → render Text
    // to với fontFamilyFallback emoji color.
    final useFluentImage = isEmojiOnly && kReactionEmojis.contains(trimmed);
    // Feature 017 — thẻ xem trước liên kết. Tin CHỈ gồm đúng URL đó thì thẻ
    // thay luôn cho dòng chữ (thẻ tự in URL). Tin còn chữ khác thì phải giữ
    // nguyên nội dung và đặt thẻ bên dưới — để thẻ thay cả tin là nuốt mất
    // toàn bộ phần chữ người gửi viết quanh link.
    final hasLinkPreview =
        widget.linkPreview != null &&
        widget.contentType == 'text' &&
        !widget.isRecalled;
    final isLinkOnlyMessage =
        hasLinkPreview && trimmed == widget.linkPreview!.url;
    final showLinkPreviewBelowText = hasLinkPreview && !isLinkOnlyMessage;
    // Cosmetic: media attachment (ảnh/video), sticker, thẻ đều bỏ khung — nội
    // dung tự có nền/bo góc riêng. Emoji-only KHÔNG nằm trong nhóm này: icon
    // vẫn được bọc bubble như tin chữ.
    final noBubble =
        isMediaAttachment ||
        isAlbum ||
        isStickerMessage ||
        isAppointmentMessage ||
        isContactCard ||
        isLocationCard;

    // Kiểu Viber: tin chữ của mình nền màu thương hiệu đặc, chữ trắng. Chỉ áp
    // cho tin chữ thuần — thẻ tệp, bình chọn, xem trước liên kết vẽ nội dung
    // cho nền sáng nên vẫn giữ bong bóng nhạt.
    final useSolidBubble =
        widget.isMe &&
        !noBubble &&
        !widget.isRecalled &&
        !hasAttachment &&
        !hasLinkPreview &&
        widget.contentType == 'text';
    final bodyTextStyle = useSolidBubble
        ? _bubbleTextStyle.copyWith(color: AppColors.onBubbleMeSolid)
        : _bubbleTextStyle;
    final mutedOnBubble = useSolidBubble
        ? AppColors.onBubbleMeSolidMuted
        : AppColors.textSecondary;

    // Nhắc hẹn là sự kiện chung của cuộc trò chuyện (ai cũng thấy cùng một
    // lịch hẹn) nên đặt giữa khung chat thay vì dán về phía người gửi — bỏ
    // luôn avatar để thẻ nằm đúng tâm.
    final isCenterAligned = isAppointmentMessage;

    final isSending = widget.status == MessageStatus.sending;
    final isFailed = widget.status == MessageStatus.failed;

    // Tên người gửi (ROOM, non-self, đầu cụm) nằm **trong** khung bubble cùng
    // nội dung + giờ. Tin không có khung (ảnh/sticker) vẫn phải đặt tên
    // bên ngoài vì không có gì để ôm.
    final showSenderNameInside =
        !noBubble &&
        !widget.isMe &&
        widget.isClusterHead &&
        (widget.senderHeaderName?.isNotEmpty ?? false);

    // Phần đứng TRÊN ảnh trong khung; có nó thì ảnh không còn chạm mép trên.
    final hasHeaderAboveMedia =
        showSenderNameInside || widget.isForwarded || widget.replyTo != null;
    final captionedMediaRadius = hasHeaderAboveMedia
        ? BorderRadius.zero
        : _captionedMediaTopRadius();

    /// Lề hai bên cho phần chữ khi khung bỏ lề để ảnh dán sát mép.
    Widget insetBesideMedia(Widget child) => isCaptionedMedia
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: _bubblePaddingX),
            child: child,
          )
        : child;

    /// Kiểu Zalo: chữ dài dưới ảnh hẹp kéo khung rộng ra thì ảnh nằm giữa trên
    /// nền xám, không dính lệch một bên. Ảnh rộng bằng khung thì không thấy nền.
    Widget frameCaptionedMedia(Widget media) => isCaptionedMedia
        ? StretchToContentWidth(
            countsTowardContentWidth: true,
            child: ClipRRect(
              borderRadius: captionedMediaRadius,
              child: ColoredBox(
                color: AppColors.bubbleMediaBackdrop,
                child: Align(widthFactor: 1, heightFactor: 1, child: media),
              ),
            ),
          )
        : media;

    // Cụm reaction dán ở mép dưới-phải bubble. Nút 👍 thả nhanh ẩn khi đang
    // chọn nhiều tin: lúc đó badge chỉ còn vai trò hiển thị.
    final hasReactions = widget.reactionEmojis.isNotEmpty;
    final canQuickLike =
        !widget.selectionMode && widget.onReactionSelect != null;
    _anchorLikeToContent = noBubble;

    final isMobileLayout = usesMobileUi(context);
    final isAttachment =
        widget.contentType != 'text' || widget.linkPreview != null;
    final showHeartButton =
        isMobileLayout &&
        !widget.isRecalled &&
        widget.contentType != 'system' &&
        widget.reactionEmojis.isEmpty &&
        // Sticker tự nó đã là một biểu cảm — thêm nút ❤️ đè lên chỉ làm rối.
        !isStickerMessage &&
        // Cụm ảnh không nhận cảm xúc ở tầng cụm: nút ❤️ ở đây sẽ không biết
        // nhắm vào ảnh nào.
        _canReact &&
        isAttachment;

    /// Cụm reaction kiểu Zalo: badge emoji + nút 👍 thả nhanh. Dán vào mép
    /// dưới-phải bubble, hoặc lên chính góc ảnh với tin không có khung.
    /// Chỉ gọi ở đúng MỘT nhánh — hai bản sao sẽ trùng `_inlineLikeKey`.
    Widget buildReactionsBar() => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ReactionsBadge(
          emojis: widget.reactionEmojis,
          totalCount: widget.reactionCount,
          users: widget.reactionUsers,
          // Đang chọn nhiều tin thì mọi thao tác trên bubble đều là chọn/bỏ
          // chọn — mở danh sách lúc đó sẽ chặn mất thao tác đó.
          onTap: widget.selectionMode
              ? (widget.onTap ?? () {})
              : () => showReactionUsers(context, widget.reactionUsers),
        ),
        if (canQuickLike) ...[
          const SizedBox(width: 4),
          // Vùng hover + _inlineLikeKey để picker 6 emoji trên desktop neo được vào
          // đúng nút này (xem _insertPickerEntry).
          SafeHoverRegion(
            onHoverChanged: (hovered) => _setHover(() => _onLike = hovered),
            child: KeyedSubtree(
              key: _inlineLikeKey,
              child: ReactionQuickLikeButton(
                selectedEmoji: widget.mySelectedEmoji,
                // Đang thả emoji nào thì chạm lại chính nó → toggle ở tầng
                // state hiểu là gỡ. Chưa thả gì → thả nhanh 👍.
                onTap: () => _selectReaction(
                  widget.mySelectedEmoji ?? kQuickReactionEmoji,
                ),
              ),
            ),
          ),
        ],
      ],
    );

    // Bubble phải rộng tối thiểu bằng cụm reaction, nếu không tin ngắn ("ok")
    // sẽ khiến cụm rộng hơn thẻ và bị Stack cắt mất phần bên trái.
    final reactionsMinWidth = !hasReactions
        ? 0.0
        : reactionsClusterWidth(
                distinctEmojiCount: widget.reactionEmojis.length,
                withQuickLike: canQuickLike,
              ) +
              _reactionsInset;

    // Min-width chỉ để nội dung ngắn không hẹp hơn dòng giờ; tin không hiện
    // giờ được phép ôm sát chữ. Tin có reaction phải rộng ít nhất bằng cụm
    // reaction dán ở đáy.
    final minBubbleWidth = noBubble
        ? reactionsMinWidth
        : _minBubbleWidth.clamp(reactionsMinWidth, double.infinity);
    // Trần luôn phải nằm trên sàn: màn hẹp bất thường (hoặc MediaQuery chưa có
    // kích thước) tính ra trần nhỏ hơn cụm reaction thì constraints sẽ không
    // hợp lệ.
    final maxBubbleWidth = _maxBubbleWidthFor(
      context,
      availableWidth: availableWidth,
      hasAvatarGutter: !widget.isMe && !isCenterAligned,
    ).clamp(minBubbleWidth, double.infinity);

    // RepaintBoundary bọc bubble để `toImageSync` chụp được đúng thẻ bubble
    // khi mở lớp phủ tương tác. Key đặt trên boundary (không phải Container)
    // vì `_captureBubbleAnchor` cần render object là RenderRepaintBoundary;
    // boundary có cùng size/vị trí với child nên `_bubbleRect` không đổi.
    final rawBubble = RepaintBoundary(
      key: _bubbleKey,
      child: Container(
        constraints: BoxConstraints(
          minWidth: minBubbleWidth,
          maxWidth: maxBubbleWidth,
        ),
        // Giờ được coi là một dòng nội dung nên padding đáy bằng padding đỉnh
        // — không rút ngắn riêng cho dòng giờ như trước.
        // Cụm reaction vắt nửa trên vào trong mép đáy bubble nhưng KHÔNG nới
        // thêm padding đáy: lề 16px đã đủ chỗ cho nửa cụm mà không chạm dòng
        // giờ, nới nữa thì thẻ giãn ra ngay khi có người thả cảm xúc.
        padding: noBubble
            ? const EdgeInsets.fromLTRB(4, 2, 4, 4)
            : isCaptionedMedia
            ? EdgeInsets.only(
                top: hasHeaderAboveMedia ? _bubblePaddingY : 0,
                bottom: _bubblePaddingY,
              )
            : const EdgeInsets.symmetric(
                horizontal: _bubblePaddingX,
                vertical: _bubblePaddingY,
              ),
        decoration: BoxDecoration(
          color: noBubble
              ? Colors.transparent
              : useSolidBubble
              ? AppColors.bubbleMeSolid
              : (widget.isMe ? AppColors.bubbleMe : AppColors.bubblePeer),
          borderRadius: noBubble
              ? BorderRadius.circular(6)
              : _bubbleBorderRadius(),
          border: widget.isSelected
              ? Border.all(
                  color: useSolidBubble
                      ? AppColors.brandBlueDark
                      : AppColors.brandBlue,
                  width: 2,
                )
              : widget.isPinned
              ? Border.all(
                  color: useSolidBubble
                      ? AppColors.brandBlueDark
                      : AppColors.brandBlue.withValues(alpha: 0.4),
                )
              // Kiểu Viber: bong bóng trắng nổi trên nền chat xám ấm, không
              // cần viền. Chỉ bong bóng nhạt của mình (thẻ tệp…) giữ viền vì
              // nền xanh rất nhạt gần trùng nền chat.
              : (noBubble || useSolidBubble || !widget.isMe)
              ? null
              : Border.all(color: AppColors.bubbleMeBorder),
        ),
        // Căn phải để dòng giờ nằm góc dưới phải bong bóng (kiểu Viber);
        // nội dung thường rộng hơn dòng giờ nên vẫn chiếm trọn bề ngang.
        child: Column(
          crossAxisAlignment: noBubble
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Nội dung chính tách riêng khỏi dòng giờ: cụm reaction và nút thả
            // nhanh neo theo **đáy nội dung**. Tin ảnh không có khung nên nếu
            // neo theo đáy container, cụm rơi xuống dưới dòng giờ và trông như
            // rời hẳn khỏi ảnh thay vì dán lên góc ảnh.
            Stack(
              clipBehavior: Clip.none,
              children: [
                Padding(
                  // Chừa chỗ cho nửa dưới của cụm reaction vắt ra khỏi mép
                  // ảnh — giống cách bubble text chừa ở Stack ngoài. Phần vắt
                  // phải nằm trong bounds của Stack, nếu không nửa dưới nút 👍
                  // mất hit test.
                  padding: EdgeInsets.only(
                    bottom: noBubble && (hasReactions || showHeartButton)
                        ? _reactionsOverflow
                        : 0,
                  ),
                  child: KeyedSubtree(
                    key: _contentKey,
                    // Kiểu Zalo: khung trích dẫn rộng đúng bằng nội dung tin —
                    // xem [BubbleContentColumn]. Sàn tối thiểu chỉ cần khi tin
                    // có trích dẫn.
                    child: BubbleContentColumn(
                      minStretchWidth: widget.replyTo == null
                          ? 0
                          : _minQuoteWidth,
                      children: [
                        // ROOM — tên người gửi là dòng đầu trong khung, gói chung với
                        // nội dung và giờ (kiểu Zalo nhóm).
                        if (showSenderNameInside) ...[
                          insetBesideMedia(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    widget.senderHeaderName!,
                                    // Viber: tên người gửi trong nhóm màu chính.
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.brandBlue,
                                      height: 1.2,
                                    ),
                                  ),
                                ),
                                if (widget.senderRoleLabel != null) ...[
                                  const SizedBox(width: 6),
                                  _SenderRoleBadge(
                                    label: widget.senderRoleLabel!,
                                    isFormerMember: widget.senderLeftRoom,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                        ],
                        // Feature 003 — Forward label (nếu có, và tin chưa recall).
                        if (widget.isForwarded && !widget.isRecalled) ...[
                          insetBesideMedia(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.shortcut,
                                  size: 11,
                                  color: mutedOnBubble,
                                ),
                                SizedBox(width: 2),
                                Text(
                                  AppLocalizations.of(context)!.forwardedLabel,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontStyle: FontStyle.italic,
                                    color: mutedOnBubble,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                        ],
                        // Feature 003 — Reply quote panel (nếu có, và tin chưa recall).
                        if (widget.replyTo != null && !widget.isRecalled) ...[
                          StretchToContentWidth(
                            child: insetBesideMedia(
                              _ReplyQuotePanel(
                                ref: widget.replyTo!,
                                onSolidBubble: useSolidBubble,
                                mentionNames: widget.mentionNames,
                                // Snippet server chụp sẵn đã dịch `<@userId>`,
                                // nhưng snippet vá tại chỗ (tin cũ, snippet rỗng)
                                // thì còn id thô — thiếu danh sách này panel chỉ
                                // vẽ được "@Người dùng".
                                roomMembers: widget.roomMembers,
                                onTap: widget.onTapQuote,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                        ],
                        // Body: placeholder khi recalled, text/attachment/emoji khi không.
                        if (widget.isRecalled)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.undo,
                                size: 14,
                                color: AppColors.textSecondary,
                              ),
                              SizedBox(width: 4),
                              Text(
                                AppLocalizations.of(context)!.messageRecalled,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontStyle: FontStyle.italic,
                                  color: AppColors.textSecondary,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          )
                        else if (isAlbum)
                          // Nhiều ảnh gửi liền nhau → một khối lưới thay vì
                          // từng bong bóng rời (kiểu Zalo).
                          MessageAlbumGrid(
                            cells: widget.albumCells!,
                            onTileHovered: (cell) => _hoveredAlbumCell = cell,
                            alignRowsToEnd: widget.isMe,
                          )
                        else if (hasAttachment &&
                            widget.attachment!.id == null &&
                            widget.status != MessageStatus.sent)
                          // Feature 033 — Tệp chưa lên server: chưa có URL,
                          // xem trước từ bản giữ trên máy + tiến trình tải lên.
                          frameCaptionedMedia(
                            PendingAttachmentPreview(
                              clientMessageId: widget.messageId ?? '',
                              attachment: widget.attachment!,
                              isSending: widget.status == MessageStatus.sending,
                              imageBorderRadius: isCaptionedMedia
                                  ? BorderRadius.zero
                                  : MessageBubbleImage.kDefaultBorderRadius,
                            ),
                          )
                        else if (isStickerMessage)
                          // Feature 011 — Sticker bubble không khung. `sticker` có thể null
                          // nếu admin hard-delete → render fallback placeholder.
                          MessageBubbleSticker(
                            sticker: widget.sticker,
                            animationKey: widget.messageId,
                          )
                        else if (hasAttachment && widget.contentType == 'image')
                          // Feature 008 — Bubble image inline. Tap → MediaViewer fullscreen.
                          // `onOpenMedia` (nếu có) cho phép parent mở viewer ở chế độ
                          // gallery (swipe giữa nhiều ảnh trong cuộc trò chuyện).
                          frameCaptionedMedia(
                            MessageBubbleImage(
                              attachment: widget.attachment!,
                              heroTag: 'img_${widget.attachment!.url}',
                              maxWidth: maxBubbleWidth,
                              onTap: widget.onOpenMedia,
                              borderRadius: isCaptionedMedia
                                  ? BorderRadius.zero
                                  : MessageBubbleImage.kDefaultBorderRadius,
                            ),
                          )
                        else if (widget.contact != null &&
                            widget.contentType == 'contact')
                          // Feature 012 — Bubble contact card. Tap "Mở chat" → callback parent.
                          MessageBubbleContact(
                            contact: widget.contact!,
                            isMine: widget.isMe,
                            myUserId: widget.myUserId,
                            onOpenChat: widget.onOpenChat,
                          )
                        else if (widget.appointment != null &&
                            widget.contentType == 'appointment')
                          // Feature 015 — Bubble nhắc hẹn card.
                          MessageBubbleAppointment(
                            appointment: widget.appointment!,
                            onViewDetail: widget.onViewAppointment,
                          )
                        else if (widget.location != null &&
                            widget.contentType == 'location')
                          // Feature Vị trí — bubble location card, chạm mở Maps ngoài.
                          MessageBubbleLocation(location: widget.location!)
                        else if (widget.call != null &&
                            widget.contentType == 'call')
                          // Feature 017 — bubble lịch sử cuộc gọi, chạm để gọi lại.
                          MessageBubbleCall(
                            call: widget.call!,
                            text: widget.text,
                            isMine: widget.isMe,
                            onCallBack: widget.onCallBack,
                          )
                        else if (hasAttachment && widget.contentType == 'file')
                          // Feature 009/019 — Bubble file card. Tap: PDF → xem nhanh in-app
                          // (DocumentViewer); định dạng khác → tải về / mở app ngoài.
                          MessageBubbleFile(
                            attachment: widget.attachment!,
                            isMine: widget.isMe,
                          )
                        else if (hasAttachment && widget.contentType == 'audio')
                          // Feature — Trình phát tin nhắn thoại.
                          MessageBubbleAudio(
                            attachment: widget.attachment!,
                            isMine: widget.isMe,
                          )
                        else if (hasAttachment && widget.contentType == 'video')
                          // Feature 008 — Poster = khung hình đầu của video + nút play.
                          // Tap → mở VideoViewer fullscreen hoặc Gallery.
                          frameCaptionedMedia(
                            MessageBubbleVideo(
                              attachment: widget.attachment!,
                              onOpen: widget.onOpenMedia,
                              borderRadius: isCaptionedMedia
                                  ? BorderRadius.zero
                                  : MessageBubbleVideo.kDefaultBorderRadius,
                            ),
                          )
                        else if (isLinkOnlyMessage)
                          // Feature 017 — Tin chỉ có đúng một URL + đã fetch OG
                          // metadata: thẻ thay cho dòng chữ. Khi fetcher chưa chạy
                          // (linkPreview=null) → rơi xuống nhánh plain text với auto-link.
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: _linkPreviewMaxWidth,
                            ),
                            child: LinkPreviewCard(
                              preview: widget.linkPreview!,
                              isMe: widget.isMe,
                            ),
                          )
                        else if (useFluentImage)
                          // Single emoji preset → Fluent UI Emoji 3D (đẹp nhất).
                          EmojiImage(emoji: trimmed, size: 52)
                        else if (isEmojiOnly)
                          // Chuỗi nhiều emoji hoặc emoji ngoài preset → Text to với
                          // fontFamilyFallback emoji color (Apple/Segoe/Noto) để tránh
                          // fallback Material outline trên Flutter Web CanvasKit.
                          // `:v` vẽ thành biểu tượng riêng, cùng cỡ emoji.
                          Text.rich(
                            TextSpan(
                              children: splitChompEmoticons(
                                trimmed,
                                style: const TextStyle(
                                  fontSize: 36,
                                  height: 1.2,
                                  fontFamilyFallback: [
                                    'Apple Color Emoji',
                                    'Segoe UI Emoji',
                                    'Noto Color Emoji',
                                    'Twemoji Mozilla',
                                  ],
                                ),
                                token: standaloneChompEmoticonPattern,
                              ),
                            ),
                          )
                        else if (widget.replyTo != null && _bubbleText.isEmpty)
                          // Trả lời bằng nhiều ảnh, không gõ chữ: bong bóng trên
                          // lưới chỉ có trích dẫn, đừng chừa một dòng trống.
                          const SizedBox.shrink()
                        else
                          // Feature 006 — Inline markdown: *bold*, _italic_, ~strike~,
                          // `code`, auto-link. Parser pure trả List<InlineSpan>.
                          SelectableMessageText(
                            onSecondaryTapAt: widget.onLongPressAt == null
                                ? null
                                : _openMessageMenuAt,
                            child: FormattedMessageText(
                              text: _bubbleText,
                              format: widget.format,
                              base: bodyTextStyle,
                              mentionNames: widget.mentionNames,
                              roomMembers: widget.roomMembers,
                            ),
                          ),
                        // Tin có chữ kèm link: thẻ xem trước nằm dưới nội dung
                        // (xem [showLinkPreviewBelowText]).
                        if (showLinkPreviewBelowText) ...[
                          const SizedBox(height: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: _linkPreviewMaxWidth,
                            ),
                            child: LinkPreviewCard(
                              key: const ValueKey('link_preview_below_text'),
                              preview: widget.linkPreview!,
                              isMe: widget.isMe,
                              showUrl: false,
                            ),
                          ),
                        ],
                        // Caption của tin đính kèm: nằm ngay dưới ảnh/video/thẻ
                        // tệp, trong cùng khung bubble (xem [hasCaption]).
                        if (hasCaption) ...[
                          SizedBox(height: isCaptionedMedia ? 10 : 6),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: isCaptionedMedia
                                  ? _captionMaxWidthUnderMedia()
                                  : double.infinity,
                            ),
                            child: insetBesideMedia(
                              SelectableMessageText(
                                onSecondaryTapAt: widget.onLongPressAt == null
                                    ? null
                                    : _openMessageMenuAt,
                                child: FormattedMessageText(
                                  key: const ValueKey('attachment_caption'),
                                  text: _bubbleText,
                                  format: widget.format,
                                  base: _bubbleTextStyle,
                                  mentionNames: widget.mentionNames,
                                  roomMembers: widget.roomMembers,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                // Tin không khung (ảnh/video/sticker): cụm vắt qua mép dưới
                // của chính ảnh — neo theo đáy thẻ sẽ rơi xuống dưới dòng giờ,
                // nhìn như một cục rời khỏi ảnh; nằm hẳn trong ảnh lại che mất
                // nội dung và khác hẳn vị trí nút 👍 lúc chưa thả.
                if (noBubble && hasReactions)
                  Positioned(
                    right: _reactionsInset,
                    bottom: 0,
                    child: buildReactionsBar(),
                  ),
                // Nút tim đứng đúng chỗ cụm reaction sẽ hiện sau khi thả, cùng
                // phần chừa đáy — thả xong ảnh không bị xô lệch.
                if (noBubble && showHeartButton)
                  Positioned(
                    right: _heartInset,
                    bottom: 0,
                    child: _buildQuickHeartButton(),
                  ),
              ],
            ),
            // Kiểu Viber: tin nào cũng có giờ (và ✓ / ✓✓ với tin của mình) ở
            // góc dưới phải bong bóng, kể cả giữa cụm.
            ...[
              const SizedBox(height: 4),
              // Giờ nằm góc dưới phải bong bóng như Viber; rê chuột lên tin
              // thì chỗ này thành nút Trả lời.
              insetBesideMedia(
                _replySlotHovered && _viberHoverMode && widget.onReply != null
                    ? _ReplySlotButton(
                        color: mutedOnBubble,
                        tooltip: AppLocalizations.of(context)!.reply,
                        onTap: widget.onReply!,
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (widget.isPinned || widget.isBookmarked) ...[
                            MessageMarkIcons(
                              isPinned: widget.isPinned,
                              isBookmarked: widget.isBookmarked,
                              pinColor: useSolidBubble
                                  ? AppColors.onBubbleMeSolid
                                  : AppColors.brandBlue,
                            ),
                            const SizedBox(width: 2),
                          ],
                          Text(
                            _formatHHmm(widget.timestamp),
                            style: TextStyle(
                              fontSize: 12,
                              color: mutedOnBubble,
                              height: 1.0,
                            ),
                          ),
                          if (widget.isMe &&
                              !isFailed &&
                              widget.showDeliveryTick) ...[
                            const SizedBox(width: 3),
                            _buildDeliveryTick(
                              onSolid: useSolidBubble,
                              mutedColor: mutedOnBubble,
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          ],
        ),
      ),
    );

    // Cụm ảnh tự làm mờ từng ô đang gửi (xem [MessageAlbumGrid]).
    final bubble = isSending && !isAlbum
        ? Opacity(opacity: 0.6, child: rawBubble)
        : rawBubble;

    Widget? buildReadReceipt() {
      if (widget.status == MessageStatus.sending) {
        return Padding(
          padding: EdgeInsets.only(top: 3, right: 4),
          child: Text(
            AppLocalizations.of(context)!.sending,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      }

      if (widget.status == MessageStatus.failed) {
        return Padding(
          padding: EdgeInsets.only(top: 3, right: 4),
          child: Text(
            AppLocalizations.of(context)!.sendFailedShort,
            style: TextStyle(
              fontSize: 11,
              color: Colors.red,
              fontWeight: FontWeight.w500,
            ),
          ),
        );
      }

      // Kiểu Viber: trạng thái gửi / đã xem là dấu ✓ / ✓✓ cạnh giờ trong
      // bong bóng. Chỉ nhóm còn giữ hàng ảnh người đã xem (biết ai xem).
      if (widget.readers.isEmpty || !widget.isRoom) return null;

      final maxAvatars = 3;
      final displayReaders = widget.readers.take(maxAvatars).toList();
      final extraCount = widget.readers.length - maxAvatars;

      return Padding(
        padding: const EdgeInsets.only(top: 4, right: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!widget.isMe) const SizedBox(width: 4),
            SizedBox(
              height: 16,
              width: (displayReaders.length - 1) * 10.0 + 14.0,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (int i = 0; i < displayReaders.length; i++)
                    Positioned(
                      left: i * 10.0,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1),
                        ),
                        child: ClipOval(
                          child: AvatarWithPresence(
                            displayName: displayReaders[i].displayName,
                            seed: displayReaders[i].userId,
                            avatar: displayReaders[i].avatar,
                            size: 14,
                            isOnline: false,
                            isVerified: false,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (extraCount > 0) ...[
              const SizedBox(width: 4),
              Text(
                '+$extraCount',
                style: const TextStyle(
                  fontSize: 10,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      );
    }

    final readReceipt = buildReadReceipt();

    // Tin có khung: cụm dán vào mép dưới thẻ (dựng ở Stack phía dưới). Tin
    // không khung: cụm đã nằm sẵn trên ảnh, không dựng lại ở đây. Tin chưa ai
    // thả giữ bubble sạch.
    // Overlay hỏng → nút thả nhanh xuống thẳng góc bubble khi rê chuột vào,
    // đứng đúng chỗ cụm reaction vẫn đứng.
    final showFallbackQuickLike =
        _overlayUnusable && _toolbarVisible && !hasReactions && canQuickLike;
    final reactionsBar = (noBubble || (!hasReactions && !showFallbackQuickLike))
        ? null
        : buildReactionsBar();

    Widget bubbleWidget = bubble;
    if (isFailed) {
      bubbleWidget = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: widget.onRetry,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Tooltip(
                message: AppLocalizations.of(context)!.sendFailedTapToRetry,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.error, color: Colors.red, size: 20),
                ),
              ),
            ),
          ),
          Flexible(child: bubble),
        ],
      );
    } else if (showHeartButton && !noBubble) {
      // Tin không khung đã đặt nút tim lên góc nội dung ở trong `rawBubble`.
      bubbleWidget = Stack(
        clipBehavior: Clip.none,
        children: [
          bubble,
          Positioned(
            bottom: -6,
            right: _heartInset,
            child: _buildQuickHeartButton(),
          ),
        ],
      );
    }

    if (reactionsBar != null) {
      // Chừa chỗ cho phần tràn bằng padding **bên trong** Stack thay vì đẩy
      // cụm ra ngoài bằng offset âm: con nằm ngoài bounds của Stack không
      // nhận được hit test, nút 👍 sẽ mất nửa dưới không bấm được.
      //
      // `Clip.none` là lưới an toàn cho trường hợp min-width ước lượng vẫn hụt
      // (số lượt 3 chữ số, font scale lớn): thà cụm thò ra ngoài mép còn hơn
      // bị cắt cụt mất emoji.
      bubbleWidget = Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: _reactionsOverflow),
            child: bubbleWidget,
          ),
          Positioned(right: _reactionsInset, bottom: 0, child: reactionsBar),
        ],
      );
    }

    final bubbleStack = Column(
      crossAxisAlignment: isCenterAligned
          ? CrossAxisAlignment.center
          : widget.isMe
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [bubbleWidget, ?readReceipt],
    );

    // Gesture wrapper: long-press / secondary-tap → trả về rect global của
    // bubble Container (thẻ thực sự, không phải vùng Align bao quanh).
    final gesturable = MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        // Truyền kèm vị trí ngón tay / con trỏ: menu desktop đặt một góc của
        // mình ngay tại đó thay vì neo theo bubble.
        onLongPressStart: widget.onLongPressAt == null
            ? null
            : (details) => _openMessageMenuAt(details.globalPosition),
        onSecondaryTapDown: widget.onLongPressAt == null
            ? null
            : (details) => _openMessageMenuAt(details.globalPosition),
        child: bubbleStack,
      ),
    );

    final showShareButton =
        isMobileLayout &&
        !widget.selectionMode &&
        !widget.isRecalled &&
        widget.contentType != 'system' &&
        // Lịch sử cuộc gọi là dấu vết của một sự kiện đã xảy ra giữa hai người,
        // không phải nội dung để gửi cho người khác — nút chia sẻ ở đây chỉ làm
        // rối hàng tin.
        widget.contentType != 'call' &&
        isAttachment &&
        widget.onForward != null;

    Widget mainBubbleContent = gesturable;
    _sideHeartShown = _showViberSideActions(isMobileLayout, isAttachment);
    if (_sideHeartShown) {
      mainBubbleContent = _withViberSideActions(gesturable, isAttachment);
    } else if (showShareButton) {
      mainBubbleContent = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.isMe) ...[
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: widget.onForward,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 2,
                        offset: const Offset(0, 1),
                      ),
                    ],
                    border: Border.all(
                      color: const Color(0xFFEBECF0),
                      width: 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const ShareArrowIcon(
                    size: 16,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(child: gesturable),
          if (!widget.isMe) ...[
            const SizedBox(width: 8),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: widget.onForward,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 2,
                        offset: const Offset(0, 1),
                      ),
                    ],
                    border: Border.all(
                      color: const Color(0xFFEBECF0),
                      width: 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const ShareArrowIcon(
                    size: 16,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }

    // Dải highlight phủ trọn hàng (avatar + bubble + read receipt), không chỉ
    // riêng bubble: khi nhảy tới một tin từ tìm kiếm hay thanh ghim, mắt cần
    // một vùng đủ rộng để bắt được vị trí, nhất là với tin ngắn. Fade vào/ra
    // để dải không "nháy" cụt lủn khi hết 2s.
    final row = AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
      color: widget.isHighlighted
          ? AppColors.jumpHighlightBand
          : widget.isSelected
          ? AppColors.brandBlueSoft.withValues(alpha: 0.5)
          : Colors.transparent,
      padding: EdgeInsets.only(
        left: _rowHorizontalPadding,
        right: _rowHorizontalPadding,
        // Viber: tin đầu cụm cách tin trên 12, tin liền nhau cùng người 4.
        top: widget.isClusterHead ? 12 : 4,
        bottom: widget.isClusterTail ? 6 : 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.selectionMode) ...[
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 8),
              child: Icon(
                widget.isSelected
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                size: 20,
                color: widget.isSelected
                    ? AppColors.brandBlue
                    : AppColors.textSecondary,
              ),
            ),
          ],
          if (!widget.isMe && !isCenterAligned) ...[
            SizedBox(
              width: _avatarSize,
              child: widget.isClusterHead
                  ? _TappableAvatar(
                      // Đang chọn nhiều tin thì mọi cú bấm là để chọn tin.
                      onTap: widget.selectionMode
                          ? null
                          : widget.onSenderAvatarTap,
                      child: AvatarWithPresence(
                        // Feature 014 — ROOM: dùng senderHeaderName/senderSeed
                        // cho avatar đầu cụm (mỗi tin có thể từ người khác);
                        // fallback DM peer.
                        displayName:
                            widget.senderHeaderName ?? widget.peerDisplayName,
                        seed: widget.senderSeed ?? widget.peerSeed,
                        avatar: widget.senderAvatar,
                        size: _avatarSize,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            const SizedBox(width: _avatarGutter),
          ],
          Expanded(
            child: Align(
              alignment: isCenterAligned
                  ? Alignment.center
                  : widget.isMe
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: isCenterAligned
                    ? CrossAxisAlignment.center
                    : widget.isMe
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  // Feature 014 — Header tên sender phía trên bubble cho ROOM
                  // ở đầu cụm + non-self. Chỉ còn dùng cho tin **không có
                  // khung** (ảnh/sticker/emoji); tin có khung đã gói tên vào
                  // trong bubble (xem `showSenderNameInside`).
                  if (!showSenderNameInside &&
                      !widget.isMe &&
                      widget.isClusterHead &&
                      widget.senderHeaderName != null &&
                      widget.senderHeaderName!.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 12,
                        bottom: 2,
                        top: 0,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.senderHeaderName!,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.brandBlue,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (widget.senderRoleLabel != null) ...[
                            const SizedBox(width: 6),
                            _SenderRoleBadge(
                              label: widget.senderRoleLabel!,
                              isFormerMember: widget.senderLeftRoom,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  mainBubbleContent,
                ],
              ),
            ),
          ),
        ],
      ),
    );

    // Chế độ chọn nhiều: cả HÀNG là vùng chạm để tick — người dùng không phải
    // nhắm đúng bubble, chạm khoảng trống cạnh tin cũng chọn được.
    // `IgnorePointer` tắt mọi cử chỉ bên trong (mở ảnh/video/file, bỏ phiếu,
    // thả reaction, mở link…) vì các widget con đó tự bắt tap và sẽ nuốt mất
    // cú chạm trước khi nó rơi xuống đây.
    if (widget.selectionMode && widget.onTap != null) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: IgnorePointer(child: row),
        ),
      );
    }

    // Hover detector bọc **cả hàng** (avatar + bubble + khoảng trống hai bên),
    // không riêng bubble: rê chuột tới ngang tầm một tin là hiện ngay hàng nút,
    // không phải nhắm trúng thẻ — hành vi quen thuộc kiểu Zalo. Vùng hover
    // không tham gia layout (toolbar render qua OverlayEntry root overlay) và
    // vẫn neo theo rect của bubble nên vị trí nút không đổi. Mobile không có
    // pointer hover → callback không bao giờ chạy.
    return SafeHoverRegion(
      enabled: _canShow,
      onHoverChanged: _onBubbleHoverChanged,
      child: row,
    );
  }
}

/// Cắt lớp phủ theo một vùng đã tính sẵn (toạ độ local của overlay).
class _FixedRectClipper extends CustomClipper<Rect> {
  const _FixedRectClipper(this.rect);

  final Rect rect;

  @override
  Rect getClip(Size size) => rect;

  @override
  bool shouldReclip(_FixedRectClipper oldClipper) => oldClipper.rect != rect;
}

/// Khoảng cách từ [point] tới [rect]; 0 khi điểm nằm trong rect.
double _distanceFromRect(Rect rect, Offset point) {
  final dx =
      (rect.left - point.dx).clamp(0.0, double.infinity) +
      (point.dx - rect.right).clamp(0.0, double.infinity);
  final dy =
      (rect.top - point.dy).clamp(0.0, double.infinity) +
      (point.dy - rect.bottom).clamp(0.0, double.infinity);
  return dx * dx + dy * dy;
}

String _formatHHmm(DateTime ts) {
  final hh = ts.hour.toString().padLeft(2, '0');
  final mm = ts.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}

/// Quote panel hiển thị **trong** bubble reply, phía trên text. Style: border
/// trái màu brand, nền nhạt, 2 dòng (senderName đậm + snippet hoặc placeholder
/// nếu tin gốc đã thu hồi). Tap → callback cuộn về tin gốc.
class _ReplyQuotePanel extends StatelessWidget {
  const _ReplyQuotePanel({
    required this.ref,
    this.onTap,
    this.mentionNames = const [],
    this.roomMembers = const [],
    this.onSolidBubble = false,
  });

  final ReplyToRef ref;

  /// Nằm trong bong bóng đặc màu thương hiệu: khối nền đậm hơn một bậc, vạch
  /// và chữ trắng (kiểu Viber).
  final bool onSolidBubble;
  final void Function(String parentMessageId)? onTap;
  final List<String> mentionNames;
  final List<RoomMember> roomMembers;

  @override
  Widget build(BuildContext context) {
    final senderName = ref.senderName ?? '';
    final isRecalled = ref.isRecalled;
    // Snippet là ảnh chụp server lưu lúc gửi, nên tin gửi TRƯỚC khi server biết
    // bóc dấu định dạng vẫn còn `*`/`_` trong dữ liệu — bóc lại tại chỗ hiển thị
    // để tin cũ cũng sạch, không phải chờ deploy hay sửa dữ liệu.
    final snippet = isRecalled
        ? AppLocalizations.of(context)!.messageRecalled
        : stripInlineMarkdown(ref.snippet ?? '');

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap == null ? null : () => onTap!(ref.messageId),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
        decoration: BoxDecoration(
          color: onSolidBubble
              ? AppColors.bubbleMeSolidQuoteBg
              : const Color(0x14000000),
          borderRadius: BorderRadius.circular(6),
          border: Border(
            left: BorderSide(
              color: onSolidBubble
                  ? AppColors.onBubbleMeSolid
                  : AppColors.brandBlue,
              width: 3,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (senderName.isNotEmpty) ...[
              Text(
                senderName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: onSolidBubble
                      ? AppColors.onBubbleMeSolid
                      : AppColors.brandBlue,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 3),
            ],
            Text.rich(
              TextSpan(
                children: parseInlineMarkdown(
                  snippet,
                  base: TextStyle(
                    fontSize: 12.5,
                    fontStyle: isRecalled ? FontStyle.italic : FontStyle.normal,
                    color: onSolidBubble
                        ? AppColors.onBubbleMeSolidMuted
                        : AppColors.textSecondary,
                    height: 1.3,
                  ),
                  mentionNames: mentionNames,
                  roomMembers: roomMembers,
                ),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// Feature 029 — Nhãn nhỏ phân biệt tin của trưởng/phó nhóm giữa nhóm đông.
class _SenderRoleBadge extends StatelessWidget {
  const _SenderRoleBadge({required this.label, this.isFormerMember = false});

  final String label;

  /// "Đã rời nhóm" là trạng thái, không phải chức danh — vẽ tông xám kèm icon
  /// để không bị đọc nhầm thành một vai trò trong nhóm.
  final bool isFormerMember;

  @override
  Widget build(BuildContext context) {
    final color = isFormerMember
        ? AppColors.textSecondary
        : AppColors.brandBlue;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isFormerMember) ...[
            Icon(Icons.logout, size: 10, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: color,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Avatar người gửi — bấm được khi có [onTap].
class _TappableAvatar extends StatelessWidget {
  const _TappableAvatar({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: child),
    );
  }
}

/// Nút tròn trắng viền mảnh cạnh tin (♡, ↪) — kiểu Viber desktop.
/// Nút Trả lời thế chỗ hàng giờ khi rê chuột lên tin (Viber desktop).
class _ReplySlotButton extends StatelessWidget {
  const _ReplySlotButton({
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Icon(AppIcons.reply, size: 16, color: color),
        ),
      ),
    );
  }
}

class _ViberSideButton extends StatelessWidget {
  const _ViberSideButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  static const double size = 24;

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.paneBg,
        shape: const CircleBorder(
          side: BorderSide(color: AppColors.divider, width: 1),
        ),
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, size: 15, color: AppColors.textSecondary),
          ),
        ),
      ),
    );
  }
}
