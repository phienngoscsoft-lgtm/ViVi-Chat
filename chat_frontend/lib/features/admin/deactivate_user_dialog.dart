import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/admin_user_repository.dart';
import '../../core/l10n/current_l10n.dart';
import '../../l10n/app_localizations.dart';

/// Kết quả admin chọn trong hộp thoại khoá tài khoản.
///
/// [successorByRoomId] rỗng nghĩa là để server tự chọn người kế nhiệm cho mọi nhóm.
class DeactivateUserDecision {
  const DeactivateUserDecision(this.successorByRoomId);

  final Map<String, String> successorByRoomId;
}

/// Hộp thoại xác nhận khoá tài khoản, kèm chọn người thay làm trưởng nhóm.
///
/// Hiện danh sách nhóm người đó đang làm trưởng vì đây là hệ quả DUY NHẤT của việc
/// khoá mà mở khoá không hoàn tác được — admin phải thấy nó trước khi bấm.
///
/// [ownedRooms] là một [Future] chứ không phải danh sách có sẵn, và đó là chủ ý:
/// hộp thoại phải bật lên NGAY khi admin bấm. Chờ API xong mới mở thì một máy chủ
/// chậm (hoặc chưa có endpoint này) biến thao tác thành mười lăm giây im lặng —
/// người dùng tưởng nút hỏng.
///
/// Trả về `null` khi admin huỷ.
Future<DeactivateUserDecision?> showDeactivateUserDialog({
  required BuildContext context,
  required String displayName,
  required String username,
  required Future<List<OwnedRoom>> ownedRooms,
}) {
  return showDialog<DeactivateUserDecision>(
    context: context,
    builder: (_) => _DeactivateUserDialog(
      displayName: displayName,
      username: username,
      ownedRooms: ownedRooms,
    ),
  );
}

/// Chiều cao còn dùng được sau khi bàn phím ảo chiếm chỗ.
///
/// Không đo bằng `LayoutBuilder`: [AlertDialog] tính intrinsic width của content,
/// mà `LayoutBuilder` không trả lời được câu hỏi đó và sẽ ném ngay lúc layout.
double _usableHeight(BuildContext context) {
  final media = MediaQuery.of(context);
  return media.size.height - media.viewInsets.bottom;
}

class _DeactivateUserDialog extends StatefulWidget {
  const _DeactivateUserDialog({
    required this.displayName,
    required this.username,
    required this.ownedRooms,
  });

  final String displayName;
  final String username;
  final Future<List<OwnedRoom>> ownedRooms;

  @override
  State<_DeactivateUserDialog> createState() => _DeactivateUserDialogState();
}

class _DeactivateUserDialogState extends State<_DeactivateUserDialog> {
  /// roomId → userId đang chọn. Khởi tạo bằng gợi ý của server để admin bấm xác
  /// nhận ngay cũng ra đúng hành vi mặc định.
  final Map<String, String> _successorByRoomId = {};

  List<OwnedRoom> _roomsNeedingSuccessor = const [];
  List<OwnedRoom> _strandedRooms = const [];
  bool _loadingRooms = true;

  /// Không hỏi được server xem họ đang làm trưởng nhóm nào. Phải nói ra: danh
  /// sách trống vì hỏng trông y hệt danh sách trống vì thật sự không có nhóm
  /// nào, mà hai thứ đó dẫn tới hai quyết định khác hẳn nhau của admin.
  bool _roomsUnavailable = false;

  @override
  void initState() {
    super.initState();
    _loadOwnedRooms();
  }

