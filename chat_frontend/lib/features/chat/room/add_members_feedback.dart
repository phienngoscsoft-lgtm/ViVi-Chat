import '../../../data/models/add_members_result.dart';
import '../../../core/l10n/current_l10n.dart';

/// Feature 037 — Câu báo cho người vừa thêm thành viên (FR-008b).
///
/// Người thêm không biết trước ai sẽ vào thẳng, ai phải chờ duyệt, nên câu báo
/// phải nói đúng từng phần. Người bị bỏ qua chỉ được nêu số lượng: server cố ý
/// không nói lý do để thành viên thường không dò ra danh sách chặn.
String describeAddMembersResult(AddMembersResult result) {
  final l10n = currentL10n();
  final addedCount = result.added.length;
  final pendingCount = result.pendingUserIds.length;
  final skippedCount = result.skippedUserIds.length;

  final parts = <String>[
    if (addedCount > 0 && pendingCount > 0)
      l10n.addMembersAddedAndPending(addedCount, pendingCount)
    else if (addedCount > 0)
      l10n.addMembersAdded(addedCount)
    else if (pendingCount == 1)
      l10n.addMembersPendingOne
    else if (pendingCount > 1)
      l10n.addMembersPendingMany(pendingCount),
    if (skippedCount > 0) l10n.addMembersSkipped(skippedCount),
  ];
  return parts.join('. ');
}

/// Gộp kết quả của nhiều lần thêm (vd mời một người vào nhiều nhóm) thành một
/// để báo bằng một câu duy nhất.
AddMembersResult combineAddMembersResults(Iterable<AddMembersResult> results) {
  return AddMembersResult(
    added: [for (final r in results) ...r.added],
    pendingUserIds: [for (final r in results) ...r.pendingUserIds],
    skippedUserIds: [for (final r in results) ...r.skippedUserIds],
  );
}
