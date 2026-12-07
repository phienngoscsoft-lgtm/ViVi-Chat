import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/user_summary.dart';
import '../../../data/user_repository.dart';
import '../../../services/call_media_service.dart';
import '../../chat/room/widgets/member_letter_groups.dart';
import '../../chat/state/conversations_notifier.dart';
import '../../chat/widgets/avatar_with_presence.dart';
import '../call_controller.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

/// Mở bảng chọn người để mời thêm vào cuộc gọi đang diễn ra (mô hình Zalo).
/// Loại sẵn những người đang trong cuộc gọi.
Future<void> showInviteToCallSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _InviteToCallSheet(),
  );
}

/// Bảng chọn người mời — tìm theo tên/@username, gợi ý "Trò chuyện gần đây",
/// chọn nhiều người. Người đang trong cuộc gọi hiển thị mờ + "Đang trong cuộc
/// gọi" (không cho chọn).
class _InviteToCallSheet extends ConsumerStatefulWidget {
  const _InviteToCallSheet();

  @override
  ConsumerState<_InviteToCallSheet> createState() => _InviteToCallSheetState();
}

class _InviteToCallSheetState extends ConsumerState<_InviteToCallSheet> {
  static const Duration _debounce = Duration(milliseconds: 300);

  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _timer;
  int _seq = 0;
  String _searchQuery = '';

  bool _loading = false;
  String? _error;
  List<UserSummary> _results = const [];

  final Map<String, UserSummary> _selected = {};
  bool _submitting = false;

  /// Id của những người đã ở trong cuộc gọi (identity LiveKit = userId).
  late final Set<String> _inCallIds = _collectInCallIds();

  Set<String> _collectInCallIds() {
    final media = ref.read(callMediaServiceProvider);
    final ids = media.remoteParticipants().map((p) => p.identity).toSet();
    final me = media.localTile();
    if (me != null) ids.add(me.identity);
    return ids;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _timer?.cancel();
    setState(() => _searchQuery = value.trim());
    _timer = Timer(_debounce, () => _runSearch(value));
  }

  Future<void> _runSearch(String raw) async {
    final q = raw.trim();
    if (q.isEmpty) {
      setState(() {
        _results = const [];
        _error = null;
        _loading = false;
      });
      return;
    }
    final mySeq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await ref.read(userRepositoryProvider).search(q);
      if (!mounted || mySeq != _seq) return;
      setState(() {
        _results = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || mySeq != _seq) return;
      setState(() {
        _error = AppLocalizations.of(
          context,
        )!.searchFailed(friendlyErrorMessage(e));
        _loading = false;
      });
    }
  }

  void _toggleSelect(UserSummary u) {
    if (_inCallIds.contains(u.id)) return; // đã trong cuộc gọi
    setState(() {
      if (_selected.containsKey(u.id)) {
        _selected.remove(u.id);
      } else {
        _selected[u.id] = u;
      }
    });
  }

