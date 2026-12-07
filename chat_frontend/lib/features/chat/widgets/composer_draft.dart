import '../../../services/clipboard_service.dart';
import '../text/composer_mentions.dart';
import '../text/rich_composer/composer_format_state.dart';

/// Nội dung đang soạn dở trong khung soạn tin của một hội thoại.
class ComposerDraft {
  const ComposerDraft({
    required this.text,
    required this.files,
    required this.mentions,
    this.format = ComposerFormatState.empty,
  });

  final String text;
  final List<ClipboardFile> files;

  /// Mention đã chọn từ danh sách gợi ý, vị trí tính trong [text]. Phải đi
  /// cùng [text]: chỉ còn chữ `@Tên` thì lúc gửi không suy lại được đúng người
  /// khi nhóm có hai thành viên trùng tên.
  final List<MentionSpan> mentions;

  /// Feature 040 — định dạng của [text], vị trí tính trong [text] (FR-016).
  final ComposerFormatState format;

  bool get isEmpty => text.isEmpty && files.isEmpty;
}

/// Giữ nháp theo từng hội thoại trong lúc người dùng chuyển qua lại giữa các
/// hội thoại, để chữ và tệp soạn cho người này không đi theo sang người khác.
///
/// Chỉ nằm trong bộ nhớ và sống cùng màn chat sở hữu nó: đăng xuất hay đổi tài
/// khoản là mất, nên nháp không bao giờ lọt sang tài khoản khác.
class ComposerDraftStore {
  final Map<String, ComposerDraft> _draftsByConversation = {};

  /// Lấy nháp ra khỏi kho — mỗi nháp chỉ được trả lại một lần, cho đúng khung
  /// soạn vừa dựng của hội thoại đó.
  ComposerDraft? take(String conversationId) =>
      _draftsByConversation.remove(conversationId);

  void save(String conversationId, ComposerDraft draft) {
    if (draft.isEmpty) {
      _draftsByConversation.remove(conversationId);
      return;
    }
    _draftsByConversation[conversationId] = draft;
  }
}
