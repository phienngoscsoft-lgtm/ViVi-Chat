import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/models/add_members_result.dart';
import '../../../data/room_repository.dart';
import '../room/add_members_feedback.dart';
import '../state/conversations_notifier.dart';
import '../state/conversation_ui_state.dart';
import 'avatar_with_presence.dart';
import '../../../l10n/app_localizations.dart';
import '../tags/tag_filter_chips.dart';
import '../../../core/errors/user_facing_error.dart';

class InviteGroupModal extends ConsumerStatefulWidget {
  const InviteGroupModal({
    super.key,
    required this.contactName,
    required this.contactId,
  });

  final String contactName;
  final String? contactId;

  @override
  ConsumerState<InviteGroupModal> createState() => _InviteGroupModalState();
}

class _InviteGroupModalState extends ConsumerState<InviteGroupModal> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _tagsScrollCtrl = ScrollController();
  String _searchQuery = '';
  String? _selectedTagId;
  final Set<String> _selectedGroupIds = {};
  bool _isLoading = false;

  bool _showLeftArrow = false;
  bool _showRightArrow = false;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      setState(() {
        _searchQuery = _searchCtrl.text.trim();
      });
    });
    _tagsScrollCtrl.addListener(_scrollListener);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollListener();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _tagsScrollCtrl.removeListener(_scrollListener);
    _tagsScrollCtrl.dispose();
    super.dispose();
  }

  void _scrollListener() {
    if (!mounted) return;
    final hasClients = _tagsScrollCtrl.hasClients;
    if (!hasClients) return;

    final offset = _tagsScrollCtrl.offset;
    final maxScroll = _tagsScrollCtrl.position.maxScrollExtent;

    setState(() {
      _showLeftArrow = offset > 5;
      _showRightArrow = maxScroll > 0 && offset < maxScroll - 5;
    });
  }

  void _scrollTagsLeft() {
    if (_tagsScrollCtrl.hasClients) {
      final target = (_tagsScrollCtrl.offset - 100).clamp(
        0.0,
        _tagsScrollCtrl.position.maxScrollExtent,
      );
      _tagsScrollCtrl.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _scrollTagsRight() {
    if (_tagsScrollCtrl.hasClients) {
      final target = (_tagsScrollCtrl.offset + 100).clamp(
        0.0,
        _tagsScrollCtrl.position.maxScrollExtent,
      );
      _tagsScrollCtrl.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final uiState = ref.watch(conversationUiProvider);
    final conversationsAsync = ref.watch(conversationsProvider);

    // Lấy danh sách nhóm thực tế từ database/API
    final List<dynamic> realGroups = [];
    if (conversationsAsync.hasValue) {
      final list = conversationsAsync.value ?? [];
      for (final c in list) {
        if (c.isRoom) {
          realGroups.add(c);
        }
      }
    }

    // Lọc nhóm theo ô tìm kiếm và tag đang chọn
    final filteredGroups = realGroups.where((group) {
      final name = group.name ?? l10n.groupChat;
      final matchesSearch = name.toLowerCase().contains(
        _searchQuery.toLowerCase(),
      );
      if (!matchesSearch) return false;

      if (_selectedTagId == null) return true;
      return group.assignedTagId == _selectedTagId;
    }).toList();

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Container(
        width: 440,
        height: 620,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- Header ---
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.inviteToGroupTitle,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close,
                      color: AppColors.textSecondary,
                      size: 22,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.divider),

            // --- Ô Tìm kiếm nhóm ---
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Container(
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.divider, width: 1.2),
                ),
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: l10n.searchGroupHint,
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                    prefixIcon: const Icon(
                      Icons.search,
                      size: 18,
                      color: AppColors.textSecondary,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),

            // --- Hàng Filter Tags ---
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                height: 32,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: TagFilterChips(
                        scrollController: _tagsScrollCtrl,
                        selectedTagId: _selectedTagId,
                        onChanged: (tagId) =>
                            setState(() => _selectedTagId = tagId),
                        chipHeight: 28,
                      ),
                    ),
                    if (_showLeftArrow)
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.white,
                                Colors.white.withValues(alpha: 0.8),
                                Colors.white.withValues(alpha: 0.0),
                              ],
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                            ),
                          ),
                          child: InkWell(
                            mouseCursor: WidgetStateMouseCursor.clickable,
                            onTap: _scrollTagsLeft,
                            child: Container(
                              margin: const EdgeInsets.only(right: 10),
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black12,
                                    blurRadius: 2,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.chevron_left,
                                size: 16,
                                color: Colors.grey,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_showRightArrow)
                      Positioned(
                        right: 0,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.white.withValues(alpha: 0.0),
                                Colors.white.withValues(alpha: 0.8),
                                Colors.white,
                              ],
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                            ),
                          ),
                          child: InkWell(
                            mouseCursor: WidgetStateMouseCursor.clickable,
                            onTap: _scrollTagsRight,
                            child: Container(
                              margin: const EdgeInsets.only(left: 10),
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black12,
                                    blurRadius: 2,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.chevron_right,
                                size: 16,
                                color: Colors.grey,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.divider),

            Expanded(
              child: filteredGroups.isEmpty
                  ? Center(
                      child: Text(
                        l10n.noMatchingGroup,
                        style: TextStyle(
                          color: Colors.grey.shade500,
                          fontSize: 13,
                        ),
                      ),
                    )
                  : _buildGroupList(filteredGroups, realGroups),
            ),

            const Divider(height: 1, color: AppColors.divider),

            // --- Footer ---
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  // Nút Hủy
                  SizedBox(
                    height: 36,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        backgroundColor: const Color(0xFFF1F2F4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: Text(
                        l10n.cancel,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Nút Mời
                  SizedBox(
                    height: 36,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        backgroundColor: _selectedGroupIds.isEmpty || _isLoading
                            ? AppColors.brandBlue.withOpacity(0.4)
                            : AppColors.brandBlue,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                        elevation: 0,
                      ),
                      onPressed: _selectedGroupIds.isEmpty || _isLoading
                          ? null
                          : () async {
                              final contactId = widget.contactId;
                              if (contactId == null) {
                                Navigator.pop(context);
                                return;
                              }

                              setState(() {
                                _isLoading = true;
                              });

                              final repo = ref.read(roomRepositoryProvider);
                              int successCount = 0;
                              int failCount = 0;
                              String errorMessage = '';
                              final results = <AddMembersResult>[];

                              for (final roomId in _selectedGroupIds) {
                                try {
                                  results.add(
                                    await repo.addRoomMembers(roomId, [
                                      contactId,
                                    ]),
                                  );
                                  successCount++;
                                } catch (e) {
                                  failCount++;
                                  errorMessage = friendlyErrorMessage(e);
                                }
                              }

                              if (context.mounted) {
                                setState(() {
                                  _isLoading = false;
                                });
                                Navigator.pop(context);

                                final combined = combineAddMembersResults(
                                  results,
                                );
                                if (failCount == 0 &&
                                    combined.pendingUserIds.isEmpty &&
                                    combined.skippedUserIds.isEmpty) {
                                  AppToast.show(
                                    context,
                                    l10n.inviteSentTo(widget.contactName),
                                  );
                                } else if (failCount == 0) {
                                  // Feature 037 — nhóm bật phê duyệt: người được
                                  // mời chưa vào ngay, phải nói rõ là đang chờ.
                                  AppToast.show(
                                    context,
                                    describeAddMembersResult(combined),
                                  );
                                } else if (successCount == 0) {
                                  if (errorMessage.contains('NOT_AN_ADMIN')) {
                                    AppToast.show(
                                      context,
                                      l10n.adminPermissionRequired,
                                    );
                                  } else {
                                    AppToast.show(
                                      context,
                                      l10n.inviteToGroupError(errorMessage),
                                    );
                                  }
                                } else {
                                  AppToast.show(
                                    context,
                                    l10n.addedToGroupSuccess(
                                      successCount,
                                      failCount,
                                    ),
                                  );
                                }
                              }
                            },
                      child: _isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              l10n.invite,
                              style: TextStyle(
                                color: _selectedGroupIds.isEmpty
                                    ? Colors.white70
                                    : Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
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

  Widget _buildGroupList(
    List<dynamic> filteredGroups,
    List<dynamic> realGroups,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final showSections = _searchQuery.isEmpty && _selectedTagId == null;

    if (showSections) {
      // Trò chuyện gần đây (Trò chuyện) - tối đa 5 nhóm
      final recentGroups = realGroups.take(5).toList();
      // Toàn bộ nhóm sắp xếp theo bảng chữ cái A-Z
      final alphabeticalGroups = List.from(realGroups)
        ..sort((a, b) {
          final nameA = (a.name ?? l10n.groupChat).toLowerCase();
          final nameB = (b.name ?? l10n.groupChat).toLowerCase();
          return nameA.compareTo(nameB);
        });

      return ListView(
        children: [
          if (recentGroups.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(
                l10n.chatsTab,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            ...recentGroups.map((group) => _buildGroupRow(group)),
          ],
          if (alphabeticalGroups.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                l10n.groupsTab,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            ...alphabeticalGroups.map((group) => _buildGroupRow(group)),
          ],
        ],
      );
    }

    return ListView.builder(
      itemCount: filteredGroups.length,
      itemBuilder: (context, index) {
        return _buildGroupRow(filteredGroups[index]);
      },
    );
  }

  Widget _buildGroupRow(dynamic group) {
    final l10n = AppLocalizations.of(context)!;
    final isChecked = _selectedGroupIds.contains(group.conversationId);
    final name = group.name ?? l10n.groupChat;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () {
        setState(() {
          if (isChecked) {
            _selectedGroupIds.remove(group.conversationId);
          } else {
            _selectedGroupIds.add(group.conversationId);
          }
        });
      },
      hoverColor: AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            // Nút tích tròn Zalo
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isChecked ? AppColors.brandBlue : Colors.white,
                border: isChecked
                    ? null
                    : Border.all(color: Colors.grey.shade300, width: 2),
              ),
              alignment: Alignment.center,
              child: isChecked
                  ? const Icon(Icons.check, color: Colors.white, size: 14)
                  : null,
            ),
            const SizedBox(width: 12),
            // Avatar nhóm ghép 2-4 ảnh hoặc chữ cái fallback
            Stack(
              clipBehavior: Clip.none,
              children: [
                AvatarWithPresence(
                  displayName: name,
                  seed: group.conversationId,
                  avatar: group.avatar,
                  size: 40,
                ),
                if (group.memberCount != null)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${group.memberCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            // Tên nhóm
            Expanded(
              child: Text(
                name,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
