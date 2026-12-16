import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/message_repository.dart';
import '../../../data/models/avatar.dart';
import '../../../data/models/user_summary.dart';
import '../../profile/profile_state.dart';
import '../info/conversation_info_state.dart';
import '../state/sender_profiles_state.dart';
import 'chat_search_state.dart';
import 'widgets/date_filter_chip.dart';
import 'widgets/search_empty_state.dart';
import 'widgets/search_header.dart';
import 'widgets/search_input.dart';
import 'widgets/search_result_tile.dart';
import 'widgets/sender_filter_chip.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/errors/user_facing_error.dart';

/// Feature 018 — Panel "Tìm kiếm trong trò chuyện" cho DM hiện tại.
///
/// Hiển thị: header (title + nút X) → search input → filter row (Người gửi,
/// Ngày gửi) → tabs Tin nhắn / File → list kết quả với infinite scroll.
///
/// State scope theo [conversationId] (mỗi DM giữ search state riêng để khi
/// đổi DM trong cùng phiên có thể quay lại tiếp tục query — đơn giản và
/// nhất quán với panel info).
class ChatSearchPane extends ConsumerStatefulWidget {
  const ChatSearchPane({
    super.key,
    required this.conversationId,
    required this.peerId,
    required this.myUserId,
  });

  final String conversationId;

  /// Peer id — dùng làm path param khi gọi `/api/chat/dm/{peerId}/search`.
  final String peerId;
  final String myUserId;

  @override
  ConsumerState<ChatSearchPane> createState() => _ChatSearchPaneState();
}

class _ChatSearchPaneState extends ConsumerState<ChatSearchPane> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
      ref.read(chatSearchProvider(widget.peerId).notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncState = ref.watch(chatSearchProvider(widget.peerId));
    final notifier = ref.read(chatSearchProvider(widget.peerId).notifier);
    final state = asyncState.valueOrNull ?? const ChatSearchState();
    final infoAsync = ref.watch(
      conversationInfoProvider(widget.conversationId),
    );
    final peer = infoAsync.valueOrNull?.peer;
    final senderProfiles =
        ref.watch(senderProfilesProvider(widget.conversationId)).valueOrNull ??
        const <String, SenderProfile>{};
    final l10n = AppLocalizations.of(context)!;

    return Container(
      color: AppColors.paneBg,
      child: Column(
        children: [
          SearchPanelHeader(
            onClose: () =>
                ref.read(chatSearchOpenProvider.notifier).state = false,
          ),
          SearchInput(initialQuery: state.query, onChanged: notifier.setQuery),
          _FilterRow(
            state: state,
            senderOptions: buildSenderOptions(
              profiles: senderProfiles,
              myUserId: widget.myUserId,
              myAvatar: ref.watch(meProvider).valueOrNull?.avatar,
              youLabel: l10n.you,
            ),
            onSenderChange: notifier.setSender,
            onDateChange: (r) => notifier.setDateRange(r.from, r.to),
            l10n: l10n,
          ),
          _ScopeTabs(
            scope: state.scope,
            onChange: notifier.setScope,
            l10n: l10n,
          ),
          const Divider(height: 1, color: AppColors.divider),
          Expanded(child: _buildBody(state, peer, l10n)),
        ],
      ),
    );
  }

  Widget _buildBody(
    ChatSearchState state,
    dynamic peer,
    AppLocalizations l10n,
  ) {
    if (state.error != null) {
      return _ErrorView(
        error: state.error!,
        onRetry: () => ref
            .read(chatSearchProvider(widget.peerId).notifier)
            .setQuery(state.query),
        l10n: l10n,
      );
    }
    if (state.isInitial) return const SearchEmptyState();
    if (state.results.isEmpty && !state.loading) {
      return SearchEmptyState(message: l10n.noSearchResults(state.query));
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: state.results.length + (state.loading ? 1 : 0),
      itemBuilder: (context, i) {
        if (i >= state.results.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final hit = state.results[i];
        final isMe = hit.senderId == widget.myUserId;
        final profile = ref
            .watch(senderProfilesProvider(widget.conversationId))
            .profileOf(hit.senderId);
        final label = isMe
            ? l10n.you
            : (profile?.displayName ??
                  (peer is UserSummary ? peer.displayName : hit.senderId));
        return SearchResultTile(
          hit: hit,
          query: state.query,
          senderLabel: label,
          senderSeed: hit.senderId,
          senderAvatar: profile?.avatar,
          onTap: () => _onResultTap(hit),
        );
      },
    );
  }

  void _onResultTap(SearchHit hit) {
    // Đặt highlight ID → ChatScreen subscribe và scroll. Đóng panel để user
    // thấy chat area (giống Zalo).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(highlightedMessageIdProvider.notifier).state =
            MessageHighlight(messageId: hit.messageId, peerId: widget.peerId);
        ref.read(chatSearchOpenProvider.notifier).state = false;
      }
    });
  }
}

