/// Quy tắc chữ thuần của emoticon `:v` — dùng chung cho giao diện chat (vẽ
/// thành biểu tượng, xem `features/chat/emoji/chomp_emoticon.dart`) và cho nơi
/// chỉ hiện được chữ thuần như thông báo của hệ điều hành (`services/`).
///
/// Tin nhắn vẫn lưu nguyên chữ `:v`: thông báo đẩy, bản app cũ và mọi chỗ chỉ
/// hiện chữ thuần vẫn đọc được.
library;

const String chompEmoticonText = ':v';

/// Ký tự đứng thay `:v` trong ô soạn.
///
/// Ô nhập của Flutter tính mỗi `WidgetSpan` là đúng một ký tự, còn `:v` có hai
/// — để nguyên `:v` mà vẽ thành một biểu tượng thì con trỏ và vùng chọn lệch
/// vị trí. Ký tự thuộc vùng Private Use nên không trùng chữ người dùng gõ thật;
/// lúc gửi được đổi lại thành `:v` ([expandChompPlaceholders]).
const String chompEmoticonPlaceholder = '\uE07E';

/// `:v` đứng riêng thành một từ (hai đầu là khoảng trắng hoặc biên chuỗi) —
/// cùng luật ranh giới với bộ đổi emoticon, để `abc:v` vẫn là chữ thường.
const String standaloneChompEmoticonSource = r'(?<![^\s]):v(?![^\s])';

final RegExp standaloneChompEmoticonPattern = RegExp(
  standaloneChompEmoticonSource,
  caseSensitive: false,
);

/// Emoji Unicode gần giống nhất với biểu tượng `:v` (mặt vàng há miệng, hai mắt
/// mở) — dùng ở nơi chỉ hiện được chữ thuần như thông báo của hệ điều hành.
/// Backend dùng cùng emoji cho thông báo đẩy (`MessagePreviewText.forNotification`).
const String chompEmoticonPlainTextEmoji = '😃';

/// Đổi `:v` đứng riêng thành [chompEmoticonPlainTextEmoji] — cho chỗ không vẽ
/// được biểu tượng tự vẽ.
String chompEmoticonsAsPlainTextEmoji(String text) => text.replaceAll(
  standaloneChompEmoticonPattern,
  chompEmoticonPlainTextEmoji,
);

/// Đổi ký tự giữ chỗ trong ô soạn về `:v` — nội dung thật của tin nhắn.
String expandChompPlaceholders(String composerText) =>
    composerText.replaceAll(chompEmoticonPlaceholder, chompEmoticonText);
