import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../chat/state/bookmarks_notifier.dart';
import '../chat/widgets/add_conversation_modal.dart';
import '../global_search/global_search_state.dart';
import '../../l10n/app_localizations.dart';
import 'widgets/bookmark_list_view.dart';
import '../../core/errors/user_facing_error.dart';

/// Màn hình "Tin đánh dấu" hiển thị ở cột 2 (Zalo PC-style).
class BookmarksSidebarPane extends ConsumerWidget {
  const BookmarksSidebarPane({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(bookmarksProvider);
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      backgroundColor: AppColors.paneBg,
      body: Column(
        children: [
          // Header giống ConversationsHeader nhưng không có tabs
          _buildSearchHeader(context, ref, l10n),
          const Divider(height: 1, color: AppColors.divider),

          // Tiêu đề "Tin đánh dấu"
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Text(
              l10n.bookmarksSidebarTitle,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
          ),

          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => ref.invalidate(bookmarksProvider),
              child: async.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      l10n.toastLoadBookmarksError(friendlyErrorMessage(e)),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                data: (page) {
                  if (page.items.isEmpty) return const _EmptyView();
                  return BookmarkListView(
                    page: page,
                    avatarSize: 38,
                    showDividers: false,
                    highlightPeerId: _currentPeerId(context),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchHeader(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      color: AppColors.paneBg,
      child: Row(
        children: [
          Expanded(
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () {
                  ref.read(searchPaneOpenProvider.notifier).state = true;
                },
                child: AbsorbPointer(
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: l10n.search,
                      prefixIcon: const Icon(
                        Icons.search,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                      isDense: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: l10n.addConversationTooltip,
            icon: const Icon(Icons.person_add_alt, size: 22),
            color: AppColors.textPrimary,
            onPressed: () => AddConversationModal.show(context),
          ),
          IconButton(
            tooltip: l10n.createGroup,
            icon: const Icon(Icons.group_add_outlined, size: 22),
            color: AppColors.textPrimary,
            onPressed: () => context.push('/rooms/new'),
          ),
        ],
      ),
    );
  }

  String? _currentPeerId(BuildContext context) {
    final state = GoRouterState.of(context);
    if (state.matchedLocation.startsWith('/chat/')) {
      return state.pathParameters['peerId'];
    }
    return null;
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListView(
      children: [
        const SizedBox(height: 80),
        const Icon(Icons.star_border, size: 64, color: AppColors.textSecondary),
        const SizedBox(height: 12),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              l10n.noImportantMessages,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
        ),
      ],
    );
  }
}
