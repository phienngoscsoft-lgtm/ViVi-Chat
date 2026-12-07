import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../../../core/widgets/app_toast.dart';
import '../../../../data/message_repository.dart';
import '../../state/conversations_notifier.dart';
import '../../../../data/user_repository.dart';
import '../../../../data/models/user_summary.dart';
import '../../../../data/models/conversation_summary.dart';
import '../../../../data/models/forward_request.dart';
import '../../widgets/avatar_with_presence.dart';
import '../../../../core/errors/user_facing_error.dart';
import '../../../../l10n/app_localizations.dart';

/// Màn hình Chia sẻ tài nguyên (Share) phong cách Zalo Mobile.
/// Hiển thị danh sách cuộc trò chuyện gần đây kèm checkbox chọn,
/// hộp xem trước các tệp chia sẻ ở đáy và ô nhập tin nhắn gửi kèm.
class StorageShareScreen extends ConsumerStatefulWidget {
  const StorageShareScreen({
    super.key,
    required this.messageIds,
    required this.fileType,
    required this.count,
    this.previewUrl,
  });

  final List<String> messageIds;
  final String fileType; // "photo" | "file" | "link" | "voice"
  final int count;
  final String? previewUrl;

  @override
  ConsumerState<StorageShareScreen> createState() => _StorageShareScreenState();
}

class _StorageShareScreenState extends ConsumerState<StorageShareScreen> {
  final Set<String> _selectedConversationIds = {};
  final Set<String> _selectedUserIds = {};
  final _messageController = TextEditingController();
  String _searchQuery = '';
  bool _isSending = false;

  List<UserSummary> _searchedUsers = [];
  bool _isSearchingUsers = false;
  Timer? _debounce;

