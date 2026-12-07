import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../profile/avatar_edit_flow.dart';
import '../../../data/avatar_repository.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../state/conversations_notifier.dart';
import '../../../data/models/user_summary.dart';
import '../../../data/user_repository.dart';
import '../state/conversation_ui_state.dart';
import '../tags/tag_filter_chips.dart';
import '../widgets/avatar_with_presence.dart';
import 'room_state.dart';
import 'widgets/member_letter_groups.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/errors/user_facing_error.dart';

/// Feature 014 — Màn hình tạo nhóm chat, UX layout Zalo:
/// - Máy tính, hoặc Android/iOS ≥900px (`!usesMobileUi`): modal centered ~900×720, 2 cột (list trái + panel
///   "Đã chọn" phải cố định, counter X/100), footer cố định 2 nút (Hủy / Tạo).
/// - Narrow layout: fullscreen Scaffold + AppBar, chips selected hiển thị
///   trên cùng (cuộn ngang).
///
/// Pre-load "Trò chuyện gần đây" từ [conversationsProvider] (DM peers).
/// Search realtime debounce 300ms qua [userRepositoryProvider.search]. Khi
/// search rỗng → list recent peers; khi có query → list kết quả search.
///
/// [seedPeerId] (optional query param từ DM info panel): tự động pre-select
/// peer này (nếu nằm trong recent peers — backend chưa có endpoint lookup
/// user theo id công khai).
class CreateRoomScreen extends ConsumerStatefulWidget {
  const CreateRoomScreen({
    super.key,
    this.seedPeerId,
    this.seedMemberIds = const [],
  });

  /// Single seed (vd từ DM info panel "Tạo nhóm" — pre-select peer hiện tại).
  final String? seedPeerId;

  /// Multi seed (vd từ "Copy nhóm" — pre-select toàn bộ members trừ caller).
  final List<String> seedMemberIds;

