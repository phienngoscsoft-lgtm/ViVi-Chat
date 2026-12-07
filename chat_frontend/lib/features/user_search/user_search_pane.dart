import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/user_summary.dart';
import '../../data/user_repository.dart';
import '../chat/widgets/avatar_with_presence.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import '../../core/errors/user_facing_error.dart';

/// Feature 012 — Widget chung cho luồng search-then-pick user. Tách từ
/// `UserSearchScreen` để reuse: route `/search` (mở chat) và `/pick-contact`
/// (deliver contact card) đều consume widget này với callback `onTapUser`
/// khác nhau.
class UserSearchPane extends ConsumerStatefulWidget {
  const UserSearchPane({super.key, required this.onTapUser});

  final ValueChanged<UserSummary> onTapUser;

  @override
  ConsumerState<UserSearchPane> createState() => _UserSearchPaneState();
}

class _UserSearchPaneState extends ConsumerState<UserSearchPane> {
  static const Duration _debounce = Duration(milliseconds: 300);

  final TextEditingController _input = TextEditingController();
  Timer? _debounceTimer;
  int _seq = 0;
  String _lastQuery = '';

  bool _loading = false;
  List<UserSummary> _results = const [];
  String? _error;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _input.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounce, () => _runSearch(value));
  }

  Future<void> _runSearch(String raw) async {
    final q = raw.trim();
    _lastQuery = q;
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
        _error = friendlyErrorMessage(e);
        _results = const [];
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _input,
            autofocus: true,
            decoration: InputDecoration(
              hintText: l10n.searchMemberHint,
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
            ),
            onChanged: _onChanged,
          ),
        ),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    final l10n = AppLocalizations.of(context)!;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(l10n.searchError(_error!), textAlign: TextAlign.center),
        ),
      );
    }
    if (_lastQuery.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(l10n.searchInitialPrompt, textAlign: TextAlign.center),
        ),
      );
    }
    if (_results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            l10n.searchNoResultsFor(_lastQuery),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: _results.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final u = _results[i];
        return ListTile(
          leading: AvatarWithPresence(
            displayName: u.displayName,
            seed: u.id,
            avatar: u.avatar,
            size: 40,
          ),
          title: Text(u.displayName),
          subtitle: Text('@${u.username}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => widget.onTapUser(u),
        );
      },
    );
  }
}