  Future<void> _submit() async {
    if (_selected.isEmpty || _submitting) return;
    final count = _selected.length;
    setState(() => _submitting = true);
    try {
      await ref
          .read(callControllerProvider.notifier)
          .inviteParticipants(_selected.keys.toList());
      if (!mounted) return;
      AppToast.show(
        context,
        AppLocalizations.of(context)!.invitedToCall(count),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.inviteFailed,
        );
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversationsAsync = ref.watch(conversationsProvider);
    final recent = conversationsAsync.maybeWhen(
      data: (items) {
        final peers = <UserSummary>[];
        final seen = <String>{};
        for (final c in items) {
          final p = c.peer;
          if (p != null && seen.add(p.id)) peers.add(p);
        }
        return peers;
      },
      orElse: () => const <UserSummary>[],
    );

    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    final height = MediaQuery.of(context).size.height * 0.75;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets),
      child: Container(
        height: height,
        decoration: const BoxDecoration(
          color: AppColors.paneBg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  AppLocalizations.of(context)!.addPeopleToCall,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
            _SearchBar(controller: _searchCtrl, onChanged: _onSearchChanged),
            Expanded(
              child: _List(
                loading: _loading,
                error: _error,
                results: _results,
                recent: recent,
                searchQuery: _searchQuery,
                selectedIds: _selected.keys.toSet(),
                inCallIds: _inCallIds,
                onToggle: _toggleSelect,
              ),
            ),
            const Divider(height: 1),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _selected.isNotEmpty && !_submitting
                        ? _submit
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brandBlue,
                      disabledBackgroundColor: AppColors.brandBlue.withValues(
                        alpha: 0.35,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(
                      _submitting
                          ? AppLocalizations.of(context)!.inviting
                          : _selected.isEmpty
                          ? AppLocalizations.of(context)!.inviteAction
                          : AppLocalizations.of(
                              context,
                            )!.inviteCount(_selected.length),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search, size: 20),
          hintText: AppLocalizations.of(context)!.searchMemberHint,
          hintStyle: const TextStyle(color: AppColors.textSecondary),
          filled: true,
          fillColor: AppColors.paneAltBg,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 0,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: const BorderSide(color: AppColors.brandBlue, width: 1),
          ),
          isDense: true,
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({
    required this.loading,
    required this.error,
    required this.results,
    required this.recent,
    required this.searchQuery,
    required this.selectedIds,
    required this.inCallIds,
    required this.onToggle,
  });

  final bool loading;
  final String? error;
  final List<UserSummary> results;
  final List<UserSummary> recent;
  final String searchQuery;
  final Set<String> selectedIds;
  final Set<String> inCallIds;
  final ValueChanged<UserSummary> onToggle;

  @override
  Widget build(BuildContext context) {
    if (searchQuery.isEmpty) {
      if (recent.isEmpty) {
        return _Empty(message: AppLocalizations.of(context)!.inviteSearchHint);
      }
      final groups = MemberLetterGroups.groupByInitial(recent);
      return ListView(
        children: [
          _SectionHeader(AppLocalizations.of(context)!.recentChats),
          for (final u in recent.take(5))
            _UserRow(
              user: u,
              selected: selectedIds.contains(u.id),
              inCall: inCallIds.contains(u.id),
              onTap: () => onToggle(u),
            ),
          for (final g in groups) ...[
            _SectionHeader(g.letter),
            for (final u in g.members)
              _UserRow(
                user: u,
                selected: selectedIds.contains(u.id),
                inCall: inCallIds.contains(u.id),
                onTap: () => onToggle(u),
              ),
          ],
          const SizedBox(height: 16),
        ],
      );
    }
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            error!,
            style: const TextStyle(color: AppColors.unreadRed),
          ),
        ),
      );
    }
    if (results.isEmpty) {
      return _Empty(
        message: AppLocalizations.of(context)!.contactNoMatch(searchQuery),
      );
    }
    return ListView.builder(
      itemCount: results.length,
      itemBuilder: (_, i) {
        final u = results[i];
        return _UserRow(
          user: u,
          selected: selectedIds.contains(u.id),
          inCall: inCallIds.contains(u.id),
          onTap: () => onToggle(u),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.label);
  final String label;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

/// Row 1 user — checkbox tròn + avatar + tên; người đang trong cuộc gọi bị làm
/// mờ + subtitle "Đang trong cuộc gọi" và không cho chọn.
class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.selected,
    required this.inCall,
    required this.onTap,
  });

  final UserSummary user;
  final bool selected;
  final bool inCall;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tickedDisplay = inCall || selected;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: inCall ? null : onTap,
      hoverColor: inCall ? Colors.transparent : AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            _CheckCircle(selected: tickedDisplay, dimmed: inCall),
            const SizedBox(width: 12),
            AvatarWithPresence(
              displayName: user.displayName,
              seed: user.id,
              avatar: user.avatar,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: inCall
                          ? AppColors.textSecondary.withValues(alpha: 0.7)
                          : AppColors.textPrimary,
                    ),
                  ),
                  if (inCall)
                    Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Text(
                        AppLocalizations.of(context)!.callOngoingTitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckCircle extends StatelessWidget {
  const _CheckCircle({required this.selected, this.dimmed = false});
  final bool selected;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final activeColor = dimmed ? AppColors.textSecondary : AppColors.brandBlue;
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? activeColor : Colors.transparent,
        border: Border.all(
          color: selected ? activeColor : AppColors.textSecondary,
          width: 1.5,
        ),
      ),
      child: selected
          ? const Icon(Icons.check, size: 14, color: Colors.white)
          : null,
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      ),
    );
  }
}
