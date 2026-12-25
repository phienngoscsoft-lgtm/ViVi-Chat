import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_image_compress/flutter_image_compress.dart' show XFile;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../core/layout/responsive.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/status_bar_style.dart';
import '../../core/widgets/app_toast.dart';
import '../../data/attachment_repository.dart';
import '../../data/message_repository.dart';
import '../../data/room_repository.dart';
import '../chat/media/image_send_preparation.dart';
import '../chat/media/video_send_preparation.dart';
import '../chat/state/conversations_notifier.dart';
import '../../data/models/avatar.dart';
import '../../data/models/attachment.dart';
import '../../data/models/user_summary.dart';

import '../../data/user_repository.dart';
import '../chat/widgets/avatar_with_presence.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'incoming_share.dart';
import '../../core/errors/user_facing_error.dart';

enum ShareTab { recent, groups, friends }

// Trần 2^31-1: trên web số nguyên là số thực JS, `1 << 32` bằng 0.
const _clientIdRandomBound = 0x7fffffff;

/// Thông báo lỗi dài hơn toast thường để kịp đọc tên người nhận/tệp hỏng.
const _failureToastDuration = Duration(seconds: 5);

class ShareReceiverScreen extends ConsumerStatefulWidget {
  const ShareReceiverScreen({super.key, required this.share});

  final IncomingShare share;

  @override
  ConsumerState<ShareReceiverScreen> createState() =>
      _ShareReceiverScreenState();
}

class _ShareReceiverScreenState extends ConsumerState<ShareReceiverScreen> {
  final _searchCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  List<SharedFileRef> _currentFiles = [];
  ShareTab _activeTab = ShareTab.recent;

  // Lưu danh sách người nhận đã chọn:
  // Key là conversationId (đối với Room) hoặc peer.id (đối với DM)
  final Set<String> _selectedRecipients = {};

  // Cache thông tin hiển thị người nhận
  final Map<String, _RecipientInfo> _recipientCache = {};

  /// Tệp đã tải lên thành công (theo đường dẫn) — dùng lại khi bấm gửi lại.
  final Map<String, Attachment> _uploadedByPath = {};

  /// Mã tin cố định theo "người nhận#vị trí tin" để server chống trùng khi
  /// gửi lại.
  final Map<String, String> _clientIds = {};

  /// Người nhận đã gửi xong qua các lần bấm "Chia sẻ" trong phiên này.
  final List<String> _deliveredNames = [];

  List<UserSummary>? _searchResults;
  bool _isSearching = false;
  bool _isSending = false;
  double _uploadProgress = 0.0;
  String _statusText = '';

