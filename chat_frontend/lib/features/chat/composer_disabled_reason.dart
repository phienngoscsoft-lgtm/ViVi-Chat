/// Lý do khung soạn tin bị khoá trong một hội thoại.
///
/// Tách khỏi `chat_screen.dart` vì luật này hợp từ hai nguồn độc lập — cài đặt
/// quyền gửi của nhóm và trạng thái tài khoản đối phương — và thứ tự ưu tiên
/// giữa chúng là thứ dễ sai lặng lẽ khi màn chat lớn dần.
library;

import '../../core/l10n/current_l10n.dart';

String get peerDeactivatedComposerReason =>
    currentL10n().peerDeactivatedComposerReason;

String get roomLockedComposerReason => currentL10n().roomLockedComposerReason;

/// Câu giải thích hiện dưới ô soạn, hoặc `null` khi gõ được bình thường.
///
/// [peerActive] chỉ có nghĩa với DM; kho cá nhân ([isSelfStore]) và nhóm
/// ([isRoom]) không có "đối phương" nên bỏ qua.
///
/// Tài khoản bị khoá xét TRƯỚC quyền gửi trong nhóm: người dùng không có cách
/// nào tự gỡ nó, còn nhóm đang khoá thì trưởng nhóm mở lại được — nói cái gỡ
/// được trong khi cái không gỡ được mới là rào chắn thật là chỉ sai đường.
String? composerDisabledReason({
  required bool isRoom,
  required bool isSelfStore,
  required bool peerActive,
  required bool canSendInRoom,
}) {
  final isDirectMessage = !isRoom && !isSelfStore;
  if (isDirectMessage && !peerActive) return peerDeactivatedComposerReason;
  if (!canSendInRoom) return roomLockedComposerReason;
  return null;
}
