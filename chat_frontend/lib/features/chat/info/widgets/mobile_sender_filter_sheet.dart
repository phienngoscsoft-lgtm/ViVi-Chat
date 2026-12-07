import '../../../../core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../services/auth_storage.dart';
import '../../../profile/profile_state.dart';
import '../../widgets/avatar_with_presence.dart';
import '../conversation_info_state.dart';
import 'storage_sender_dropdown.dart' show storageRoomMembersProvider;
import '../../../../core/errors/user_facing_error.dart';

// ─── Bottom Sheets Cho Mobile ───────────────────────────────────────────

class MobileSenderFilterSheet extends ConsumerStatefulWidget {
  const MobileSenderFilterSheet({
    super.key,
    required this.conversationId,
    required this.selectedSenderId,
    required this.onSelected,
  });

  final String conversationId;
  final String? selectedSenderId;
  final Function(String? id, String? name) onSelected;

  @override
  ConsumerState<MobileSenderFilterSheet> createState() =>
      _MobileSenderFilterSheetState();
}

class _MobileSenderFilterSheetState
    extends ConsumerState<MobileSenderFilterSheet> {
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

    return Container(
      height: MediaQuery.of(context).size.height * 0.7,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        children: [
          // Thanh kéo (Drag handle)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header kèm ô tìm kiếm
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Color(0xFF5F6368)),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.brandBlue,
                        width: 1.5,
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        const Icon(Icons.search, color: Colors.grey, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (val) {
                              setState(() {
                                _searchQuery = val.trim().toLowerCase();
                              });
                            },
                            decoration: const InputDecoration(
                              hintText: 'Search sender',
                              hintStyle: TextStyle(
                                color: Color(0xFF757575),
                                fontSize: 14,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF1C1F23),
                            ),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              _searchController.clear();
                              setState(() {
                                _searchQuery = '';
                              });
                            },
                            child: const Icon(
                              Icons.clear,
                              color: Colors.grey,
                              size: 18,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: infoAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text(l10n.failedToLoad(friendlyErrorMessage(e))),
              ),
              data: (info) {
                final isRoom = info.isRoom;
                if (isRoom) {
                  final membersAsync = ref.watch(
                    storageRoomMembersProvider(widget.conversationId),
                  );
                  return membersAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (err, _) => Center(
                      child: Text(l10n.failedToLoad(friendlyErrorMessage(err))),
                    ),
                    data: (members) {
                      final filteredMembers = members.where((m) {
                        return _searchQuery.isEmpty ||
                            m.displayName.toLowerCase().contains(_searchQuery);
                      }).toList();

                      final showAll =
                          _searchQuery.isEmpty ||
                          'all'.contains(_searchQuery) ||
                          l10n.all.toLowerCase().contains(_searchQuery);

                      return ListView(
                        children: [
                          if (showAll)
                            ListTile(
                              leading: const CircleAvatar(
                                radius: 16,
                                backgroundColor: Color(0xFFE5F2FF),
                                child: Icon(
                                  Icons.public,
                                  size: 16,
                                  color: AppColors.brandBlue,
                                ),
                              ),
                              title: const Text(
                                'All senders',
                                style: TextStyle(fontSize: 15),
                              ),
                              trailing: widget.selectedSenderId == null
                                  ? const Icon(
                                      Icons.check,
                                      color: AppColors.brandBlue,
                                    )
                                  : null,
                              onTap: () {
                                widget.onSelected(null, null);
                                Navigator.pop(context);
                              },
                            ),
                          for (final m in filteredMembers)
                            ListTile(
                              leading: AvatarWithPresence(
                                displayName: m.displayName,
                                seed: m.userId,
                                avatar: m.avatar,
                                size: 32,
                              ),
                              title: Text(
                                m.userId == _myId
                                    ? l10n.senderFilterMeWithDisplay(myDisplay)
                                    : m.displayName,
                                style: const TextStyle(fontSize: 15),
                              ),
                              trailing: widget.selectedSenderId == m.userId
                                  ? const Icon(
                                      Icons.check,
                                      color: AppColors.brandBlue,
                                    )
                                  : null,
                              onTap: () {
                                final dispName = m.userId == _myId
                                    ? l10n.senderFilterMeWithDisplay(myDisplay)
                                    : m.displayName;
                                widget.onSelected(m.userId, dispName);
                                Navigator.pop(context);
                              },
                            ),
                        ],
                      );
                    },
                  );
                } else {
                  // DM
                  final peer = info.peer;
                  return ListView(
                    children: [
                      ListTile(
                        leading: const CircleAvatar(
                          radius: 16,
                          backgroundColor: Color(0xFFE5F2FF),
                          child: Icon(
                            Icons.public,
                            size: 16,
                            color: AppColors.brandBlue,
                          ),
                        ),
                        title: const Text(
                          'All senders',
                          style: TextStyle(fontSize: 15),
                        ),
                        trailing: widget.selectedSenderId == null
                            ? const Icon(
                                Icons.check,
                                color: AppColors.brandBlue,
                              )
                            : null,
                        onTap: () {
                          widget.onSelected(null, null);
                          Navigator.pop(context);
                        },
                      ),
                      if (_myId != null)
                        ListTile(
                          leading: AvatarWithPresence(
                            displayName: myDisplay,
                            seed: _myId ?? '',
                            avatar: ref.watch(meProvider).valueOrNull?.avatar,
                            size: 32,
                          ),
                          title: Text(
                            l10n.senderFilterMeWithDisplay(myDisplay),
                            style: const TextStyle(fontSize: 15),
                          ),
                          trailing: widget.selectedSenderId == _myId
                              ? const Icon(
                                  Icons.check,
                                  color: AppColors.brandBlue,
                                )
                              : null,
                          onTap: () {
                            final dispName = l10n.senderFilterMeWithDisplay(
                              myDisplay,
                            );
                            widget.onSelected(_myId, dispName);
                            Navigator.pop(context);
                          },
                        ),
                      if (peer != null)
                        ListTile(
                          leading: AvatarWithPresence(
                            displayName: peer.displayName,
                            seed: peer.id,
                            avatar: peer.avatar,
                            size: 32,
                          ),
                          title: Text(
                            peer.displayName,
                            style: const TextStyle(fontSize: 15),
                          ),
                          trailing: widget.selectedSenderId == peer.id
                              ? const Icon(
                                  Icons.check,
                                  color: AppColors.brandBlue,
                                )
                              : null,
                          onTap: () {
                            widget.onSelected(peer.id, peer.displayName);
                            Navigator.pop(context);
                          },
                        ),
                    ],
                  );
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
