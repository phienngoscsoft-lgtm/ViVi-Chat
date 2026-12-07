import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/room_repository.dart';
import '../state/conversations_notifier.dart';
import '../../../data/models/user_summary.dart';
import '../../../data/user_repository.dart';
import 'add_members_feedback.dart';
import 'room_state.dart';
import '../info/conversation_info_state.dart';
import '../widgets/avatar_with_presence.dart';
import 'widgets/member_letter_groups.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 014 US2 — Screen thêm thành viên vào nhóm hiện có, UX Zalo:
/// - Máy tính, hoặc Android/iOS ≥900px (`!usesMobileUi`): modal centered ~780×640, backdrop xám
/// - Narrow: fullscreen Scaffold + AppBar
///
/// Cấu trúc body (cả 2 layout):
/// - Header: title "Thêm thành viên" + X close
/// - Search bar pill (debounce 300ms)
/// - List: section "Trò chuyện gần đây" (pre-load recent peers DM) khi search
///   rỗng; kết quả search khi có query.
/// - Existing members HIỂN THỊ với checkbox tick xanh disabled + label
///   "Đã tham gia" (không phải filter ẩn).
/// - Feature 037: người đang chờ duyệt hiện mờ kèm "Đang chờ duyệt", không
///   chọn lại được (FR-008c). Mọi thành viên mở được màn này; server quyết người
///   được chọn vào thẳng hay vào hàng chờ.
/// - Footer: Hủy + Xác nhận (disabled khi 0 user mới được tick).
class RoomAddMembersScreen extends ConsumerStatefulWidget {
  const RoomAddMembersScreen({super.key, required this.roomId});
  final String roomId;

  @override
  ConsumerState<RoomAddMembersScreen> createState() =>
      _RoomAddMembersScreenState();
}

class _RoomAddMembersScreenState extends ConsumerState<RoomAddMembersScreen> {
  static const Duration _debounce = Duration(milliseconds: 300);

  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _timer;
  int _seq = 0;
  String _searchQuery = '';

  bool _loading = false;
  String? _error;
  List<UserSummary> _results = const [];

