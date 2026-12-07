import 'dart:convert';

/// Hợp đồng IPC giữa cửa sổ chính và cửa sổ xem ảnh riêng trên desktop.
///
/// Mô tả đầy đủ: specs/038-media-viewer-window/contracts/window-ipc.md. Mọi
/// tên phương thức, khoá tham số và mã lỗi nằm ở đây để hai phía không lệch
/// nhau vì một chuỗi gõ sai.
abstract final class MediaWindowProtocol {
  /// Kênh hai chiều — chỉ cửa sổ chính và cửa sổ ảnh đăng ký.
  static const channelName = 'app.novachat/media_viewer_window';

  /// `WindowConfiguration.arguments` của cửa sổ ảnh. Cửa sổ chính có chuỗi rỗng.
  static final windowArguments = jsonEncode({'kind': _windowKind});

  static const _windowKind = 'media_viewer';

  /// Engine đang chạy có phải cửa sổ ảnh hay không, xét theo tham số lúc tạo.
  static bool isMediaViewerWindow(String arguments) {
    if (arguments.isEmpty) return false;
    try {
      final decoded = jsonDecode(arguments);
      return decoded is Map && decoded['kind'] == _windowKind;
    } on FormatException {
      return false;
    }
  }
}

/// Phương thức IPC. Tên gửi đi là `name` của enum.
enum MediaWindowMethod {
  // Chính → phụ
  show,
  reactionsChanged,
  itemsRemoved,
  hide,
  dispose,

  // Phụ → chính
  ready,

  /// Người dùng đóng cửa sổ ảnh (X, Esc). Gửi TRƯỚC khi ẩn để cửa sổ chính kịp
  /// nhận focus — ẩn cửa sổ đang focus mà không có cửa sổ nào nhận thay thì
  /// macOS chuyển sang app khác.
  closedByUser,
  loadPage,
  toggleReaction,
  deleteForMe,
  recall,
  freshUrl,
  share,
  viewOriginalMessage;

  static MediaWindowMethod? byName(String name) {
    for (final method in values) {
      if (method.name == name) return method;
    }
    return null;
  }
}

/// Khoá tham số dùng chung cho mọi phương thức.
abstract final class MediaWindowArg {
  /// Phiên xem ảnh/video (`show`). Có khoá này thì không có [document].
  static const session = 'session';

  /// Phiên xem tài liệu (`show`). Có khoá này thì không có [session].
  static const document = 'document';
  static const sessionId = 'sessionId';
  static const messageId = 'messageId';
  static const messageIds = 'messageIds';
  static const emoji = 'emoji';
  static const beforeMillis = 'beforeMillis';
  static const messageReactions = 'messageReactions';
  static const anchorBounds = 'anchorBounds';
  static const locale = 'locale';
}

/// Mã lỗi host trả về cho cửa sổ ảnh.
abstract final class MediaWindowError {
  /// Yêu cầu của một phiên đã bị thay/đóng — cửa sổ ảnh bỏ qua, không báo.
  static const staleViewerSession = 'STALE_VIEWER_SESSION';

  /// Tài khoản đã đổi trong lúc thao tác — không báo cho người dùng mới.
  static const staleAccount = 'STALE_ACCOUNT';

  /// Hành động hỏng; `message` là câu đã làm sạch, hiện thẳng cho người dùng.
  static const actionFailed = 'ACTION_FAILED';

  /// Người xem đã mất quyền với tệp (rời hội thoại) — trình xem tài liệu hiện
  /// màn "không có quyền" thay vì thử lại.
  static const accessDenied = 'ACCESS_DENIED';
}