  @override
  ConsumerState<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends ConsumerState<CreateRoomScreen> {
  static const Duration _debounce = Duration(milliseconds: 300);
  static const int _maxMembers = 99; // 99 others + creator = 100 tổng

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchTimer;
  int _searchSeq = 0;
  String _searchQuery = '';
  Uint8List? _avatarBytes;

  bool _searchLoading = false;
  String? _searchError;
  List<UserSummary> _searchResults = const [];

  /// Người đã chọn — dedupe theo id + giữ thứ tự insert.
  final Map<String, UserSummary> _selected = {};

  /// Đã apply seedPeerId vào _selected hay chưa (chỉ làm 1 lần khi recent
  /// peers sẵn sàng).
  bool _seedApplied = false;

  String? _selectedTagId;
  final ScrollController _tagsScrollCtrl = ScrollController();

  @override
  void dispose() {
    _searchTimer?.cancel();
    _nameCtrl.dispose();
    _searchCtrl.dispose();
    _tagsScrollCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchTimer?.cancel();
    setState(() => _searchQuery = value.trim());
    _searchTimer = Timer(_debounce, () => _runSearch(value));
  }

  Future<void> _runSearch(String raw) async {
    final q = raw.trim();
    if (q.isEmpty) {
      setState(() {
        _searchResults = const [];
        _searchError = null;
        _searchLoading = false;
      });
      return;
    }
    final mySeq = ++_searchSeq;
    setState(() {
      _searchLoading = true;
      _searchError = null;
    });
    try {
      final items = await ref.read(userRepositoryProvider).search(q);
      if (!mounted || mySeq != _searchSeq) return;
      setState(() {
        _searchResults = items;
        _searchLoading = false;
      });
    } catch (e) {
      if (!mounted || mySeq != _searchSeq) return;
      setState(() {
        _searchError = AppLocalizations.of(
          context,
        )!.searchFailed(friendlyErrorMessage(e));
        _searchLoading = false;
      });
    }
  }

  void _toggleSelect(UserSummary u) {
    setState(() {
      if (_selected.containsKey(u.id)) {
        _selected.remove(u.id);
      } else {
        if (_selected.length >= _maxMembers) {
          AppToast.show(
            context,
            AppLocalizations.of(context)!.groupMaxMembers(_maxMembers + 1),
          );
          return;
        }
        _selected[u.id] = u;
      }
    });
  }

  /// Tự pre-select seed (seedPeerId single + seedMemberIds multi) 1 lần khi
  /// recent peers load xong. Chỉ áp dụng được cho id nằm trong recent vì
  /// repo chưa có endpoint findById public — id ngoài recent bị skip silently.
  void _maybeApplySeed(List<UserSummary> recent) {
    if (_seedApplied) return;
    final ids = <String>{
      if (widget.seedPeerId != null && widget.seedPeerId!.isNotEmpty)
        widget.seedPeerId!,
      ...widget.seedMemberIds.where((id) => id.isNotEmpty),
    };
    if (ids.isEmpty) {
      _seedApplied = true;
      return;
    }
    final toAdd = <UserSummary>[];
    for (final p in recent) {
      if (ids.contains(p.id)) toAdd.add(p);
    }
    _seedApplied = true;
    if (toAdd.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        for (final u in toAdd) {
          _selected.putIfAbsent(u.id, () => u);
        }
      });
    });
  }

  bool get _canSubmit => _selected.length >= 2; // ≥3 total với creator

  void _showAvatarPicker() {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogCtx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Material(
            color: AppColors.paneBg,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: AvatarEditFlow(
              currentAvatar: null,
              currentAvatarBytes: _avatarBytes,
              headerTitle: AppLocalizations.of(context)!.groupAvatar,
              emptyStateText: AppLocalizations.of(context)!.groupNoAvatar,
              deleteConfirmTitle: AppLocalizations.of(
                context,
              )!.groupAvatarDeleteTitle,
              deleteConfirmMessage: AppLocalizations.of(
                context,
              )!.groupAvatarDeleteBody,
              onUpload: (bytes) async {
                setState(() {
                  _avatarBytes = bytes;
                });
              },
              onDelete: () async {
                setState(() {
                  _avatarBytes = null;
                });
              },
              onClose: () => Navigator.of(dialogCtx).pop(),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    final name = _nameCtrl.text.trim();
    final memberIds = _selected.keys.toList();
    final clientRoomId =
        '${DateTime.now().microsecondsSinceEpoch}_${memberIds.first.hashCode}';

    try {
      final room = await ref
          .read(createRoomControllerProvider.notifier)
          .submit(
            name: name.isEmpty ? null : name,
            memberIds: memberIds,
            clientRoomId: clientRoomId,
          );

      if (_avatarBytes != null) {
        try {
          final avatar = await ref
              .read(avatarRepositoryProvider)
              .uploadRoomAvatar(
                roomId: room.id,
                bytes: _avatarBytes!,
                filename: 'avatar.png',
              );
          // Cập nhật avatar vào danh sách hội thoại NGAY từ response, không phụ
          // thuộc re-fetch (có thể chậm/lỗi mạng khiến avatar không hiện).
          ref
              .read(conversationsProvider.notifier)
              .upsertRoomConversation(room.copyWith(avatar: avatar));
          await ref
              .read(conversationsProvider.notifier)
              .triggerBackgroundSync();
        } catch (uploadErr) {
          // Group đã tạo thành công nhưng đặt ảnh thất bại — phải báo cho người
          // dùng thay vì nuốt lỗi, nếu không họ tưởng ảnh đã được lưu.
          debugPrint('Upload group avatar failed: $uploadErr');
          if (mounted) {
            AppToast.show(
              context,
              AppLocalizations.of(context)!.groupCreatedAvatarFailed,
            );
          }
        }
      }

      if (!mounted) return;
      context.go('/chat/${room.id}');
    } catch (e) {
      if (!mounted) return;
      AppToast.show(
        context,
        AppLocalizations.of(
          context,
        )!.createGroupFailed(friendlyErrorMessage(e)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversationsAsync = ref.watch(conversationsProvider);
    final uiState = ref.watch(conversationUiProvider);
    final recent = conversationsAsync.maybeWhen(
      data: (items) {
        final peers = <UserSummary>[];
        final seen = <String>{};
        for (final c in items) {
          final p = c.peerWithAvatar;
          if (p != null && seen.add(p.id)) {
            if (_selectedTagId != null && c.assignedTagId != _selectedTagId) {
              continue;
            }
            peers.add(
              UserSummary(
                id: p.id,
                username: p.username,
                displayName: p.displayName,
                avatar: p.avatar,
              ),
            );
          }
        }
        _maybeApplySeed(peers);
        return peers;
      },
      orElse: () => const <UserSummary>[],
    );

    final submitState = ref.watch(createRoomControllerProvider);
    final isSubmitting = submitState.isLoading;
    final wide = !usesMobileUi(context);

    if (wide) {
      return _WideLayout(
        nameCtrl: _nameCtrl,
        searchCtrl: _searchCtrl,
        onSearchChanged: _onSearchChanged,
        searchQuery: _searchQuery,
        searchLoading: _searchLoading,
        searchError: _searchError,
        searchResults: _searchResults,
        recent: recent,
        selected: _selected,
        onToggle: _toggleSelect,
        canSubmit: _canSubmit,
        isSubmitting: isSubmitting,
        onSubmit: _submit,
        onCancel: () => context.pop(),
        selectedTagId: _selectedTagId,
        onTagChanged: (tagId) => setState(() => _selectedTagId = tagId),
        tagsScrollCtrl: _tagsScrollCtrl,
        avatarBytes: _avatarBytes,
        onAvatarTap: _showAvatarPicker,
      );
    }
    return _NarrowLayout(
      nameCtrl: _nameCtrl,
      searchCtrl: _searchCtrl,
      onSearchChanged: _onSearchChanged,
      searchQuery: _searchQuery,
      searchLoading: _searchLoading,
      searchError: _searchError,
      searchResults: _searchResults,
      recent: recent,
      selected: _selected,
      onToggle: _toggleSelect,
      canSubmit: _canSubmit,
      isSubmitting: isSubmitting,
      onSubmit: _submit,
      onCancel: () => context.pop(),
      selectedTagId: _selectedTagId,
      onTagChanged: (tagId) => setState(() => _selectedTagId = tagId),
      tagsScrollCtrl: _tagsScrollCtrl,
      avatarBytes: _avatarBytes,
      onAvatarTap: _showAvatarPicker,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// WIDE LAYOUT — modal centered, 2 cột (list trái + selected panel phải).
// ═══════════════════════════════════════════════════════════════════════════

class _WideLayout extends StatelessWidget {
  const _WideLayout({
    required this.nameCtrl,
    required this.searchCtrl,
    required this.onSearchChanged,
    required this.searchQuery,
    required this.searchLoading,
    required this.searchError,
    required this.searchResults,
    required this.recent,
    required this.selected,
    required this.onToggle,
    required this.canSubmit,
    required this.isSubmitting,
    required this.onSubmit,
    required this.onCancel,
    required this.selectedTagId,
    required this.onTagChanged,
    required this.tagsScrollCtrl,
    required this.avatarBytes,
    required this.onAvatarTap,
  });

  final TextEditingController nameCtrl;
  final TextEditingController searchCtrl;
  final ValueChanged<String> onSearchChanged;
  final String searchQuery;
  final bool searchLoading;
  final String? searchError;
  final List<UserSummary> searchResults;
  final List<UserSummary> recent;
  final Map<String, UserSummary> selected;
  final ValueChanged<UserSummary> onToggle;
  final bool canSubmit;
  final bool isSubmitting;
  final VoidCallback onSubmit;
  final VoidCallback onCancel;
  final String? selectedTagId;
  final ValueChanged<String?> onTagChanged;
  final ScrollController tagsScrollCtrl;
  final Uint8List? avatarBytes;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: 0.4),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 550, maxHeight: 680),
          child: Container(
            margin: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.paneBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                _Header(onClose: onCancel),
                _NameRow(
                  controller: nameCtrl,
                  avatarBytes: avatarBytes,
                  onAvatarTap: onAvatarTap,
                ),
                const Divider(height: 1),
                _SearchBar(controller: searchCtrl, onChanged: onSearchChanged),
                _ClassificationTagsRow(
                  selectedTagId: selectedTagId,
                  onTagChanged: onTagChanged,
                  scrollController: tagsScrollCtrl,
                ),
                const Divider(height: 1),
                Expanded(
                  child: selected.isEmpty
                      ? _MemberList(
                          searchQuery: searchQuery,
                          searchLoading: searchLoading,
                          searchError: searchError,
                          searchResults: searchResults,
                          recent: recent,
                          selectedIds: selected.keys.toSet(),
                          onToggle: onToggle,
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 11,
                              child: _MemberList(
                                searchQuery: searchQuery,
                                searchLoading: searchLoading,
                                searchError: searchError,
                                searchResults: searchResults,
                                recent: recent,
                                selectedIds: selected.keys.toSet(),
                                onToggle: onToggle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 8,
                              child: _RightSelectedPanel(
                                selected: selected.values.toList(),
                                onRemove: onToggle,
                              ),
                            ),
                          ],
                        ),
                ),
                const Divider(height: 1),
                _Footer(
                  canSubmit: canSubmit,
                  isSubmitting: isSubmitting,
                  onCancel: onCancel,
                  onSubmit: onSubmit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// NARROW LAYOUT — fullscreen, chips trên cùng, list dưới.
// ═══════════════════════════════════════════════════════════════════════════

class _NarrowLayout extends StatelessWidget {
  const _NarrowLayout({
    required this.nameCtrl,
    required this.searchCtrl,
    required this.onSearchChanged,
    required this.searchQuery,
    required this.searchLoading,
    required this.searchError,
    required this.searchResults,
    required this.recent,
    required this.selected,
    required this.onToggle,
    required this.canSubmit,
    required this.isSubmitting,
    required this.onSubmit,
    required this.onCancel,
    required this.selectedTagId,
    required this.onTagChanged,
    required this.tagsScrollCtrl,
    required this.avatarBytes,
    required this.onAvatarTap,
  });

  final TextEditingController nameCtrl;
  final TextEditingController searchCtrl;
  final ValueChanged<String> onSearchChanged;
  final String searchQuery;
  final bool searchLoading;
  final String? searchError;
  final List<UserSummary> searchResults;
  final List<UserSummary> recent;
  final Map<String, UserSummary> selected;
  final ValueChanged<UserSummary> onToggle;
  final bool canSubmit;
  final bool isSubmitting;
  final VoidCallback onSubmit;
  final VoidCallback onCancel;
  final String? selectedTagId;
  final ValueChanged<String?> onTagChanged;
  final ScrollController tagsScrollCtrl;
  final Uint8List? avatarBytes;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.createGroup),
        leading: IconButton(icon: const Icon(Icons.close), onPressed: onCancel),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: AppColors.divider),
        ),
      ),
      body: Column(
        children: [
          _NameRow(
            controller: nameCtrl,
            avatarBytes: avatarBytes,
            onAvatarTap: onAvatarTap,
          ),
          if (selected.isNotEmpty)
            _SelectedChipsRow(
              selected: selected.values.toList(),
              onRemove: onToggle,
            ),
          const Divider(height: 1),
          _SearchBar(controller: searchCtrl, onChanged: onSearchChanged),
          _ClassificationTagsRow(
            selectedTagId: selectedTagId,
            onTagChanged: onTagChanged,
            scrollController: tagsScrollCtrl,
          ),
          const Divider(height: 1),
          Expanded(
            child: _MemberList(
              searchQuery: searchQuery,
              searchLoading: searchLoading,
              searchError: searchError,
              searchResults: searchResults,
              recent: recent,
              selectedIds: selected.keys.toSet(),
              onToggle: onToggle,
            ),
          ),
          const Divider(height: 1),
          _Footer(
            canSubmit: canSubmit,
            isSubmitting: isSubmitting,
            onCancel: onCancel,
            onSubmit: onSubmit,
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// SHARED COMPONENTS
// ═══════════════════════════════════════════════════════════════════════════

class _Header extends StatelessWidget {
  const _Header({required this.onClose});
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
            AppLocalizations.of(context)!.createGroup,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            tooltip: AppLocalizations.of(context)!.close,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

/// Avatar nhóm placeholder (camera icon) + TextField tên nhóm cùng hàng.
class _NameRow extends StatelessWidget {
  const _NameRow({
    required this.controller,
    required this.avatarBytes,
    required this.onAvatarTap,
  });
  final TextEditingController controller;
  final Uint8List? avatarBytes;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _AvatarPlaceholder(onTap: onAvatarTap, avatarBytes: avatarBytes),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: controller,
              maxLength: 100,
              decoration: InputDecoration(
                hintText: AppLocalizations.of(context)!.groupNameHint,
                hintStyle: const TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w400,
                ),
                border: UnderlineInputBorder(
                  borderSide: BorderSide(color: AppColors.divider, width: 1),
                ),
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: AppColors.divider, width: 1),
                ),
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                    color: AppColors.brandBlue,
                    width: 1.5,
                  ),
                ),
                counterText: '',
              ),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

class _AvatarPlaceholder extends StatelessWidget {
  const _AvatarPlaceholder({required this.onTap, required this.avatarBytes});
  final VoidCallback onTap;
  final Uint8List? avatarBytes;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      borderRadius: BorderRadius.circular(40),
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: AppColors.paneAltBg,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.divider, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: avatarBytes != null
            ? Image.memory(avatarBytes!, fit: BoxFit.cover)
            : const Icon(
                Icons.camera_alt_outlined,
                size: 22,
                color: AppColors.textSecondary,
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
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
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

/// List members:
/// - Khi search rỗng: section "Trò chuyện gần đây" với recent peers.
/// - Khi có query: kết quả search realtime.
class _MemberList extends StatelessWidget {
  const _MemberList({
    required this.searchQuery,
    required this.searchLoading,
    required this.searchError,
    required this.searchResults,
    required this.recent,
    required this.selectedIds,
    required this.onToggle,
  });

  final String searchQuery;
  final bool searchLoading;
  final String? searchError;
  final List<UserSummary> searchResults;
  final List<UserSummary> recent;
  final Set<String> selectedIds;
  final ValueChanged<UserSummary> onToggle;

  @override
  Widget build(BuildContext context) {
    if (searchQuery.isEmpty) {
      if (recent.isEmpty) {
        return _EmptyState(
          message: AppLocalizations.of(context)!.noRecentChatsToGroup,
        );
      }
      // Recent = top 5 mới nhất; A-Z = toàn bộ peers grouped theo chữ cái
      // đầu (style Zalo — duplicate giữa Recent và A-Z chấp nhận được).
      final top5 = recent.take(5).toList();
      final groups = MemberLetterGroups.groupByInitial(recent);
      return ListView(
        children: [
          _SectionHeader(AppLocalizations.of(context)!.recentChats),
          for (final u in top5)
            _UserRow(
              user: u,
              selected: selectedIds.contains(u.id),
              onTap: () => onToggle(u),
            ),
          for (final g in groups) ...[
            _SectionHeader(g.letter),
            for (final u in g.members)
              _UserRow(
                user: u,
                selected: selectedIds.contains(u.id),
                onTap: () => onToggle(u),
              ),
          ],
          const SizedBox(height: 16),
        ],
      );
    }
    // Search mode
    if (searchLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (searchError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            searchError!,
            style: const TextStyle(color: AppColors.unreadRed),
          ),
        ),
      );
    }
    if (searchResults.isEmpty) {
      return _EmptyState(
        message: AppLocalizations.of(context)!.noMembersFound(searchQuery),
      );
    }
    return ListView.builder(
      itemCount: searchResults.length,
      itemBuilder: (_, i) {
        final u = searchResults[i];
        return _UserRow(
          user: u,
          selected: selectedIds.contains(u.id),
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

/// Row 1 user trong list — checkbox tròn custom (style Zalo) + avatar + tên.
/// Click cả row để toggle (không chỉ checkbox).
class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.selected,
    required this.onTap,
  });

  final UserSummary user;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      hoverColor: AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            _CheckCircle(selected: selected),
            const SizedBox(width: 12),
            AvatarWithPresence(
              displayName: user.displayName,
              seed: user.id,
              avatar: user.avatar,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                user.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Checkbox tròn theo style Zalo: outline xám khi chưa chọn, filled xanh
/// với check trắng khi đã chọn.
class _CheckCircle extends StatelessWidget {
  const _CheckCircle({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.brandBlue : Colors.transparent,
        border: Border.all(
          color: selected ? AppColors.brandBlue : AppColors.textSecondary,
          width: 1.5,
        ),
      ),
      child: selected
          ? const Icon(Icons.check, size: 14, color: Colors.white)
          : null,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});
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

class _SelectedChip extends StatelessWidget {
  const _SelectedChip({required this.user, required this.onRemove});
  final UserSummary user;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      decoration: BoxDecoration(
        color: AppColors.brandBlue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AvatarWithPresence(
            displayName: user.displayName,
            seed: user.id,
            avatar: user.avatar,
            size: 24,
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 80),
            child: Text(
              user.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            iconSize: 16,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
            icon: const Icon(Icons.close, color: AppColors.textSecondary),
            onPressed: onRemove,
            tooltip: AppLocalizations.of(context)!.deselectTooltip,
          ),
        ],
      ),
    );
  }
}

/// Row chips selected cho narrow layout (cuộn ngang, hiện trên cùng).
class _SelectedChipsRow extends StatelessWidget {
  const _SelectedChipsRow({required this.selected, required this.onRemove});
  final List<UserSummary> selected;
  final ValueChanged<UserSummary> onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          Text(
            '${selected.length + 1}/100',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.brandBlue,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final u in selected) ...[
                    _SelectedChip(user: u, onRemove: () => onRemove(u)),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.canSubmit,
    required this.isSubmitting,
    required this.onCancel,
    required this.onSubmit,
  });

  final bool canSubmit;
  final bool isSubmitting;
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
            onPressed: isSubmitting ? null : onCancel,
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
            onPressed: (canSubmit && !isSubmitting) ? onSubmit : null,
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
            child: Text(
              isSubmitting
                  ? AppLocalizations.of(context)!.creating
                  : AppLocalizations.of(context)!.createGroup,
            ),
          ),
        ],
      ),
    );
  }
}

