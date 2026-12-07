import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/user_summary.dart';
import '../../../data/user_repository.dart';
import '../room/widgets/member_letter_groups.dart';
import '../state/conversations_notifier.dart';
import '../widgets/avatar_with_presence.dart';
import '../../../l10n/app_localizations.dart';

/// Feature — Modal "Chia sẻ danh thiếp" (Zalo-style). Danh sách mặc định lấy từ
/// các cuộc hội thoại (người đã từng nhắn), nhóm theo chữ cái A/B/C; có ô tìm
/// kiếm để tìm thêm người khác. Chọn 1 người (radio) rồi bấm "Chia sẻ danh
/// thiếp" → trả về [UserSummary] qua `Navigator.pop`.
class ShareNameCardModal extends ConsumerStatefulWidget {
  const ShareNameCardModal({super.key});

  /// Mở modal, trả về user được chọn (hoặc null nếu huỷ).
  static Future<UserSummary?> show(BuildContext context) {
    return showDialog<UserSummary>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => const ShareNameCardModal(),
    );
  }

  @override
  ConsumerState<ShareNameCardModal> createState() => _ShareNameCardModalState();
}

class _ShareNameCardModalState extends ConsumerState<ShareNameCardModal> {
  static const Duration _debounce = Duration(milliseconds: 300);

  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounceTimer;
  int _seq = 0;

  String _query = '';
  bool _loading = false;
  String? _error;
  List<UserSummary> _results = const [];

  UserSummary? _selected;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounceTimer?.cancel();
    final q = value.trim();
    setState(() => _query = q);
    if (q.isEmpty) {
      setState(() {
        _results = const [];
        _error = null;
        _loading = false;
      });
      return;
    }
    _debounceTimer = Timer(_debounce, () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await ref.read(userRepositoryProvider).search(q);
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = AppLocalizations.of(context)!.contactSearchFailed;
        _loading = false;
      });
    }
  }

  void _select(UserSummary user) => setState(() => _selected = user);

  List<UserSummary> _contactsFromConversations() {
    final conversationsAsync = ref.watch(conversationsProvider);
    return conversationsAsync.maybeWhen(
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
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(context),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: _searchField(),
            ),
            Expanded(child: _list()),
            const Divider(height: 1),
            _footer(context),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 10, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.shareContact,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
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
    return TextField(
      controller: _searchCtrl,
      onChanged: _onSearchChanged,
      decoration: InputDecoration(
        hintText: AppLocalizations.of(context)!.contactSearchHint,
        prefixIcon: const Icon(Icons.search, size: 20),
        filled: true,
        fillColor: AppColors.paneAltBg,
        contentPadding: const EdgeInsets.symmetric(vertical: 4),
        isDense: true,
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
      ),
    );
  }

  Widget _list() {
    if (_query.isEmpty) {
      final contacts = _contactsFromConversations();
      if (contacts.isEmpty) {
        return _empty(AppLocalizations.of(context)!.contactEmpty);
      }
      final groups = MemberLetterGroups.groupByInitial(contacts);
      return ListView(
        padding: const EdgeInsets.only(bottom: 12),
        children: [
          for (final g in groups) ...[
            _letterHeader(g.letter),
            for (final u in g.members) _userRow(u),
          ],
        ],
      );
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _empty(_error!);
    }
    if (_results.isEmpty) {
      return _empty(AppLocalizations.of(context)!.contactNoMatch(_query));
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: _results.length,
      itemBuilder: (_, i) => _userRow(_results[i]),
    );
  }

  Widget _letterHeader(String letter) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 4),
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

  Widget _userRow(UserSummary user) {
    final selected = _selected?.id == user.id;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => _select(user),
      hoverColor: AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? AppColors.brandBlue : AppColors.textSecondary,
              size: 22,
            ),
            const SizedBox(width: 12),
            AvatarWithPresence(
              displayName: user.displayName,
              seed: user.id,
              avatar: user.avatar,
              size: 44,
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
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '@${user.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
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

  Widget _empty(String message) {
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

  Widget _footer(BuildContext context) {
    final canShare = _selected != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              disabledBackgroundColor: AppColors.brandBlue.withValues(
                alpha: 0.4,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            onPressed: canShare
                ? () => Navigator.of(context).pop(_selected)
                : null,
            child: Text(AppLocalizations.of(context)!.shareContact),
          ),
        ],
      ),
    );
  }
}
