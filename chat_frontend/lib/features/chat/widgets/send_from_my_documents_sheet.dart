import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/message_repository.dart';
import '../../../data/models/forward_request.dart';
import '../info/storage_screen.dart' show StorageTab;
import '../info/widgets/mobile_storage_panel.dart';
import '../my_documents/my_documents_identity.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../l10n/app_localizations.dart';

/// Mở picker "Gửi từ My Documents" — ô "My Documents" trong lưới tiện ích
/// composer. Cho chọn nhiều Text/Ảnh/File/Link từ kho cá nhân rồi forward
/// thẳng vào cuộc trò chuyện đang mở (đúng một trong hai tham số recipient).
Future<void> showSendFromMyDocumentsSheet(
  BuildContext context, {
  String? recipientRoomId,
  String? recipientUserId,
}) {
  assert(
    (recipientRoomId == null) != (recipientUserId == null),
    'Phải truyền đúng một trong hai: recipientRoomId hoặc recipientUserId',
  );
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => SendFromMyDocumentsSheet(
      recipientRoomId: recipientRoomId,
      recipientUserId: recipientUserId,
    ),
  );
}

class SendFromMyDocumentsSheet extends ConsumerStatefulWidget {
  const SendFromMyDocumentsSheet({
    super.key,
    this.recipientRoomId,
    this.recipientUserId,
  });

  final String? recipientRoomId;
  final String? recipientUserId;

  @override
  ConsumerState<SendFromMyDocumentsSheet> createState() =>
      _SendFromMyDocumentsSheetState();
}

class _SendFromMyDocumentsSheetState
    extends ConsumerState<SendFromMyDocumentsSheet> {
  StorageTab _tab = StorageTab.texts;

  static const _tabs = <(StorageTab, String)>[
    (StorageTab.texts, 'Texts'),
    (StorageTab.media, 'Photos'),
    (StorageTab.files, 'Files'),
    (StorageTab.links, 'Links'),
  ];

  Future<void> _handleSend(List<String> messageIds) async {
    final request = ForwardRequest(
      messageIds: messageIds,
      recipientRoomIds: widget.recipientRoomId != null
          ? [widget.recipientRoomId!]
          : const [],
      recipientUserIds: widget.recipientUserId != null
          ? [widget.recipientUserId!]
          : const [],
      clientBatchId: 'mydocs-send-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await ref.read(messageRepositoryProvider).forward(request);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted)
        showErrorToast(
          context,
          e,
          action: AppLocalizations.of(context)!.sendFailedAction,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final storeIdAsync = ref.watch(myDocumentsStoreIdProvider);

    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: 0.85,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE0E0E0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 4, 4),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Send from ${MyDocumentsIdentity.title}',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              _buildTabRow(),
              const Divider(height: 1),
              Expanded(
                child: storeIdAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(
                    child: Text(
                      AppLocalizations.of(
                        context,
                      )!.openFailedWith(friendlyErrorMessage(e)),
                    ),
                  ),
                  data: (storeId) => MobileStoragePanel(
                    key: ValueKey(storeId),
                    conversationId: storeId,
                    peerId: storeId,
                    initialTab: _tab,
                    embedded: true,
                    showSenderFilter: false,
                    pickerMode: true,
                    onSendSelected: _handleSend,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final (tab, label) in _tabs)
            Padding(
              padding: const EdgeInsets.only(right: 24),
              child: InkWell(
                mouseCursor: WidgetStateMouseCursor.clickable,
                onTap: () => setState(() => _tab = tab),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: _tab == tab
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: _tab == tab ? Colors.black : Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: 2,
                        width: 24,
                        color: _tab == tab
                            ? AppColors.brandBlue
                            : Colors.transparent,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
