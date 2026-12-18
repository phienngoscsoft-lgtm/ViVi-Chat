import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../data/room_repository.dart';
import '../../../../data/models/room.dart';
import '../../../../data/models/avatar.dart';
import '../../../../services/auth_storage.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../global_search/widgets/sender_filter_dialog.dart'
    show SenderFilterResult;
import '../../../profile/profile_state.dart';
import '../../widgets/avatar_with_presence.dart';
import '../conversation_info_state.dart';
import '../../../../core/errors/user_facing_error.dart';

final storageRoomMembersProvider = FutureProvider.family
    .autoDispose<List<RoomMember>, String>((ref, roomId) {
      return ref.watch(roomRepositoryProvider).listRoomMembers(roomId);
    });

class StorageSenderDropdown extends ConsumerStatefulWidget {
  const StorageSenderDropdown({
    super.key,
    required this.layerLink,
    required this.conversationId,
    required this.selectedSenderId,
    required this.onSelected,
    required this.onClose,
  });

  final LayerLink layerLink;
  final String conversationId;
  final String? selectedSenderId;
  final ValueChanged<SenderFilterResult> onSelected;
  final VoidCallback onClose;

  @override
  ConsumerState<StorageSenderDropdown> createState() =>
      _StorageSenderDropdownState();
}

class _StorageSenderDropdownState extends ConsumerState<StorageSenderDropdown> {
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
    final l10n = AppLocalizations.of(context)!;
    final infoAsync = ref.watch(
      conversationInfoProvider(widget.conversationId),
    );
    final myDisplay = (_myUsername != null && _myUsername!.isNotEmpty)
        ? _myUsername!
        : l10n.senderFilterMe;

    return Stack(
      children: [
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
              child: infoAsync.when(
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
                data: (info) {
                  final isRoom = info.isRoom;

                  if (isRoom) {
                    final membersAsync = ref.watch(
                      storageRoomMembersProvider(widget.conversationId),
                    );
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Search Box (Chỉ hiện cho Group khi nhiều người)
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
                              hintStyle: const TextStyle(
                                color: Color(0xFF757575),
                              ),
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
                        Flexible(
                          child: membersAsync.when(
                            loading: () => const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                            error: (err, _) => Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                l10n.failedToLoad(friendlyErrorMessage(err)),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            data: (members) {
                              final filteredMembers = members.where((m) {
                                return _searchQuery.isEmpty ||
                                    m.displayName.toLowerCase().contains(
                                      _searchQuery,
                                    );
                              }).toList();

                              final showAll =
                                  _searchQuery.isEmpty ||
                                  l10n.all.toLowerCase().contains(_searchQuery);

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
                                        widget.onSelected(
                                          SenderFilterResult.cleared,
                                        );
                                      },
                                    ),
                                  if (filteredMembers.isNotEmpty && showAll)
                                    const Divider(
                                      height: 1,
                                      color: AppColors.divider,
                                    ),
                                  for (final m in filteredMembers)
                                    _DropdownTile(
                                      label: m.userId == _myId
                                          ? l10n.senderFilterMeWithDisplay(
                                              myDisplay,
                                            )
                                          : m.displayName,
                                      avatarSeed: m.userId,
                                      avatarName: m.displayName,
                                      avatar: m.avatar,
                                      selected:
                                          widget.selectedSenderId == m.userId,
                                      onTap: () {
                                        widget.onSelected(
                                          SenderFilterResult(
                                            senderId: m.userId,
                                            senderDisplayName: m.userId == _myId
                                                ? l10n.senderFilterMeWithDisplay(
                                                    myDisplay,
                                                  )
                                                : m.displayName,
                                          ),
                                        );
                                      },
                                    ),
                                  if (!showAll && filteredMembers.isEmpty)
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
                    );
                  } else {
                    // DM: Chỉ hiện Tôi và Bạn (Peer)
                    final peer = info.peer;
                    final showAll = _searchQuery.isEmpty;
                    return ListView(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      children: [
                        _DropdownTile(
                          label: l10n.all,
                          icon: Icons.public,
                          selected: widget.selectedSenderId == null,
                          onTap: () {
                            widget.onSelected(SenderFilterResult.cleared);
                          },
                        ),
                        if (_myId != null)
                          _DropdownTile(
                            label: l10n.senderFilterMeWithDisplay(myDisplay),
                            avatarSeed: _myId,
                            avatarName: myDisplay,
                            avatar: ref.watch(meProvider).valueOrNull?.avatar,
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
                        if (peer != null)
                          _DropdownTile(
                            label: peer.displayName,
                            avatarSeed: peer.id,
                            avatarName: peer.displayName,
                            avatar: peer.avatar,
                            selected: widget.selectedSenderId == peer.id,
                            onTap: () {
                              widget.onSelected(
                                SenderFilterResult(
                                  senderId: peer.id,
                                  senderDisplayName: peer.displayName,
                                ),
                              );
                            },
                          ),
                      ],
                    );
                  }
                },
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