  /// Hỏng thì vẫn cho khoá: server tự chọn người kế nhiệm theo luật mặc định như
  /// trước khi có màn chỉ định này — thà vậy còn hơn chặn admin khoá một tài
  /// khoản đang cần khoá gấp.
  Future<void> _loadOwnedRooms() async {
    List<OwnedRoom> rooms = const [];
    var failed = false;
    try {
      rooms = await widget.ownedRooms;
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _loadingRooms = false;
      _roomsUnavailable = failed;
      _roomsNeedingSuccessor = rooms
          .where((room) => !room.hasNoCandidate)
          .toList();
      _strandedRooms = rooms.where((room) => room.hasNoCandidate).toList();
      for (final room in rooms) {
        if (room.defaultSuccessorId != null) {
          _successorByRoomId[room.roomId] = room.defaultSuccessorId!;
        }
      }
    });
  }

  Future<void> _pickSuccessor(OwnedRoom room) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => _SuccessorPickerDialog(
        room: room,
        selectedUserId: _successorByRoomId[room.roomId],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _successorByRoomId[room.roomId] = picked);
  }

  /// Danh sách nhóm không được ăn hết chỗ: phải chừa cho đoạn cảnh báo phía trên
  /// và hai nút phía dưới, nhất là khi bàn phím ảo đã lấy mất nửa màn hình.
  double _roomListMaxHeight(BuildContext context) {
    return math.min(260, math.max(120, _usableHeight(context) * 0.35));
  }

  SuccessorCandidate? _selectedFor(OwnedRoom room) {
    final userId = _successorByRoomId[room.roomId];
    if (userId == null) return null;
    for (final candidate in room.candidates) {
      if (candidate.userId == userId) return candidate;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        AppLocalizations.of(context)!.adminLockAccountTitle,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: AppColors.textPrimary,
        ),
      ),
      // Bề ngang cố định: nội dung bên trong dài ngắn khác nhau, để hộp thoại tự co
      // theo thì nó nhảy kích thước mỗi lần đổi lựa chọn. Màn hẹp hơn thì AlertDialog
      // tự ép lại, nên không cần tính tay.
      //
      // Cuộn được là bắt buộc, không phải phòng xa: bàn phím ảo lấy mất gần nửa chiều
      // cao, và nội dung cố định sẽ tràn ra đúng dải sọc vàng đen (có test giữ).
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(
                  context,
                )!.adminLockAccountBody(widget.displayName, widget.username),
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textPrimary,
                  height: 1.4,
                ),
              ),
              if (_loadingRooms) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 10),
                    // Expanded: câu này dài hơn bề ngang còn lại trên màn hẹp, để
                    // Text tự co theo nội dung là tràn ngang.
                    Expanded(
                      child: Text(
                        AppLocalizations.of(context)!.adminCheckingOwnedGroups,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (_roomsUnavailable) ...[
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 15,
                      color: AppColors.unreadRed,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        AppLocalizations.of(
                          context,
                        )!.adminCheckOwnedGroupsFailed,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.unreadRed,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (_roomsNeedingSuccessor.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  AppLocalizations.of(
                    context,
                  )!.adminTransferOwnershipCount(_roomsNeedingSuccessor.length),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  AppLocalizations.of(context)!.adminTransferOwnershipHint,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                // Danh sách cuộn trong khung cố định: một người có thể làm trưởng hàng
                // chục nhóm, để hộp thoại dài theo thì nút "Khoá tài khoản" trôi khỏi
                // màn hình và admin phải cuộn mò mới bấm được.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: _roomListMaxHeight(context),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.divider),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Scrollbar(
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: _roomsNeedingSuccessor.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: AppColors.divider),
                        itemBuilder: (context, index) {
                          final room = _roomsNeedingSuccessor[index];
                          return _RoomSuccessorRow(
                            room: room,
                            selected: _selectedFor(room),
                            onTap: () => _pickSuccessor(room),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ],
              if (_strandedRooms.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  AppLocalizations.of(context)!.adminStrandedRooms(
                    _strandedRooms.length,
                    _strandedRooms.map((room) => room.name).join(', '),
                  ),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            AppLocalizations.of(context)!.cancel,
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.unreadRed,
            foregroundColor: Colors.white,
            elevation: 0,
          ),
          onPressed: () => Navigator.of(
            context,
          ).pop(DeactivateUserDecision(Map.of(_successorByRoomId))),
          child: Text(AppLocalizations.of(context)!.adminLockAccount),
        ),
      ],
    );
  }
}

/// Một hàng "nhóm → người sẽ nhận quyền", chạm vào để đổi.
class _RoomSuccessorRow extends StatelessWidget {
  const _RoomSuccessorRow({
    required this.room,
    required this.selected,
    required this.onTap,
  });

  final OwnedRoom room;
  final SuccessorCandidate? selected;
  final VoidCallback onTap;

  /// Tên nhóm hay trùng nhau ("test", "test"), nên kèm vài tên thành viên để admin
  /// phân biệt được mình đang xử nhóm nào.
  String get _roomSubtitle {
    final names = room.candidates.take(3).map((c) => c.displayName).join(', ');
    return currentL10n().adminRoomSubtitle(room.memberCount, names);
  }

