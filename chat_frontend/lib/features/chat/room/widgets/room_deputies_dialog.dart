import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../data/models/room.dart';
import '../../widgets/avatar_with_presence.dart';
import '../../state/user_presence_state.dart';
import '../../../../l10n/app_localizations.dart';

/// Dialog "Điều chỉnh phó nhóm" theo mẫu Zalo: một ô tìm kiếm, danh sách thành
/// viên người dùng được đổi vai trò (lớp gọi lọc — phó nhóm không thấy phó nhóm
/// khác) với ô tick, và hai nút Huỷ / Xác nhận.
///
/// Đây là thao tác **đặt lại cả tập phó nhóm**, không phải thêm từng người: ai
/// đang là phó nhóm thì vào dialog đã được tick sẵn, bỏ tick nghĩa là gỡ. Nhờ
/// vậy bổ nhiệm hai người và gỡ một người là **một** lần xác nhận, thay vì ba
/// lần thao tác rời rạc.
///
/// Trả về tập userId được chọn khi người dùng bấm "Xác nhận"; `null` khi huỷ
/// hoặc đóng — lớp gọi tự so với tập cũ để biết ai cần bổ nhiệm, ai cần gỡ.
Future<Set<String>?> showRoomDeputiesDialog(
  BuildContext context, {
  required List<RoomMember> candidates,
  required Set<String> currentDeputyIds,
}) {
  return showDialog<Set<String>>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _DeputiesDialog(
      candidates: candidates,
      currentDeputyIds: currentDeputyIds,
    ),
  );
}

class _DeputiesDialog extends ConsumerStatefulWidget {
  const _DeputiesDialog({
    required this.candidates,
    required this.currentDeputyIds,
  });

  final List<RoomMember> candidates;
  final Set<String> currentDeputyIds;

  @override
  ConsumerState<_DeputiesDialog> createState() => _DeputiesDialogState();
}

class _DeputiesDialogState extends ConsumerState<_DeputiesDialog> {
  late final Set<String> _selected = {...widget.currentDeputyIds};
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Chỉ bật "Xác nhận" khi tập chọn khác tập hiện tại — bấm xác nhận mà không
  /// đổi gì thì chỉ tốn một vòng gọi mạng vô ích.
  bool get _hasChanges =>
      _selected.length != widget.currentDeputyIds.length ||
      !_selected.containsAll(widget.currentDeputyIds);

  List<RoomMember> get _visibleCandidates {
    if (_query.isEmpty) return widget.candidates;
    final needle = _query.toLowerCase();
    return widget.candidates
        .where(
          (m) =>
              m.displayName.toLowerCase().contains(needle) ||
              m.username.toLowerCase().contains(needle),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleCandidates;

    return Dialog(
      backgroundColor: AppColors.paneBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _title(context),
            const Divider(height: 1, color: AppColors.divider),
            _searchField(),
            const Divider(height: 1, color: AppColors.divider),
            Flexible(
              child: visible.isEmpty
                  ? _emptyState()
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: visible.length,
                      itemBuilder: (context, index) =>
                          _candidateRow(visible[index]),
                    ),
            ),
            const Divider(height: 1, color: AppColors.divider),
            _actions(context),
          ],
        ),
      ),
    );
  }

  Widget _title(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.adjustDeputies,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            tooltip: AppLocalizations.of(context)!.close,
            icon: const Icon(Icons.close, size: 22),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _searchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: TextField(
        controller: _searchController,
        onChanged: (value) => setState(() => _query = value.trim()),
        decoration: InputDecoration(
          hintText: AppLocalizations.of(context)!.searchMembers,
          prefixIcon: const Icon(
            Icons.search,
            size: 20,
            color: AppColors.textSecondary,
          ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: const BorderSide(color: AppColors.divider),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: const BorderSide(color: AppColors.divider),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: const BorderSide(color: AppColors.brandBlue),
          ),
        ),
      ),
    );
  }

  Widget _candidateRow(RoomMember member) {
    final checked = _selected.contains(member.userId);
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => setState(() {
        if (checked) {
          _selected.remove(member.userId);
        } else {
          _selected.add(member.userId);
        }
      }),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            _RoundCheckbox(checked: checked),
            const SizedBox(width: 16),
            AvatarWithPresence(
              displayName: member.displayName,
              seed: member.userId,
              avatar: member.avatar,
              size: 40,
              isOnline: ref.watch(
                userPresenceProvider.select(
                  (presence) => presence.isOnline(member.userId),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                member.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      child: Text(
        _query.isEmpty
            ? AppLocalizations.of(context)!.deputiesNoMembers
            : AppLocalizations.of(context)!.deputiesNoMatch(_query),
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
      ),
    );
  }

  Widget _actions(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              backgroundColor: AppColors.paneAltBg,
              foregroundColor: AppColors.textPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: Text(
              AppLocalizations.of(context)!.cancel,
              style: TextStyle(fontSize: 15),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: _hasChanges
                ? () => Navigator.of(context).pop(_selected)
                : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              disabledBackgroundColor: AppColors.brandBlue.withValues(
                alpha: 0.4,
              ),
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: Text(
              AppLocalizations.of(context)!.confirm,
              style: TextStyle(fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ô tick tròn kiểu Zalo: viền xám khi trống, nền xanh + dấu check khi chọn.
class _RoundCheckbox extends StatelessWidget {
  const _RoundCheckbox({required this.checked});

  final bool checked;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: checked ? AppColors.brandBlue : Colors.transparent,
        border: Border.all(
          color: checked ? AppColors.brandBlue : AppColors.textSecondary,
          width: 1.5,
        ),
      ),
      child: checked
          ? const Icon(Icons.check, size: 14, color: Colors.white)
          : null,
    );
  }
}