class _RightSelectedPanel extends StatelessWidget {
  const _RightSelectedPanel({required this.selected, required this.onRemove});
  final List<UserSummary> selected;
  final ValueChanged<UserSummary> onRemove;

  static const int _maxTotal = 100;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.divider, width: 1),
        borderRadius: BorderRadius.circular(6),
      ),
      margin: const EdgeInsets.fromLTRB(0, 12, 16, 12),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                AppLocalizations.of(context)!.selected,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.brandBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${selected.length + 1}/$_maxTotal',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.brandBlue,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.separated(
              itemCount: selected.length,
              separatorBuilder: (_, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final u = selected[index];
                return _RightSelectedChip(user: u, onRemove: () => onRemove(u));
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RightSelectedChip extends StatelessWidget {
  const _RightSelectedChip({required this.user, required this.onRemove});
  final UserSummary user;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.brandBlue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          AvatarWithPresence(
            displayName: user.displayName,
            seed: user.id,
            avatar: user.avatar,
            size: 24,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              user.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 4),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onRemove,
              behavior: HitTestBehavior.opaque,
              child: const Icon(
                Icons.cancel,
                size: 18,
                color: AppColors.brandBlue,
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class _ClassificationTagsRow extends StatefulWidget {
  const _ClassificationTagsRow({
    required this.selectedTagId,
    required this.onTagChanged,
    required this.scrollController,
  });

  final String? selectedTagId;
  final ValueChanged<String?> onTagChanged;
  final ScrollController scrollController;

  @override
  State<_ClassificationTagsRow> createState() => _ClassificationTagsRowState();
}

class _ClassificationTagsRowState extends State<_ClassificationTagsRow> {
  bool _showLeftArrow = false;
  bool _showRightArrow = false;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_scrollListener);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollListener();
    });
  }

  @override
  void didUpdateWidget(_ClassificationTagsRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_scrollListener);
      widget.scrollController.addListener(_scrollListener);
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollListener());
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_scrollListener);
    super.dispose();
  }

  void _scrollListener() {
    if (!mounted) return;
    final hasClients = widget.scrollController.hasClients;
    if (!hasClients) return;

    final offset = widget.scrollController.offset;
    final maxScroll = widget.scrollController.position.maxScrollExtent;

    setState(() {
      _showLeftArrow = offset > 5;
      _showRightArrow = maxScroll > 0 && offset < maxScroll - 5;
    });
  }

  void _scrollLeft() {
    if (widget.scrollController.hasClients) {
      final target = (widget.scrollController.offset - 100).clamp(
        0.0,
        widget.scrollController.position.maxScrollExtent,
      );
      widget.scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _scrollRight() {
    if (widget.scrollController.hasClients) {
      final target = (widget.scrollController.offset + 100).clamp(
        0.0,
        widget.scrollController.position.maxScrollExtent,
      );
      widget.scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SizedBox(
        height: 28,
        child: Stack(
          children: [
            Positioned.fill(
              child: TagFilterChips(
                scrollController: widget.scrollController,
                selectedTagId: widget.selectedTagId,
                onChanged: widget.onTagChanged,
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
                    onTap: _scrollLeft,
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      width: 20,
                      height: 20,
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
                        size: 14,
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
                    onTap: _scrollRight,
                    child: Container(
                      margin: const EdgeInsets.only(left: 8),
                      width: 20,
                      height: 20,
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
                        size: 14,
                        color: Colors.grey,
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
