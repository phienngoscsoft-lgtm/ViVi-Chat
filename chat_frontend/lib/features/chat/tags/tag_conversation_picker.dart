import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/conversation_summary.dart';
import '../../../l10n/app_localizations.dart';
import '../state/conversations_notifier.dart';
import '../widgets/avatar_with_presence.dart';

/// Feature 028 — chọn hội thoại để gán vào một thẻ (khối "Hội thoại đã gán").
///
/// Trả về danh sách conversationId đã tick, hoặc null nếu người dùng huỷ.
class TagConversationPicker extends ConsumerStatefulWidget {
  const TagConversationPicker({super.key, required this.initialSelection});

  final Set<String> initialSelection;

  static Future<List<String>?> show(
    BuildContext context, {
    required Set<String> initialSelection,
  }) {
    return showDialog<List<String>>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => TagConversationPicker(initialSelection: initialSelection),
    );
  }

  @override
  ConsumerState<TagConversationPicker> createState() =>
      _TagConversationPickerState();
}

class _TagConversationPickerState extends ConsumerState<TagConversationPicker> {
  late final Set<String> _selected = {...widget.initialSelection};
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final conversations =
        ref.watch(conversationsProvider).valueOrNull ?? const [];
    final matches = conversations.where(_matchesQuery).toList();

    return Dialog(
      backgroundColor: AppColors.paneBg,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400, maxHeight: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(l10n),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value.trim()),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 18),
                  hintText: l10n.search,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Text(
                        l10n.searchNoResultsFound,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                  : ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, index) =>
                          _buildRow(matches[index]),
                    ),
            ),
            _buildFooter(l10n),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.selectConversations,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(ConversationSummary conversation) {
    final isChecked = _selected.contains(conversation.conversationId);
    return CheckboxListTile(
      value: isChecked,
      controlAffinity: ListTileControlAffinity.leading,
      onChanged: (checked) {
        setState(() {
          if (checked ?? false) {
            _selected.add(conversation.conversationId);
          } else {
            _selected.remove(conversation.conversationId);
          }
        });
      },
      secondary: AvatarWithPresence(
        displayName: _displayNameOf(conversation),
        seed: conversation.conversationId,
        avatar: conversation.avatar,
        size: 36,
      ),
      title: Text(
        _displayNameOf(conversation),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildFooter(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.hover,
              foregroundColor: AppColors.textPrimary,
              elevation: 0,
            ),
            child: Text(l10n.cancel),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () => Navigator.pop(context, _selected.toList()),
            style: FilledButton.styleFrom(backgroundColor: AppColors.brandBlue),
            child: Text(l10n.doneLabel),
          ),
        ],
      ),
    );
  }

  bool _matchesQuery(ConversationSummary conversation) {
    if (_query.isEmpty) return true;
    return _displayNameOf(
      conversation,
    ).toLowerCase().contains(_query.toLowerCase());
  }

  String _displayNameOf(ConversationSummary conversation) {
    return conversation.isRoom
        ? (conversation.name ?? '')
        : (conversation.peer?.displayName ?? '');
  }
}