  @override
  void initState() {
    super.initState();
    _currentFiles = List.of(widget.share.files);
    // Text/URL chia sẻ vào không phải là tệp: đổ sẵn vào ô lời nhắn để người
    // dùng sửa được trước khi gửi (giống Zalo).
    final sharedText = widget.share.text;
    if (sharedText != null && sharedText.trim().isNotEmpty) {
      _descCtrl.text = sharedText;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  bool _isImage(SharedFileRef file) => file.kind == SharedFileKind.image;

  void _onSearchChanged(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _searchResults = null;
        _isSearching = false;
      });
      return;
    }
    _runSearch(trimmed);
  }

  Future<void> _runSearch(String query) async {
    setState(() => _isSearching = true);
    try {
      final users = await ref.read(userRepositoryProvider).search(query);
      if (!mounted) return;
      for (final u in users) {
        _recipientCache[u.id] = _RecipientInfo(
          id: u.id,
          displayName: u.displayName,
          username: u.username,
          avatar: u.avatar,
          isRoom: false,
        );
      }
      setState(() {
        _searchResults = users;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searchResults = const [];
        _isSearching = false;
      });
    }
  }

  void _toggleRecipient(_RecipientInfo info) {
    setState(() {
      _recipientCache[info.id] = info;
      if (!_selectedRecipients.add(info.id)) {
        _selectedRecipients.remove(info.id);
      }
    });
  }

  /// Chuẩn bị rồi tải lên mọi tệp chưa tải; trả về attachment theo đúng thứ
  /// tự chia sẻ cùng danh sách tệp hỏng để báo lại cho người dùng.
  ///
  /// Chuẩn bị (nén) chạy lần lượt: bộ nén video chỉ chạy một phiên mỗi lúc, và
  /// thanh tiến trình chỉ nói về một việc — "Đang nén video" rồi mới "Đang tải
  /// lên". Tải lên thì song song (tổng thời gian ≈ tệp chậm nhất). Tệp đã tải
  /// thành công ở lần bấm trước được dùng lại, nên bấm "Chia sẻ" lần nữa sau lỗi
  /// chỉ tải phần còn thiếu.
  Future<_UploadOutcome> _uploadFiles() async {
    final files = List.of(_currentFiles);
    final ready = <(SharedFileRef, _ReadyToUpload)>[];
    final failedFiles = <String>[];
    for (final file in files) {
      if (_uploadedByPath.containsKey(file.path)) continue;
      switch (await _prepareOne(file)) {
        case final _ReadyToUpload payload:
          ready.add((file, payload));
        case _Rejected(:final reason):
          failedFiles.add(reason);
      }
    }
    failedFiles.addAll(await _uploadAll(ready, totalFiles: files.length));

    return _UploadOutcome(
      attachments: [
        for (final file in files)
          if (_uploadedByPath[file.path] != null) _uploadedByPath[file.path]!,
      ],
      failedFiles: failedFiles,
    );
  }

  /// Kiểm tệp còn trên máy và trong hạn mức rồi chuẩn bị bytes để tải lên.
  Future<_PreparedFile> _prepareOne(SharedFileRef shared) async {
    final l10n = AppLocalizations.of(context)!;
    final filename = p.basename(shared.path);
    final file = File(shared.path);
    try {
      if (!await file.exists()) {
        return _Rejected(l10n.shareFileMissing(filename));
      }
      // Kiểm dung lượng bằng metadata, không nạp bytes — tệp quá hạn mức sẽ bị
      // backend từ chối, nạp vào RAM trước chỉ tổ nguy cơ hết bộ nhớ.
      if (await file.length() > shared.kind.maxBytes) {
        return _Rejected(
          l10n.shareFileTooLarge(filename, shared.kind.maxMegabytes),
        );
      }
      return await _preparePayload(shared, file);
    } catch (error) {
      // Không log tên tệp/nội dung — chỉ loại lỗi để lần sau biết hỏng ở đâu.
      debugPrint('[SHARE] chuẩn bị tệp thất bại (${shared.kind.name}): $error');
      return _Rejected(filename);
    }
  }

  /// Ảnh nén giống hệt khi gửi trong khung chat (tối đa 1600px, JPEG), video
  /// nén về tối đa 720p — tải lên nhanh và người nhận nhận cùng một chất lượng
  /// dù gửi từ đâu. Tệp khác giữ nguyên bytes gốc.
  Future<_ReadyToUpload> _preparePayload(
    SharedFileRef shared,
    File file,
  ) async {
    final originalName = p.basename(shared.path);
    switch (shared.kind) {
      case SharedFileKind.image:
        return _prepareImage(shared, file);
      case SharedFileKind.video:
        final video = await prepareVideoForSend(
          shared.path,
          name: originalName,
          onCompressProgress: _showCompressProgress,
        );
        return _ReadyToUpload(video.bytes, video.name);
      case SharedFileKind.file:
        return _ReadyToUpload(await file.readAsBytes(), originalName);
    }
  }

  Future<_ReadyToUpload> _prepareImage(SharedFileRef shared, File file) async {
    final originalName = p.basename(shared.path);
    try {
      final prepared = await prepareImageForSend(XFile(shared.path));
      // Giữ tên người dùng nhận ra được, chỉ đổi đuôi khi nội dung đã thành JPEG.
      final name = prepared.mimeType == 'image/jpeg'
          ? '${p.basenameWithoutExtension(originalName)}.jpg'
          : originalName;
      return _ReadyToUpload(prepared.bytes, name);
    } catch (_) {
      // Bộ nén hỏng không phải lý do để bỏ tấm ảnh — gửi bản gốc.
      return _ReadyToUpload(await file.readAsBytes(), originalName);
    }
  }

  void _showCompressProgress(double progress) {
    if (!mounted) return;
    setState(() {
      _statusText = AppLocalizations.of(context)!.compressingVideo;
      _uploadProgress = progress;
    });
  }

  /// Tải song song các tệp đã chuẩn bị, ghi vào [_uploadedByPath]; trả mô tả
  /// các tệp tải hỏng.
  Future<List<String>> _uploadAll(
    List<(SharedFileRef, _ReadyToUpload)> ready, {
    required int totalFiles,
  }) async {
    if (ready.isEmpty || !mounted) return const [];
    final l10n = AppLocalizations.of(context)!;
    final progressPerFile = List.filled(ready.length, 0.0);
    setState(() {
      _statusText = totalFiles == 1
          ? l10n.uploading
          : l10n.shareUploadingCount(totalFiles);
      _uploadProgress = 0;
    });

    void onFileProgress(int index, double progress) {
      if (!mounted) return;
      progressPerFile[index] = progress;
      setState(() {
        _uploadProgress =
            progressPerFile.reduce((a, b) => a + b) / ready.length;
      });
    }

    final failures = await Future.wait([
      for (var i = 0; i < ready.length; i++)
        _uploadOne(
          ready[i].$1,
          ready[i].$2,
          (value) => onFileProgress(i, value),
        ),
    ]);
    return failures.whereType<String>().toList();
  }

  /// Trả tên tệp khi tải hỏng, `null` khi tệp đã sẵn sàng để gửi.
  Future<String?> _uploadOne(
    SharedFileRef shared,
    _ReadyToUpload payload,
    void Function(double progress) onProgress,
  ) async {
    try {
      // Cố ý không gửi độ dài video (giống gửi video trong khung chat): backend
      // trước bản vá coi tệp MP4 kèm durationMs là tin thoại, áp hạn mức thoại
      // vài MB nên video quay màn hình bị từ chối lúc gửi tin.
      _uploadedByPath[shared.path] = await ref
          .read(attachmentRepositoryProvider)
          .upload(
            payload.bytes,
            filename: payload.name,
            onProgress: onProgress,
          );
      return null;
    } catch (error) {
      debugPrint('[SHARE] tải tệp lên thất bại (${shared.kind.name}): $error');
      return p.basename(shared.path);
    }
  }

  /// Gửi các attachment (kèm [caption] vào tin đầu) tới một người nhận.
  Future<void> _sendToRecipient(
    _RecipientInfo info,
    List<Attachment> attachments,
    String caption,
  ) async {
    final messageRepo = ref.read(messageRepositoryProvider);
    final roomRepo = ref.read(roomRepositoryProvider);

    Future<void> sendOne(int index, String text, {Attachment? attachment}) {
      // Mã tin cố định theo (người nhận, vị trí tin): bấm gửi lại sau khi mạng
      // chập chờn thì server nhận ra tin đã có và không tạo bản trùng — kể cả
      // khi lần trước server đã lưu nhưng client hết thời gian chờ.
      final clientId = _clientIds.putIfAbsent(
        '${info.id}#$index',
        _newClientMessageId,
      );
      return info.isRoom
          ? roomRepo.sendRoomMessage(
              info.id,
              text,
              clientId: clientId,
              attachment: attachment,
            )
          : messageRepo.sendDm(
              info.id,
              text,
              clientId: clientId,
              attachment: attachment,
            );
    }

    if (attachments.isEmpty) {
      await sendOne(0, caption);
      return;
    }
    for (int i = 0; i < attachments.length; i++) {
      // Lời nhắn đi cùng tệp đầu tiên thay vì thành một tin riêng lẻ.
      await sendOne(i, i == 0 ? caption : '', attachment: attachments[i]);
    }
  }

  String _newClientMessageId() {
    final randomPart = Random().nextInt(_clientIdRandomBound).toRadixString(36);
    return 'c_share_${DateTime.now().millisecondsSinceEpoch}_$randomPart';
  }

  Future<void> _send() async {
    final caption = _descCtrl.text.trim();
    if (_selectedRecipients.isEmpty || _isSending) return;
    if (_currentFiles.isEmpty && caption.isEmpty) return;

    setState(() {
      _isSending = true;
      _uploadProgress = 0.0;
      _statusText = AppLocalizations.of(context)!.sharePreparing;
    });

    try {
      final upload = await _uploadFiles();
      if (!mounted) return;
      // Thiếu tệp nào thì chưa gửi gì cả: gửi phần còn lại (hoặc chỉ lời nhắn)
      // rồi báo "đã chia sẻ" là đánh lừa người dùng. Giữ nguyên màn để họ bấm
      // thử lại (tệp đã tải xong không phải tải lại) hoặc bỏ tệp hỏng.
      if (upload.failedFiles.isNotEmpty) {
        _stopSendingWithMessage(
          AppLocalizations.of(
            context,
          )!.shareUploadFailed(upload.failedFiles.join(', ')),
        );
        return;
      }

      final result = await _sendToSelectedRecipients(
        upload.attachments,
        caption,
      );
      if (!mounted) return;

      if (result.failedNames.isEmpty) {
        Navigator.of(context).pop(true);
        AppToast.show(
          context,
          AppLocalizations.of(context)!.shareDelivered(result.deliveredCount),
        );
        return;
      }
      _stopSendingWithMessage(_partialFailureMessage(result));
    } catch (error) {
      debugPrint('[SHARE] chia sẻ lỗi ngoài dự kiến: $error');
      if (!mounted) return;
      _stopSendingWithMessage('Chia sẻ lỗi, vui lòng thử lại');
    }
  }

  /// Gửi tới mọi người nhận đang chọn. Người nhận nhận xong được bỏ khỏi danh
  /// sách chọn, để lần bấm "Chia sẻ" tiếp theo chỉ gửi lại cho người còn lỗi.
  Future<_SendResult> _sendToSelectedRecipients(
    List<Attachment> attachments,
    String caption,
  ) async {
    final recipients = [
      for (final id in _selectedRecipients)
        if (_recipientCache[id] != null) _recipientCache[id]!,
    ];
    setState(() => _statusText = AppLocalizations.of(context)!.sending);
    // Mỗi người nhận một luồng độc lập: thứ tự tin trong từng hội thoại vẫn
    // giữ (xem [_sendToRecipient]), còn giữa các hội thoại không cần chờ nhau.
    final succeeded = await Future.wait([
      for (final info in recipients)
        _sendToRecipient(info, attachments, caption).then(
          (_) => true,
          onError: (Object error) {
            debugPrint(
              '[SHARE] gửi tới ${info.isRoom ? 'nhóm' : 'cá nhân'} '
              '${info.id} thất bại: $error',
            );
            return false;
          },
        ),
    ]);

    final deliveredIds = [
      for (int i = 0; i < recipients.length; i++)
        if (succeeded[i]) recipients[i].id,
    ];
    final failedNames = [
      for (int i = 0; i < recipients.length; i++)
        if (!succeeded[i]) recipients[i].displayName,
    ];

    if (deliveredIds.isNotEmpty) {
      _selectedRecipients.removeAll(deliveredIds);
      _deliveredNames.addAll([
        for (int i = 0; i < recipients.length; i++)
          if (succeeded[i]) recipients[i].displayName,
      ]);
      // Đẩy các cuộc trò chuyện vừa gửi lên đầu danh sách (DM khớp theo peer
      // userId, nhóm khớp theo conversationId).
      ref
          .read(conversationsProvider.notifier)
          .bumpConversationsToTop(
            deliveredIds,
            ts: DateTime.now().millisecondsSinceEpoch,
            previewText: caption.isNotEmpty
                ? caption
                : AppLocalizations.of(context)!.fileTag,
          );
    }
    return _SendResult(
      deliveredCount: _deliveredNames.length,
      failedNames: failedNames,
    );
  }

  String _partialFailureMessage(_SendResult result) {
    final l10n = AppLocalizations.of(context)!;
    final delivered = result.deliveredCount == 0
        ? ''
        : l10n.shareDeliveredPrefix(result.deliveredCount);
    return l10n.sharePartialFailure(delivered, result.failedNames.join(', '));
  }

  void _stopSendingWithMessage(String message) {
    setState(() => _isSending = false);
    AppToast.show(context, message, duration: _failureToastDuration);
  }

  @override
  Widget build(BuildContext context) {
    final wide = !usesMobileUi(context);

    Widget content = Stack(
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context),
            const Divider(height: 1),
            _buildFilePreviews(),
            const Divider(height: 1),
            _buildSearchBarAndTabs(context),
            const Divider(height: 1),
            Expanded(child: _buildListArea(context)),
            const Divider(height: 1),
            _buildDescriptionBox(context),
            const Divider(height: 1),
            _buildFooter(context),
          ],
        ),
        if (_isSending) _buildProgressOverlay(),
      ],
    );

    if (wide) {
      return Scaffold(
        backgroundColor: Colors.black.withValues(alpha: 0.4),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480, maxHeight: 720),
            child: Material(
              color: AppColors.paneBg,
              borderRadius: BorderRadius.circular(8),
              elevation: 8,
              clipBehavior: Clip.antiAlias,
              child: content,
            ),
          ),
        ),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: darkStatusBarIcons,
      child: Scaffold(
        backgroundColor: AppColors.paneBg,
        body: SafeArea(child: content),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Text(
            AppLocalizations.of(context)!.shareSystemTitle,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            color: AppColors.textSecondary,
            onPressed: () => context.pop(),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            splashRadius: 18,
          ),
        ],
      ),
    );
  }

  Widget _buildFilePreviews() {
    if (_currentFiles.isEmpty) {
      return const SizedBox.shrink();
    }
    return Container(
      height: 100,
      color: AppColors.paneAltBg,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        itemCount: _currentFiles.length,
        itemBuilder: (context, index) {
          final shared = _currentFiles[index];
          final path = shared.path;
          final isImg = _isImage(shared);
          final filename = p.basename(path);

          return Container(
            width: 80,
            margin: const EdgeInsets.only(right: 10),
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 80,
                    height: 80,
                    color: Colors.white,
                    child: isImg
                        ? Image.file(File(path), fit: BoxFit.cover)
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.insert_drive_file,
                                color: AppColors.brandBlue,
                                size: 28,
                              ),
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Text(
                                  filename,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 10),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                Positioned(
                  top: 2,
                  right: 2,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _currentFiles.removeAt(index);
                        });
                        // Chỉ còn lời nhắn thì vẫn gửi được; đóng màn khi không
                        // còn gì để chia sẻ.
                        if (_currentFiles.isEmpty &&
                            _descCtrl.text.trim().isEmpty) {
                          context.pop();
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 12,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSearchBarAndTabs(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: AppLocalizations.of(context)!.shareSearchRecipient,
              prefixIcon: const Icon(
                Icons.search,
                size: 18,
                color: AppColors.textSecondary,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(
                  color: AppColors.brandBlue,
                  width: 1.5,
                ),
              ),
              fillColor: AppColors.paneAltBg,
              filled: true,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              _buildTabButton(
                ShareTab.recent,
                AppLocalizations.of(context)!.recentTab,
              ),
              _buildTabButton(
                ShareTab.groups,
                AppLocalizations.of(context)!.groupsTab,
              ),
              _buildTabButton(
                ShareTab.friends,
                AppLocalizations.of(context)!.tagColleagues,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTabButton(ShareTab tab, String text) {
    final active = _activeTab == tab;
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () {
        setState(() {
          _activeTab = tab;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: active ? AppColors.brandBlue : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: active ? AppColors.brandBlue : AppColors.textSecondary,
            fontWeight: active ? FontWeight.bold : FontWeight.normal,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  Widget _buildListArea(BuildContext context) {
    final conversationsAsync = ref.watch(conversationsProvider);
    final hasSearch = _searchResults != null;

    return conversationsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text(
          AppLocalizations.of(
            context,
          )!.adminLoadListFailed(friendlyErrorMessage(e)),
        ),
      ),
      data: (allItems) {
        if (_activeTab == ShareTab.groups) {
          var groups = allItems.where((c) => c.isRoom).toList();
          if (hasSearch && _searchCtrl.text.trim().isNotEmpty) {
            final query = _searchCtrl.text.trim().toLowerCase();
            groups = groups
                .where((c) => (c.name ?? '').toLowerCase().contains(query))
                .toList();
          }

          if (groups.isEmpty) {
            return Center(
              child: Text(
                AppLocalizations.of(context)!.noGroups,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            );
          }

          return ListView.builder(
            itemCount: groups.length,
            itemBuilder: (context, i) {
              final c = groups[i];
              final roomName =
                  c.name ?? AppLocalizations.of(context)!.groupChat;
              final info = _RecipientInfo(
                id: c.conversationId,
                displayName: roomName,
                avatar: c.avatar,
                isRoom: true,
              );
              _recipientCache[info.id] = info;
              return _buildRecipientRow(info);
            },
          );
        }

        // Lọc DM (Gần đây và Đồng nghiệp)
        if (hasSearch) {
          if (_isSearching) {
            return const Center(child: CircularProgressIndicator());
          }
          final results = _searchResults!;
          if (results.isEmpty) {
            return Center(
              child: Text(
                AppLocalizations.of(
                  context,
                )!.noOneMatches(_searchCtrl.text.trim()),
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            );
          }
          return ListView.builder(
            itemCount: results.length,
            itemBuilder: (context, i) {
              final u = results[i];
              final info = _RecipientInfo(
                id: u.id,
                displayName: u.displayName,
                username: u.username,
                avatar: u.avatar,
                isRoom: false,
              );
              _recipientCache[info.id] = info;
              return _buildRecipientRow(info);
            },
          );
        }

        var dms = allItems.where((c) => !c.isRoom && c.peer != null).toList();
        if (_activeTab == ShareTab.friends) {
          dms.sort(
            (a, b) => a.peer!.displayName.toLowerCase().compareTo(
              b.peer!.displayName.toLowerCase(),
            ),
          );
        }

        if (dms.isEmpty) {
          return Center(
            child: Text(
              AppLocalizations.of(context)!.noConversations,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          );
        }

        return ListView.builder(
          itemCount: dms.length,
          itemBuilder: (context, i) {
            final c = dms[i];
            final peer = c.peer!;
            final info = _RecipientInfo(
              id: peer.id,
              displayName: peer.displayName,
              username: peer.username,
              avatar: peer.avatar,
              isRoom: false,
            );
            _recipientCache[info.id] = info;
            return _buildRecipientRow(info);
          },
        );
      },
    );
  }

  Widget _buildRecipientRow(_RecipientInfo info) {
    final selected = _selectedRecipients.contains(info.id);
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      onTap: () => _toggleRecipient(info),
      hoverColor: AppColors.hover,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            _CheckCircle(selected: selected),
            const SizedBox(width: 12),
            AvatarWithPresence(
              displayName: info.displayName,
              seed: info.id,
              avatar: info.avatar,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                info.displayName,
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

  Widget _buildDescriptionBox(BuildContext context) {
    return Container(
      color: AppColors.paneAltBg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: TextField(
        controller: _descCtrl,
        // Lời nhắn có thể là toàn bộ nội dung chia sẻ (text/link) nên nút
        // "Chia sẻ" phải bật/tắt theo ô này.
        onChanged: (_) => setState(() {}),
        maxLines: null,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: AppLocalizations.of(context)!.addNoteHint,
          hintStyle: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.symmetric(vertical: 4),
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final hasContent =
        _currentFiles.isNotEmpty || _descCtrl.text.trim().isNotEmpty;
    final isEnabled =
        _selectedRecipients.isNotEmpty && hasContent && !_isSending;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          ElevatedButton(
            onPressed: () => context.pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF1F2F4),
              foregroundColor: AppColors.textPrimary,
              elevation: 0,
              shadowColor: Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            child: Text(
              AppLocalizations.of(context)!.cancel,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: isEnabled ? _send : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              foregroundColor: Colors.white,
              elevation: 0,
              shadowColor: Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            child: Text(
              AppLocalizations.of(context)!.share,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: isEnabled ? Colors.white : Colors.white54,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressOverlay() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.5),
        child: Center(
          child: Container(
            width: 280,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                const SizedBox(height: 20),
                Text(
                  _statusText,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: _uploadProgress,
                  backgroundColor: Colors.grey.shade200,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.brandBlue,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${(_uploadProgress * 100).toInt()}%',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kết quả chuẩn bị một tệp trước khi tải lên.
sealed class _PreparedFile {
  const _PreparedFile();
}

class _ReadyToUpload extends _PreparedFile {
  const _ReadyToUpload(this.bytes, this.name);

  final List<int> bytes;
  final String name;
}

/// Tệp không gửi được; [reason] hiện cho người dùng.
class _Rejected extends _PreparedFile {
  const _Rejected(this.reason);

  final String reason;
}

/// Kết quả tải lên: attachment theo đúng thứ tự chia sẻ và các tệp hỏng.
class _UploadOutcome {
  const _UploadOutcome({required this.attachments, required this.failedFiles});

  final List<Attachment> attachments;
  final List<String> failedFiles;
}

/// Kết quả gửi: tổng người nhận đã nhận trong phiên và người nhận còn lỗi.
class _SendResult {
  const _SendResult({required this.deliveredCount, required this.failedNames});

  final int deliveredCount;
  final List<String> failedNames;
}

class _RecipientInfo {
  final String id;
  final String displayName;
  final String? username;
  final Avatar? avatar;
  final bool isRoom;
  const _RecipientInfo({
    required this.id,
    required this.displayName,
    this.username,
    this.avatar,
    required this.isRoom,
  });
}

class _CheckCircle extends StatelessWidget {
  const _CheckCircle({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.brandBlue : Colors.transparent,
        border: Border.all(
          color: selected ? AppColors.brandBlue : AppColors.textSecondary,
          width: 1.5,
        ),
      ),
      child: selected
          ? const Icon(Icons.check, size: 12, color: Colors.white)
          : null,
    );
  }
}
