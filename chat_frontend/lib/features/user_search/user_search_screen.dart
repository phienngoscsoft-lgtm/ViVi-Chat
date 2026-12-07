import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/app_localizations.dart';
import 'user_search_pane.dart';

/// Route `/search` (Tìm bạn) — wrap `UserSearchPane` với callback mở chat
/// trực tiếp. Tách phần search logic vào pane chung cho phép feature 012
/// `PickContactScreen` reuse với callback khác.
class UserSearchScreen extends ConsumerWidget {
  const UserSearchScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.addConversation),
      ),
      // `go` thay vì `push`: /search là route root, /chat/:peerId nằm trong
      // ShellRoute. Push → 2 navigator stack cùng key → duplicate. `go`
      // REPLACE → unmount /search, mount shell + chat sạch.
      body: UserSearchPane(
        onTapUser: (u) => context.go('/chat/${u.id}', extra: u.displayName),
      ),
    );
  }
}