  @override
  Widget build(BuildContext context) {
    final successorName =
        selected?.displayName ?? AppLocalizations.of(context)!.adminNotChosen;
    final successorIsLocked = selected != null && !selected!.active;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    room.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _roomSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.arrow_forward,
                        size: 13,
                        color: AppColors.brandBlue,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          successorIsLocked
                              ? AppLocalizations.of(
                                  context,
                                )!.adminSuccessorLocked(successorName)
                              : successorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: successorIsLocked
                                ? AppColors.unreadRed
                                : AppColors.brandBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              AppLocalizations.of(context)!.adminChange,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.brandBlue,
              ),
            ),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

/// Chọn một người trong nhóm làm trưởng nhóm mới. Trả về userId, hoặc `null` khi đóng.
class _SuccessorPickerDialog extends StatefulWidget {
  const _SuccessorPickerDialog({
    required this.room,
    required this.selectedUserId,
  });

  final OwnedRoom room;
  final String? selectedUserId;

  @override
  State<_SuccessorPickerDialog> createState() => _SuccessorPickerDialogState();
}

class _SuccessorPickerDialogState extends State<_SuccessorPickerDialog> {
  /// Dưới ngưỡng này thì mắt quét nhanh hơn gõ, thêm ô tìm kiếm chỉ tổ chật.
  static const int _searchThreshold = 8;

  String _query = '';

  bool get _showSearch => widget.room.candidates.length >= _searchThreshold;

  List<SuccessorCandidate> get _visibleCandidates {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return widget.room.candidates;
    return widget.room.candidates
        .where(
          (candidate) =>
              candidate.displayName.toLowerCase().contains(query) ||
              candidate.username.toLowerCase().contains(query),
        )
        .toList();
  }

  /// Ô tìm kiếm ở trên và nút Đóng ở dưới phải luôn nhìn thấy được; khi bàn phím
  /// lên, danh sách là thứ phải nhường chỗ chứ không phải chúng.
  double _candidateListMaxHeight(BuildContext context) {
    return math.min(320, math.max(140, _usableHeight(context) - 220));
  }

  @override
  Widget build(BuildContext context) {
    final candidates = _visibleCandidates;

    return AlertDialog(
      title: Text(
        AppLocalizations.of(context)!.adminNewOwnerFor(widget.room.name),
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: AppColors.textPrimary,
        ),
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_showSearch) ...[
              TextField(
                autofocus: true,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search, size: 18),
                  hintText: AppLocalizations.of(context)!.adminSearchMember,
                  border: OutlineInputBorder(),
                ),
                style: const TextStyle(fontSize: 13),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 10),
            ],
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: _candidateListMaxHeight(context),
              ),
              child: candidates.isEmpty
                  ? Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        AppLocalizations.of(context)!.adminNoMatch,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  : Scrollbar(
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: candidates.length,
                        itemBuilder: (context, index) => _CandidateTile(
                          candidate: candidates[index],
                          isSelected:
                              candidates[index].userId == widget.selectedUserId,
                          onTap: () => Navigator.of(
                            context,
                          ).pop(candidates[index].userId),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            AppLocalizations.of(context)!.close,
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _CandidateTile extends StatelessWidget {
  const _CandidateTile({
    required this.candidate,
    required this.isSelected,
    required this.onTap,
  });

  final SuccessorCandidate candidate;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Tài khoản đang bị khoá không chọn được: trao nhóm cho họ thì nhóm kẹt y như
    // trước khi chuyển. Vẫn hiện trong danh sách để admin hiểu vì sao thiếu người.
    final isLocked = !candidate.active;

    return ListTile(
      dense: true,
      enabled: !isLocked,
      onTap: isLocked ? null : onTap,
      title: Text(
        candidate.displayName,
        style: TextStyle(
          fontSize: 13,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isLocked ? AppColors.textSecondary : AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        isLocked
            ? AppLocalizations.of(context)!.adminCandidateLocked
            : (candidate.isDeputy
                  ? AppLocalizations.of(context)!.groupAdmin
                  : AppLocalizations.of(context)!.unknownMember),
        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
      ),
      trailing: isSelected
          ? const Icon(Icons.check, size: 18, color: AppColors.brandBlue)
          : null,
    );
  }
}