  @override
  void dispose() {
    _messageController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _toggleSelect(String conversationId) {
    setState(() {
      if (_selectedConversationIds.contains(conversationId)) {
        _selectedConversationIds.remove(conversationId);
      } else {
        _selectedConversationIds.add(conversationId);
      }
    });
  }

  void _toggleSelectUser(String userId) {
    setState(() {
      if (_selectedUserIds.contains(userId)) {
        _selectedUserIds.remove(userId);
      } else {
        _selectedUserIds.add(userId);
      }
    });
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (query.isEmpty) {
        setState(() {
          _searchedUsers = [];
          _isSearchingUsers = false;
        });
        return;
      }
      setState(() {
        _isSearchingUsers = true;
      });
      try {
        final results = await ref.read(userRepositoryProvider).search(query);
        if (mounted) {
          setState(() {
            _searchedUsers = results;
            _isSearchingUsers = false;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _isSearchingUsers = false;
          });
        }
      }
    });
  }

  Future<void> _sendShare() async {
    if ((_selectedConversationIds.isEmpty && _selectedUserIds.isEmpty) ||
        _isSending) {
      return;
    }
    setState(() => _isSending = true);

    try {
      final repo = ref.read(messageRepositoryProvider);

      final conversations = ref.read(conversationsProvider).valueOrNull ?? [];
      final recipientUserIds = <String>[];

      for (final convId in _selectedConversationIds) {
        final conv = conversations.firstWhere(
          (c) => c.conversationId == convId,
        );
        if (conv.peer != null) {
          recipientUserIds.add(conv.peer!.id);
        }
      }

      for (final userId in _selectedUserIds) {
        if (!recipientUserIds.contains(userId)) {
          recipientUserIds.add(userId);
        }
      }

      if (recipientUserIds.isNotEmpty) {
        final request = ForwardRequest(
          messageIds: widget.messageIds,
          recipientUserIds: recipientUserIds,
          clientBatchId: 'share-${DateTime.now().microsecondsSinceEpoch}',
        );
        await repo.forward(request);

        // Gửi tin nhắn văn bản kèm theo (nếu có nhập) đến từng người nhận
        final extraText = _messageController.text.trim();
        if (extraText.isNotEmpty) {
          for (final recipientId in recipientUserIds) {
            try {
              await repo.sendDm(recipientId, extraText);
            } catch (e) {
              debugPrint('Failed to send extra message to $recipientId: $e');
            }
          }
        }
      }

      if (!mounted) return;
      AppToast.show(context, AppLocalizations.of(context)!.shareSuccess);
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      showErrorToast(
        context,
        e,
        action: AppLocalizations.of(context)!.shareFailedAction,
      );
    }
  }

  String _getFileTypeLabel() {
    final count = widget.count;
    switch (widget.fileType) {
      case 'photo':
        return count == 1 ? '1 photo' : '$count photos';
      case 'file':
        return count == 1 ? '1 file' : '$count files';
      case 'link':
        return count == 1 ? '1 link' : '$count links';
      case 'voice':
        return count == 1 ? '1 voice' : '$count voices';
      default:
        return count == 1 ? '1 item' : '$count items';
    }
  }

  Widget _buildPreviewThumbnail() {
    final hasImage = widget.fileType == 'photo' && widget.previewUrl != null;

    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F2F4),
        borderRadius: BorderRadius.circular(6),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasImage)
            CachedNetworkImage(
              imageUrl: widget.previewUrl!,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) =>
                  const Icon(Icons.image, color: Colors.grey),
            )
          else
            Icon(
              widget.fileType == 'file'
                  ? Icons.insert_drive_file_outlined
                  : widget.fileType == 'link'
                  ? Icons.link_outlined
                  : Icons.mic_none_outlined,
              color: const Color(0xFF007AFF),
              size: 24,
            ),
          if (widget.fileType == 'photo')
            Positioned(
              top: 2,
              left: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.6),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: const Text(
                  'HD',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildConversationTile(ConversationSummary c) {
    final isSelected = _selectedConversationIds.contains(c.conversationId);
    final displayName = c.isRoom
        ? (c.name ?? '(Group)')
        : (c.peer?.displayName ?? '');
    final avatarSeed = c.isRoom ? c.conversationId : (c.peer?.id ?? '');

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => _toggleSelect(c.conversationId),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            // Checkbox tròn bên trái
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? const Color(0xFF007AFF)
                    : Colors.transparent,
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF007AFF)
                      : const Color(0xFFC7C7CC),
                  width: 1.5,
                ),
              ),
              child: isSelected
                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            // Avatar cuộc trò chuyện
            AvatarWithPresence(
              displayName: displayName,
              seed: avatarSeed,
              avatar: c.avatar,
              size: 38,
            ),
            const SizedBox(width: 12),
            // Tên cuộc trò chuyện
            Expanded(
              child: Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: Colors.black,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserTile(UserSummary u) {
    final isSelected = _selectedUserIds.contains(u.id);

    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => _toggleSelectUser(u.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            // Checkbox tròn bên trái
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? const Color(0xFF007AFF)
                    : Colors.transparent,
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF007AFF)
                      : const Color(0xFFC7C7CC),
                  width: 1.5,
                ),
              ),
              child: isSelected
                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 12),
            // Avatar người dùng
            AvatarWithPresence(
              displayName: u.displayName,
              seed: u.id,
              avatar: u.avatar,
              size: 38,
            ),
            const SizedBox(width: 12),
            // Tên người dùng và username
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    u.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: Colors.black,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '@${u.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF8E8E93),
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

  Widget _buildSectionHeader(String title) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: const Color(0xFFF2F2F7),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF8E8E93),
        ),
      ),
    );
  }

  Widget _buildLoadMoreButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: () {
            AppToast.show(
              context,
              AppLocalizations.of(context)!.allConversationsLoaded,
            );
          },
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'LOAD MORE',
                style: TextStyle(
                  color: Color(0xFF8E8E93),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 16, color: Color(0xFF8E8E93)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final conversationsAsync = ref.watch(conversationsProvider);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Share',
              style: TextStyle(
                color: Colors.black,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Selected: ${_selectedConversationIds.length + _selectedUserIds.length}',
              style: const TextStyle(color: Color(0xFF757575), fontSize: 11),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // 1. Ô tìm kiếm
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: TextField(
              onChanged: (val) {
                final query = val.trim();
                setState(() => _searchQuery = query);
                _onSearchChanged(query);
              },
              decoration: InputDecoration(
                hintText: 'Search',
                hintStyle: const TextStyle(
                  color: Color(0xFF8E8E93),
                  fontSize: 14,
                ),
                prefixIcon: const Icon(
                  Icons.search,
                  color: Color(0xFF8E8E93),
                  size: 20,
                ),
                filled: true,
                fillColor: const Color(0xFFF2F2F7),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                isDense: true,
              ),
            ),
          ),

          // 2. Tùy chọn Tạo nhóm mới
          ListTile(
            onTap: () {
              AppToast.show(
                context,
                AppLocalizations.of(context)!.createGroupInDevelopment,
              );
            },
            leading: Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: Color(0xFFF2F2F7),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.group_add_outlined, color: Colors.black),
            ),
            title: const Text(
              'New Group',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: Colors.black,
              ),
            ),
          ),

          const Divider(height: 1, thickness: 1, color: Color(0xFFE5E5EA)),

          // 3. Tiêu đề mục Gần đây (chỉ hiện khi không tìm kiếm)
          if (_searchQuery.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: const Color(0xFFF2F2F7),
              child: const Text(
                'Recent chat',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF8E8E93),
                ),
              ),
            ),

          // 4. Danh sách các cuộc trò chuyện & Kết quả tìm kiếm hệ thống
          Expanded(
            child: conversationsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Text(
                  AppLocalizations.of(
                    context,
                  )!.adminLoadListFailed(friendlyErrorMessage(err)),
                ),
              ),
              data: (allItems) {
                // Lọc theo tìm kiếm
                var items = allItems;
                if (_searchQuery.isNotEmpty) {
                  final q = _searchQuery.toLowerCase();
                  items = items.where((c) {
                    final name = c.isRoom
                        ? (c.name ?? '')
                        : (c.peer?.displayName ?? '');
                    return name.toLowerCase().contains(q);
                  }).toList();
                }

                final listWidgets = <Widget>[];

                if (_searchQuery.isEmpty) {
                  // Chỉ hiển thị các cuộc trò chuyện gần đây
                  for (final c in items) {
                    listWidgets.add(_buildConversationTile(c));
                  }

                  // Nút LOAD MORE ở cuối
                  listWidgets.add(_buildLoadMoreButton());
                } else {
                  // Đang tìm kiếm
                  if (items.isNotEmpty) {
                    listWidgets.add(_buildSectionHeader('Recent chat'));
                    for (final c in items) {
                      listWidgets.add(_buildConversationTile(c));
                    }
                  }

                  if (_isSearchingUsers) {
                    listWidgets.add(
                      _buildSectionHeader('Other users on system'),
                    );
                    listWidgets.add(
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                    );
                  } else if (_searchedUsers.isNotEmpty) {
                    // Lọc trùng lặp: loại bỏ các user đã có trong Recent chat khớp được tìm thấy ở trên
                    final cleanSearchedUsers = _searchedUsers.where((u) {
                      final alreadyInRecent = items.any(
                        (c) => !c.isRoom && c.peer?.id == u.id,
                      );
                      return !alreadyInRecent;
                    }).toList();

                    if (cleanSearchedUsers.isNotEmpty) {
                      listWidgets.add(
                        _buildSectionHeader('Other users on system'),
                      );
                      for (final u in cleanSearchedUsers) {
                        listWidgets.add(_buildUserTile(u));
                      }
                    }
                  }

                  if (listWidgets.isEmpty) {
                    listWidgets.add(
                      Center(
                        child: Padding(
                          padding: EdgeInsets.all(24.0),
                          child: Text(
                            AppLocalizations.of(context)!.noResultsFound,
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                      ),
                    );
                  }
                }

                return ListView(children: listWidgets);
              },
            ),
          ),

          // 5. Vùng xem trước & nhập tin nhắn gửi kèm ở đáy
          _buildBottomInputArea(),
        ],
      ),
    );
  }

  Widget _buildBottomInputArea() {
    final hasSelection =
        _selectedConversationIds.isNotEmpty || _selectedUserIds.isNotEmpty;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE5E5EA), width: 0.5)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Ô xem trước tệp chia sẻ
            Container(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F2F7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  _buildPreviewThumbnail(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _getFileTypeLabel(),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Ô nhập tin nhắn & Nút gửi
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      style: const TextStyle(fontSize: 15),
                      decoration: const InputDecoration(
                        hintText: 'Enter message',
                        hintStyle: TextStyle(
                          color: Color(0xFF8E8E93),
                          fontSize: 15,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  MouseRegion(
                    cursor: hasSelection && !_isSending
                        ? SystemMouseCursors.click
                        : MouseCursor.defer,
                    child: GestureDetector(
                      onTap: hasSelection && !_isSending ? _sendShare : null,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: hasSelection
                              ? const Color(0xFF007AFF)
                              : const Color(0xFFE5E5EA),
                        ),
                        child: _isSending
                            ? const Center(
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.white,
                                    ),
                                  ),
                                ),
                              )
                            : const Icon(
                                Icons.send,
                                color: Colors.white,
                                size: 18,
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
}
