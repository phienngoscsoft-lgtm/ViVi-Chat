import 'package:flutter/widgets.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

/// Bộ biểu tượng giao diện chính, nét mảnh bo tròn cho gần cảm giác Viber
/// desktop (xem docs-app-chat/giao-dien-viber.md: "biểu tượng nét mảnh, màu
/// xám"). Dùng Phosphor bản Light — không chép biểu tượng của Viber.
///
/// Gom tên theo ý nghĩa ở một chỗ để đổi cả bộ chỉ cần sửa file này. Trạng
/// thái "đang bật" dùng bản Fill của cùng biểu tượng.
abstract final class AppIcons {
  // Thanh điều hướng trái
  static const IconData chats = PhosphorIconsLight.chatCircle;
  static const IconData chatsActive = PhosphorIconsFill.chatCircle;
  static const IconData saved = PhosphorIconsLight.star;
  static const IconData work = PhosphorIconsLight.briefcase;
  static const IconData contacts = PhosphorIconsLight.addressBook;
  static const IconData poll = PhosphorIconsLight.chartBarHorizontal;
  static const IconData settings = PhosphorIconsLight.gearSix;
  static const IconData admin = PhosphorIconsLight.shieldCheck;
  static const IconData profile = PhosphorIconsLight.user;
  static const IconData profileActive = PhosphorIconsFill.user;
  static const IconData discover = PhosphorIconsLight.compass;
  static const IconData discoverActive = PhosphorIconsFill.compass;
  static const IconData diary = PhosphorIconsLight.clockCounterClockwise;
  static const IconData diaryActive = PhosphorIconsFill.clockCounterClockwise;
  static const IconData logout = PhosphorIconsLight.signOut;
  static const IconData lock = PhosphorIconsLight.lock;
  static const IconData verified = PhosphorIconsLight.sealCheck;

  // Đầu danh sách, đầu khung chat
  static const IconData search = PhosphorIconsLight.magnifyingGlass;
  static const IconData addContact = PhosphorIconsLight.userPlus;
  static const IconData addGroup = PhosphorIconsLight.usersThree;
  static const IconData members = PhosphorIconsLight.users;
  static const IconData more = PhosphorIconsLight.dotsThree;
  static const IconData dropdown = PhosphorIconsLight.caretDown;
  static const IconData dropdownFilled = PhosphorIconsFill.caretDown;
  static const IconData compose = PhosphorIconsLight.notePencil;
  static const IconData add = PhosphorIconsLight.plus;
  static const IconData back = PhosphorIconsLight.arrowLeft;
  static const IconData voiceCall = PhosphorIconsLight.phone;
  static const IconData videoCall = PhosphorIconsLight.videoCamera;
  static const IconData info = PhosphorIconsLight.info;
  static const IconData infoActive = PhosphorIconsFill.info;

  // Bảng Info
  static const IconData expand = PhosphorIconsLight.caretDown;
  static const IconData collapse = PhosphorIconsLight.caretUp;
  static const IconData edit = PhosphorIconsLight.pencilSimple;
  static const IconData camera = PhosphorIconsLight.camera;
  static const IconData reminder = PhosphorIconsLight.alarm;
  static const IconData notes = PhosphorIconsLight.note;
  static const IconData close = PhosphorIconsLight.x;
  static const IconData chevronRight = PhosphorIconsLight.caretRight;

  // Dòng danh sách
  static const IconData pinned = PhosphorIconsFill.pushPin;
  static const IconData muted = PhosphorIconsLight.bellSlash;
  static const IconData unmuted = PhosphorIconsLight.bell;
  static const IconData markRead = PhosphorIconsLight.envelopeOpen;
  static const IconData markUnread = PhosphorIconsLight.envelopeSimple;

  // Ô gõ
  static const IconData sticker = PhosphorIconsLight.sticker;
  static const IconData image = PhosphorIconsLight.image;
  static const IconData attachFile = PhosphorIconsLight.paperclip;
  static const IconData textFormat = PhosphorIconsLight.textAa;
  static const IconData emoji = PhosphorIconsLight.smiley;
  static const IconData microphone = PhosphorIconsLight.microphone;
  static const IconData send = PhosphorIconsFill.paperPlaneRight;
  static const IconData delete = PhosphorIconsLight.trash;

  // Nút cạnh bong bóng khi rê chuột (♡ thả cảm xúc, ↪ chuyển tiếp)
  // Menu chuột phải / lớp phủ hành động trên tin.
  static const IconData quote = PhosphorIconsLight.quotes;
  static const IconData copy = PhosphorIconsLight.copy;
  static const IconData download = PhosphorIconsLight.downloadSimple;
  static const IconData folder = PhosphorIconsLight.folderOpen;
  static const IconData saveToStore = PhosphorIconsLight.folderStar;
  static const IconData saveAsSticker = PhosphorIconsLight.smileySticker;
  static const IconData pin = PhosphorIconsLight.pushPin;
  static const IconData unpin = PhosphorIconsLight.pushPinSlash;
  static const IconData bookmark = PhosphorIconsLight.star;
  static const IconData bookmarked = PhosphorIconsFill.star;
  static const IconData selectMultiple = PhosphorIconsLight.checkSquare;
  static const IconData recall = PhosphorIconsLight.arrowCounterClockwise;

  // Trình xem ảnh / video.
  static const IconData previous = PhosphorIconsLight.caretLeft;
  static const IconData next = PhosphorIconsLight.caretRight;
  static const IconData link = PhosphorIconsLight.link;
  static const IconData rotate = PhosphorIconsLight.arrowClockwise;
  static const IconData zoomIn = PhosphorIconsLight.magnifyingGlassPlus;
  static const IconData zoomOut = PhosphorIconsLight.magnifyingGlassMinus;
  static const IconData thumbnails = PhosphorIconsLight.squaresFour;
  static const IconData thumbnailsActive = PhosphorIconsFill.squaresFour;

  static const IconData react = PhosphorIconsLight.heart;
  static const IconData reply = PhosphorIconsLight.arrowBendUpLeft;
  static const IconData forward = PhosphorIconsLight.arrowBendUpRight;

  // Trạng thái tin của mình, cạnh giờ trong bong bóng (✓ / ✓✓ như Viber)
  static const IconData sendingClock = PhosphorIconsLight.clock;
  static const IconData sentTick = PhosphorIconsBold.check;
  static const IconData seenTicks = PhosphorIconsBold.checks;
}