  final Map<String, UserSummary> _selected = {};
  Set<String> _existingMemberIds = {};
  Set<String> _pendingUserIds = {};
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadExistingMembers();
    _loadPendingRequests();
  }

  Future<void> _loadExistingMembers() async {
    try {
      final members = await ref
          .read(roomRepositoryProvider)
          .listRoomMembers(widget.roomId);
      if (!mounted) return;
      setState(() => _existingMemberIds = members.map((m) => m.userId).toSet());
    } catch (_) {
      /* silent */
    }
  }

  /// Nạp lỗi thì im lặng: chọn lại người đang chờ cũng vô hại — server giữ
  /// nguyên yêu cầu gốc và vẫn báo người đó "đang chờ".
  Future<void> _loadPendingRequests() async {
    try {
      final requests = await ref
          .read(roomRepositoryProvider)
          .listJoinRequests(widget.roomId);
      if (!mounted) return;
      setState(() => _pendingUserIds = requests.map((r) => r.userId).toSet());
    } catch (_) {
      /* silent */
    }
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
    // Member đã trong nhóm / đang chờ duyệt: không cho tick (UI disabled).
    if (_existingMemberIds.contains(u.id) || _pendingUserIds.contains(u.id)) {
      return;
    }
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
    setState(() => _submitting = true);
    try {
      final result = await ref
          .read(roomRepositoryProvider)
          .addRoomMembers(widget.roomId, _selected.keys.toList());
      ref.invalidate(roomMembersProvider(widget.roomId));
      ref.invalidate(roomInfoProvider(widget.roomId));
      ref.invalidate(conversationInfoProvider(widget.roomId));
      ref.read(conversationsProvider.notifier).triggerBackgroundSync();
      if (!mounted) return;
      AppToast.show(context, describeAddMembersResult(result));
      context.pop();
    } catch (e) {
      if (mounted) {
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.addMembersFailed,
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
          final p = c.peerWithAvatar;
          if (p != null && seen.add(p.id)) peers.add(p);
        }
        return peers;
      },
      orElse: () => const <UserSummary>[],
    );

    final wide = !usesMobileUi(context);
    final body = _Body(
      searchCtrl: _searchCtrl,
      searchQuery: _searchQuery,
      onSearchChanged: _onSearchChanged,
      loading: _loading,
      error: _error,
      results: _results,
      recent: recent,
      selectedIds: _selected.keys.toSet(),
      existingMemberIds: _existingMemberIds,
      pendingUserIds: _pendingUserIds,
      onToggle: _toggleSelect,
    );

    if (wide) {
      return Scaffold(
        backgroundColor: Colors.black.withValues(alpha: 0.4),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
            child: Container(
              margin: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.paneBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  _Header(
                    title: AppLocalizations.of(context)!.addMember,
                    onClose: () => context.pop(),
                  ),
                  Expanded(child: body),
                  const Divider(height: 1),
                  _Footer(
                    submitLabel: _submitting
                        ? AppLocalizations.of(context)!.adding
                        : AppLocalizations.of(context)!.confirm,
                    canSubmit: _selected.isNotEmpty && !_submitting,
                    onCancel: () => context.pop(),
                    onSubmit: _submit,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.addMember),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
      ),
      body: body,
      bottomNavigationBar: SafeArea(
        child: _Footer(
          submitLabel: _submitting
              ? AppLocalizations.of(context)!.adding
              : AppLocalizations.of(context)!.confirm,
          canSubmit: _selected.isNotEmpty && !_submitting,
          onCancel: () => context.pop(),
          onSubmit: _submit,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Components
// ═══════════════════════════════════════════════════════════════════════════

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.onClose});
  final String title;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: AppLocalizations.of(context)!.close,
            icon: const Icon(Icons.close, size: 20),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.searchCtrl,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.loading,
    required this.error,
    required this.results,
    required this.recent,
    required this.selectedIds,
    required this.existingMemberIds,
    required this.pendingUserIds,
    required this.onToggle,
  });

  final TextEditingController searchCtrl;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final bool loading;
  final String? error;
  final List<UserSummary> results;
  final List<UserSummary> recent;
  final Set<String> selectedIds;
  final Set<String> existingMemberIds;
  final Set<String> pendingUserIds;
  final ValueChanged<UserSummary> onToggle;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _SearchBar(controller: searchCtrl, onChanged: onSearchChanged),
        Expanded(
          child: _List(
            loading: loading,
            error: error,
            results: results,
            recent: recent,
            searchQuery: searchQuery,
            selectedIds: selectedIds,
            existingMemberIds: existingMemberIds,
            pendingUserIds: pendingUserIds,
            onToggle: onToggle,
          ),
        ),
      ],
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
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
    required this.existingMemberIds,
    required this.pendingUserIds,
    required this.onToggle,
  });

  final bool loading;
  final String? error;
  final List<UserSummary> results;
  final List<UserSummary> recent;
  final String searchQuery;
  final Set<String> selectedIds;
  final Set<String> existingMemberIds;
  final Set<String> pendingUserIds;
  final ValueChanged<UserSummary> onToggle;

  Widget _row(UserSummary u) => _UserRow(
    user: u,
    selected: selectedIds.contains(u.id),
    alreadyMember: existingMemberIds.contains(u.id),
    pendingApproval: pendingUserIds.contains(u.id),
    onTap: () => onToggle(u),
  );

  @override
  Widget build(BuildContext context) {
    if (searchQuery.isEmpty) {
      if (recent.isEmpty) {
        return _Empty(
          message: AppLocalizations.of(context)!.noChatsYetSearchHint,
        );
      }
      // Recent = top 5 mới nhất (recent đã sort theo lastMessage.ts DESC ở
      // caller). A-Z group = TOÀN BỘ peers (kể cả đã trong recent — Zalo
      // chấp nhận duplicate có chủ đích).
      final top5 = recent.take(5).toList();
      final groups = MemberLetterGroups.groupByInitial(recent);
      return ListView(
        children: [
          _SectionHeader(AppLocalizations.of(context)!.recentChats),
          for (final u in top5) _row(u),
          for (final g in groups) ...[
            _LetterHeader(g.letter),
            for (final u in g.members) _row(u),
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
      itemBuilder: (_, i) => _row(results[i]),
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

/// Header section cho mỗi nhóm chữ cái (A, B, …, #). Style nhỏ hơn
/// "Trò chuyện gần đây" — text bold đơn giản, không underline.
class _LetterHeader extends StatelessWidget {
  const _LetterHeader(this.letter);
  final String letter;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        letter,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

/// Row 1 user — checkbox tròn custom + avatar + tên + (subtitle "Đã tham gia"
/// nếu là existing member, "Đang chờ duyệt" nếu đang trong hàng chờ). Click
/// row toggle (trừ hai trường hợp trên — disabled).
class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.selected,
    required this.alreadyMember,
    required this.pendingApproval,
    required this.onTap,
  });

  final UserSummary user;
  final bool selected;
  final bool alreadyMember;
  final bool pendingApproval;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tickedDisplay = alreadyMember || selected;
    final disabled = alreadyMember || pendingApproval;
    final statusLabel = alreadyMember
        ? AppLocalizations.of(context)!.alreadyJoined
        : (pendingApproval
              ? AppLocalizations.of(context)!.pendingApproval
              : null);
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: disabled ? null : onTap,
      hoverColor: disabled ? Colors.transparent : AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            _CheckCircle(selected: tickedDisplay, dimmed: disabled),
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
                      color: disabled
                          ? AppColors.textSecondary.withValues(alpha: 0.7)
                          : AppColors.textPrimary,
                    ),
                  ),
                  if (statusLabel != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        statusLabel,
                        style: const TextStyle(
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

class _Footer extends StatelessWidget {
  const _Footer({
    required this.submitLabel,
    required this.canSubmit,
    required this.onCancel,
    required this.onSubmit,
  });

  final String submitLabel;
  final bool canSubmit;
  final VoidCallback onCancel;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: onCancel,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              backgroundColor: AppColors.paneAltBg,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: canSubmit ? onSubmit : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              disabledBackgroundColor: AppColors.brandBlue.withValues(
                alpha: 0.35,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: Text(submitLabel),
          ),
        ],
      ),
    );
  }
}
