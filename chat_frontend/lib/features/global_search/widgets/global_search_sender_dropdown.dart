import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../chat/state/conversations_notifier.dart';
import '../../../data/models/avatar.dart';
import '../../../data/models/user_summary.dart';
import '../../../services/auth_storage.dart';
import '../../../l10n/app_localizations.dart';
import '../../chat/widgets/avatar_with_presence.dart';
import '../../profile/profile_state.dart';
import 'sender_filter_dialog.dart' show SenderFilterResult;
import '../../../core/errors/user_facing_error.dart';

class GlobalSearchSenderDropdown extends ConsumerStatefulWidget {
  const GlobalSearchSenderDropdown({
    super.key,
    required this.layerLink,
    required this.selectedSenderId,
    required this.onSelected,
    required this.onClose,
  });

  final LayerLink layerLink;
  final String? selectedSenderId;
  final ValueChanged<SenderFilterResult> onSelected;
  final VoidCallback onClose;

  @override
  ConsumerState<GlobalSearchSenderDropdown> createState() =>
      _GlobalSearchSenderDropdownState();
}

class _GlobalSearchSenderDropdownState
    extends ConsumerState<GlobalSearchSenderDropdown> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _myId;
  String? _myUsername;

  @override
  void initState() {
    super.initState();
    _loadMe();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMe() async {
    final storage = ref.read(authStorageProvider);
    final id = await storage.readUserId();
    final name = await storage.readUsername();
    if (!mounted || id == null) return;
    setState(() {
      _myId = id;
      _myUsername = name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final convs = ref.watch(conversationsProvider);
    final l10n = AppLocalizations.of(context)!;
    final myDisplay = (_myUsername != null && _myUsername!.isNotEmpty)
        ? _myUsername!
        : l10n.senderFilterMe;

    return Stack(
      children: [
        // Opaque gesture detector to dismiss dropdown when tap outside
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onClose,
          ),
        ),
        CompositedTransformFollower(
          link: widget.layerLink,
          showWhenUnlinked: false,
          offset: const Offset(0, 6),
          targetAnchor: Alignment.bottomLeft,
          followerAnchor: Alignment.topLeft,
          child: Material(
            elevation: 8,
            shadowColor: Colors.black26,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 280,
              constraints: const BoxConstraints(maxHeight: 360),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE4E6EB)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Search Box
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) {
                        setState(() {
                          _searchQuery = val.trim().toLowerCase();
                        });
                      },
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF1C1F23),
                      ),
                      decoration: InputDecoration(
                        hintText: l10n.search,
                        hintStyle: const TextStyle(color: Color(0xFF757575)),
                        prefixIcon: const Icon(
                          Icons.search,
                          size: 16,
                          color: Color(0xFF757575),
                        ),
                        suffixIcon: _searchQuery.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(
                                  Icons.clear,
                                  size: 16,
                                  color: Color(0xFF757575),
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {
                                    _searchQuery = '';
                                  });
                                },
                              ),
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFFF1F2F4),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  // Users List
                  Flexible(
                    child: convs.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      error: (e, _) => Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          l10n.failedToLoad(friendlyErrorMessage(e)),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      data: (items) {
                        final peers = <UserSummary>[];
                        final seen = <String>{};
                        for (final c in items) {
                          final p = c.peerWithAvatar;
                          if (p != null && seen.add(p.id)) {
                            // Filter by search query if any
                            if (_searchQuery.isEmpty ||
                                p.displayName.toLowerCase().contains(
                                  _searchQuery,
                                )) {
                              peers.add(p);
                            }
                          }
                        }

                        final showAll =
                            _searchQuery.isEmpty ||
                            l10n.all.toLowerCase().contains(_searchQuery);
                        final showMe =
                            _myId != null &&
                            (_searchQuery.isEmpty ||
                                myDisplay.toLowerCase().contains(
                                  _searchQuery,
                                ) ||
                                l10n.senderFilterMe.toLowerCase().contains(
                                  _searchQuery,
                                ));

                        return ListView(
                          shrinkWrap: true,
                          padding: EdgeInsets.zero,
                          children: [
                            if (showAll)
                              _DropdownTile(
                                label: l10n.all,
                                icon: Icons.public,
                                selected: widget.selectedSenderId == null,
                                onTap: () {
                                  widget.onSelected(SenderFilterResult.cleared);
                                },
                              ),
                            if (showMe && _myId != null)
                              _DropdownTile(
                                label: l10n.senderFilterMeWithDisplay(
                                  myDisplay,
                                ),
                                avatarSeed: _myId,
                                avatarName: myDisplay,
                                avatar: ref
                                    .watch(meProvider)
                                    .valueOrNull
                                    ?.avatar,
                                selected: widget.selectedSenderId == _myId,
                                onTap: () {
                                  widget.onSelected(
                                    SenderFilterResult(
                                      senderId: _myId,
                                      senderDisplayName: l10n
                                          .senderFilterMeWithDisplay(myDisplay),
                                    ),
                                  );
                                },
                              ),
                            if (peers.isNotEmpty && (showAll || showMe))
                              const Divider(
                                height: 1,
                                color: AppColors.divider,
                              ),
                            for (final p in peers)
                              _DropdownTile(
                                label: p.displayName,
                                avatarSeed: p.id,
                                avatarName: p.displayName,
                                avatar: p.avatar,
                                selected: widget.selectedSenderId == p.id,
                                onTap: () {
                                  widget.onSelected(
                                    SenderFilterResult(
                                      senderId: p.id,
                                      senderDisplayName: p.displayName,
                                    ),
                                  );
                                },
                              ),
                            if (!showAll && !showMe && peers.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Center(
                                  child: Text(
                                    l10n.globalSearchEmptyResult,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DropdownTile extends StatelessWidget {
  const _DropdownTile({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.avatarSeed,
    this.avatarName,
    this.avatar,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final String? avatarSeed;
  final String? avatarName;
  final Avatar? avatar;

  @override
  Widget build(BuildContext context) {
    final leading = icon != null
        ? CircleAvatar(
            radius: 14,
            backgroundColor: AppColors.brandBlueSoft,
            child: Icon(icon, size: 14, color: AppColors.brandBlue),
          )
        : AvatarWithPresence(
            displayName: avatarName ?? '',
            seed: avatarSeed ?? '',
            avatar: avatar,
            size: 28,
          );

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: onTap,
      child: Container(
        color: selected ? const Color(0xFFE8F2FF) : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: const Color(0xFF1C1F23),
                ),
              ),
            ),
            if (selected)
              const Icon(Icons.check, size: 16, color: AppColors.brandBlue),
          ],
        ),
      ),
    );
  }
}