/// Danh sách lựa chọn của bộ lọc "Người gửi": "Bạn" đứng đầu, sau đó mọi người
/// khác có thể là người gửi trong hội thoại.
///
/// [profiles] lấy từ [senderProfilesProvider] — với nhóm là danh sách thành
/// viên ĐẦY ĐỦ. Không dùng `topMembers` của info panel: server bản cũ chỉ trả
/// 5 người, nhóm đông sẽ thiếu người trong bộ lọc.
List<SenderOption> buildSenderOptions({
  required Map<String, SenderProfile> profiles,
  required String myUserId,
  required Avatar? myAvatar,
  required String youLabel,
}) {
  return [
    SenderOption(
      id: myUserId,
      label: youLabel,
      avatarSeed: myUserId,
      // Bản đồ hồ sơ chưa tải xong vẫn có ảnh của mình từ meProvider.
      avatar: profiles[myUserId]?.avatar ?? myAvatar,
    ),
    for (final entry in profiles.entries)
      if (entry.key != myUserId)
        SenderOption(
          id: entry.key,
          label: entry.value.displayName,
          avatarSeed: entry.key,
          avatar: entry.value.avatar,
        ),
  ];
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.state,
    required this.senderOptions,
    required this.onSenderChange,
    required this.onDateChange,
    required this.l10n,
  });

  final ChatSearchState state;
  final List<SenderOption> senderOptions;
  final ValueChanged<String?> onSenderChange;
  final ValueChanged<DateFilterRange> onDateChange;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: Row(
        children: [
          Text(
            l10n.filterBy,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: SenderFilterChip(
              options: senderOptions,
              selectedId: state.senderId,
              onSelected: onSenderChange,
            ),
          ),
          const SizedBox(width: 8),
          // Flexible: khi date range filter active → label dài (vd
          // "20/05/2026 – 27/05/2026") sẽ ellipsis thay vì overflow.
          Flexible(
            child: DateFilterChip(
              range: DateFilterRange(state.from, state.to),
              onChanged: onDateChange,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScopeTabs extends StatelessWidget {
  const _ScopeTabs({
    required this.scope,
    required this.onChange,
    required this.l10n,
  });

  final SearchScope scope;
  final ValueChanged<SearchScope> onChange;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _ScopeTab(
          label: l10n.messagesTab,
          active: scope == SearchScope.text,
          onTap: () => onChange(SearchScope.text),
        ),
        _ScopeTab(
          label: l10n.filesTab,
          active: scope == SearchScope.file,
          onTap: () => onChange(SearchScope.file),
        ),
      ],
    );
  }
}

class _ScopeTab extends StatelessWidget {
  const _ScopeTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? AppColors.brandBlue : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? AppColors.brandBlue : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.error,
    required this.onRetry,
    required this.l10n,
  });

  final Object error;
  final VoidCallback onRetry;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.searchError(friendlyErrorMessage(error)),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: onRetry, child: Text(l10n.retry)),
          ],
        ),
      ),
    );
  }
}
