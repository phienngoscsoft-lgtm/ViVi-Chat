import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_toast.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../data/models/avatar.dart';
import '../../../data/models/message.dart';
import '../../../data/my_documents_repository.dart';
import '../../../services/downloaded_files_registry.dart';
import '../../../services/file_downloader.dart';
import '../../../services/image_clipboard.dart';
import '../state/chat_interactions_state.dart';
import 'bubble_anchor.dart';
import 'reaction_burst.dart';
import 'copy_image_action.dart';
import 'message_action_item.dart';
import 'message_action_overlay.dart';
import '../sticker/personal/personal_sticker_feature.dart';
import '../sticker/personal/personal_sticker_flows.dart';
import 'message_details_sheet.dart';
import '../../../core/errors/user_facing_error.dart';

export 'message_action_item.dart' show MessageMenuAction;

/// Hiển thị menu tương tác cho một tin nhắn:
/// - **Web/desktop** (≥480px): popup dọc kiểu Zalo PC — thẻ trắng bo góc lớn,
///   bóng mềm, các hành động chia nhóm bằng kẻ ngang, nhóm phá huỷ (thu hồi /
///   xoá) tô đỏ ở cuối. Menu **neo đúng vào điểm click**: một góc của menu nằm
///   tại con trỏ, còn góc nào là do chỗ trống quanh đó quyết định (thiếu chỗ
///   dưới → bung lên, thiếu chỗ ở hướng ưu tiên → bung ngược lại). Chật cả hai
///   phía → menu tự cuộn; sát mép màn hình → clamp trong viewport. Xem
///   [MessageMenuLayout].
/// - **Mobile** (<480px): lớp phủ kiểu Zalo mobile — nền mờ, bubble nổi tại
///   chỗ cũ, hàng reaction rồi thẻ lưới hành động (xem
///   [showMessageActionOverlay]).
Future<void> showMessageContextMenu(
  BuildContext context, {
  required BubbleAnchor anchor,
  required ChatMessage message,
  required bool isMe,
  required String myUserId,
  required ChatInteractionsState interactions,
  required ChatInteractionsNotifier controller,
  // Dữ liệu cho modal "Trạng thái tin nhắn" (action Xem chi tiết).
  required String senderName,
  required String senderSeed,
  required List<MessageSeenEntry> seenBy,
  Avatar? senderAvatar,

  /// Feature 030 — Trong kho cá nhân: ẩn ghim và thả cảm xúc. Kho không có ai
  /// khác để thấy chúng, và backend chưa mở hai tính năng này cho kho (FR-027).
  bool isSelfStore = false,
}) async {
  final l10n = AppLocalizations.of(context)!;
  // QUAN TRỌNG — dùng ROOT overlay (rootOverlay: true) để có cùng hệ tọa độ
  // với điểm neo (screen-global). App dùng ShellRoute của go_router → có
  // Navigator/Overlay lồng chỉ chiếm pane phải; nếu dùng overlay local thì
  // menu sẽ lệch đúng bằng bề rộng các pane bên trái (NavRail +
  // Conversations) → hiển thị lệch hẳn sang một bên.
  final overlayState = Overlay.of(context, rootOverlay: true);
  final overlay = overlayState.context.findRenderObject() as RenderBox?;
  final isPinned = interactions.isPinned(message.id);
  final isBookmarked = interactions.bookmarkedIds.contains(message.id);
  // Tệp của tin này đã nằm sẵn trên máy → menu có thêm lối mở thư mục chứa nó.
  final isDownloadedLocally =
      ProviderScope.containerOf(context, listen: false)
          .read(downloadedFilesRegistryProvider.notifier)
          .pathOf(message.attachment?.id) !=
      null;
  // Ảnh chỉ copy được khi nền tảng đặt được ảnh lên clipboard hệ thống —
  // Linux desktop thì không, ở đó mục menu ẩn hẳn thay vì bấm rồi im lặng.
  final canCopyImage = message.isImageCopyable && supportsImageClipboard;
  // Ảnh / tệp / sticker gửi trần không có chữ nào để chép; bày mục ra chỉ dẫn
  // tới một clipboard rỗng.
  final canCopyText = message.hasCopyableText;
  final canSaveAsSticker =
      message.isSavableAsSticker &&
      ProviderScope.containerOf(
        context,
        listen: false,
      ).read(personalStickersEnabledProvider);

  Future<void> handle(MessageMenuAction action) async {
    switch (action) {
      case MessageMenuAction.reply:
        controller.startReply(message.id);
      case MessageMenuAction.share:
        // US4 — Mở ForwardScreen với danh sách tin sẽ forward (1 tin trong
        // luồng context menu, hoặc N tin trong luồng selection bar).
        await context.push('/forward', extra: <ChatMessage>[message]);
      case MessageMenuAction.saveToMyDocuments:
        await _saveToMyDocuments(context, message.id);
      case MessageMenuAction.download:
        await _downloadAttachment(context, message);
      case MessageMenuAction.revealDownload:
        await _revealDownloadedAttachment(context, message);
      case MessageMenuAction.copy:
        await Clipboard.setData(ClipboardData(text: message.text));
        if (context.mounted) _toast(context, l10n.messageCopied);
      case MessageMenuAction.copyImage:
        await _copyImageAttachment(context, message);
      case MessageMenuAction.saveAsSticker:
        await _saveAsSticker(context, message);
      case MessageMenuAction.pin:
        try {
          await controller.togglePin(messageId: message.id, myUserId: myUserId);
        } catch (e) {
          if (context.mounted)
            _toast(context, l10n.errPinFailed(friendlyErrorMessage(e)));
        }
      case MessageMenuAction.bookmark:
        try {
          await controller.toggleBookmark(message.id);
          if (context.mounted) {
            _toast(
              context,
              isBookmarked
                  ? l10n.bookmarkRemovedToast
                  : l10n.bookmarkAddedToast,
            );
          }
        } catch (e) {
          if (context.mounted)
            showErrorToast(context, e, action: l10n.bookmarkFailed);
        }
      case MessageMenuAction.selectMultiple:
        controller.enterSelection(message.id);
      case MessageMenuAction.showDetails:
        await showMessageDetailsSheet(
          context,
          message: message,
          isMe: isMe,
          senderName: senderName,
          senderSeed: senderSeed,
          seenBy: seenBy,
          senderAvatar: senderAvatar,
        );
      case MessageMenuAction.recall:
        if (message.isOlderThan24Hours) {
          _toast(context, l10n.recallTooOld);
        } else {
          await _confirmAndRecall(context, controller, message.id);
        }
      case MessageMenuAction.deleteForMe:
        try {
          await controller.deleteForMe(message.id);
          if (context.mounted) {
            _toastWithUndo(context, l10n.deletedForYouToast, () async {
              try {
                await controller.undoDeleteForMe({message.id});
              } catch (e) {
                if (context.mounted)
                  showErrorToast(context, e, action: l10n.undoFailed);
              }
            });
          }
        } catch (e) {
          if (context.mounted)
            showErrorToast(context, e, action: l10n.deleteFailed);
        }
    }
  }

  // Màn hẹp (mobile) → lớp phủ lưới kiểu Zalo. Cũng dùng khi không lấy được
  // overlay (vd môi trường test) vì lớp phủ không cần đo overlay.
  if (overlay == null || MediaQuery.of(context).size.width < 480) {
    final picked = await showMessageActionOverlay(
      context,
      anchor: anchor,
      isMe: isMe,
      selectedEmoji: interactions.reactionOf(message.id, myUserId),
      // Tin đã thu hồi không còn nội dung để bày tỏ cảm xúc.
      showReactions: !message.isRecalled && !isSelfStore,
      onReact: (emoji) {
        // Lớp phủ đã đóng, bubble về chỗ cũ: pháo hoa nổ ngay trên bubble.
        if (context.mounted) {
          celebrateReactionIfAdded(
            context,
            pickedEmoji: emoji,
            currentEmoji: interactions.reactionOf(message.id, myUserId),
            origin: anchor.rect,
          );
        }
        controller.toggleMyReaction(
          messageId: message.id,
          myUserId: myUserId,
          emoji: emoji,
        );
      },
      actions: _mobileActionItems(
        l10n: l10n,
        isMe: isMe,
        isPinned: isPinned,
        isBookmarked: isBookmarked,
        isRecalled: message.isRecalled,
        canRecall: isMe && message.isRecallable,
        canForward: message.isForwardable,
        canSaveToMyDocuments: message.isSavableToMyDocuments,
        canCopyText: canCopyText,
        canCopyImage: canCopyImage,
        canSaveAsSticker: canSaveAsSticker,
        canDownload: message.isDownloadable,
        canRevealDownload: isDownloadedLocally,
        canPin: !isSelfStore,
      ),
    );
    // Lớp phủ tự giải phóng ảnh chụp khi đóng (xem showMessageActionOverlay).
    if (picked != null && context.mounted) await handle(picked);
    return;
  }

  // Menu desktop dựng lại từ widget nên không cần ảnh chụp.
  anchor.snapshot?.dispose();

  final overlaySize = overlay.size;

  // QUAN TRỌNG — đổi điểm neo từ screen-global → overlay-local.
  // Menu được đặt bằng `Positioned` bên trong overlay nên toạ độ phải tính từ
  // top-left của overlay. Cả `anchor.pointer` (globalPosition của gesture) lẫn
  // `anchor.rect` (localToGlobal không truyền ancestor) đều là toạ độ screen.
  // Nếu overlay không khởi đầu tại screen-(0,0) — vd có safe-area, layout
  // shell chèn padding/offset — thì menu sẽ lệch đúng bằng
  // `overlay.localToGlobal(Offset.zero)`. Shift một lần ở đây để tất cả phép
  // tính hình học bên dưới chạy trên cùng hệ overlay-local.
  final overlayOrigin = overlay.localToGlobal(Offset.zero);

  // Điểm neo = nơi con trỏ vừa click. Menu mở từ nút "…" trên thanh hover
  // không có toạ độ trỏ → lùi về góc dưới bubble (phía gần mép màn hình của
  // tin), giữ nguyên cảm giác menu "rơi ra" từ chính tin nhắn.
  final anchorPoint =
      (anchor.pointer ??
          (isMe ? anchor.rect.bottomRight : anchor.rect.bottomLeft)) -
      overlayOrigin;

  final items = buildMessageMenuItems(
    l10n: l10n,
    isMe: isMe,
    isPinned: isPinned,
    isBookmarked: isBookmarked,
    isRecalled: message.isRecalled,
    canRecall: isMe && message.isRecallable,
    canForward: message.isForwardable,
    canSaveToMyDocuments: message.isSavableToMyDocuments,
    canCopyText: canCopyText,
    canCopyImage: canCopyImage,
    canSaveAsSticker: canSaveAsSticker,
    canDownload: message.isDownloadable,
    canRevealDownload: isDownloadedLocally,
    canPin: !isSelfStore,
  );
  final layout = MessageMenuLayout.resolve(
    overlaySize: overlaySize,
    anchorPoint: anchorPoint,
    menuHeight: measureMessageMenuHeight(items),
    isMe: isMe,
  );

  final picked = await Navigator.of(context, rootNavigator: true)
      .push<MessageMenuAction>(
        PageRouteBuilder(
          opaque: false,
          barrierDismissible: true,
          barrierColor: Colors.transparent,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (ctx, _, _) => Stack(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(ctx).pop(),
                child: const SizedBox.expand(),
              ),
              Positioned(
                left: layout.left,
                top: layout.top,
                bottom: layout.bottom,
                child: Container(
                  width: MessageMenuLayout.menuWidth,
                  constraints: BoxConstraints(maxHeight: layout.maxHeight),
                  decoration: BoxDecoration(
                    color: AppColors.paneBg,
                    borderRadius: BorderRadius.circular(_menuCornerRadius),
                    boxShadow: const [_menuShadow],
                  ),
                  // Material trong suốt: nền + viền do Container vẽ, lớp này
                  // chỉ để hiệu ứng hover/ripple của item bị cắt theo góc bo.
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(_menuCornerRadius),
                    clipBehavior: Clip.antiAlias,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        vertical: _menuVerticalPadding,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: items,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );

  if (picked != null) await handle(picked);
}

// Kích thước menu desktop — dùng chung cho cả lúc dựng widget lẫn lúc tính
// hình học, nên chiều cao đo được luôn khớp chiều cao vẽ ra.
const double _menuItemHeight = 36; // Viber: lề 12×8 quanh biểu tượng 20
const double _menuDividerHeight = 9; // 1px kẻ + 4px thở mỗi bên
const double _menuVerticalPadding = 8;
const double _menuBorderWidth = 0; // Viber: không viền, chỉ bóng mờ
const double _menuCornerRadius = 20;
const double _menuIconSize = 20;

/// Kẻ chia nhóm thụt vào hai bên để không chạm mép thẻ — nếu kẻ chạy hết bề
/// ngang, nó cắt ngang góc bo và thẻ trông như bị vỡ làm hai.
const double _menuDividerInset = 14;

/// Bóng đổ mềm thay cho viền đậm: menu nổi hẳn trên nền tin nhắn mà không
/// thêm một đường kẻ nào vào vùng đọc.
const BoxShadow _menuShadow = BoxShadow(
  color: Color(0x1F0B1B34),
  blurRadius: 28,
  spreadRadius: -4,
  offset: Offset(0, 10),
);

/// Chiều cao menu suy ra từ chính danh sách item sẽ vẽ. Số item đổi theo
/// `isMe` / `isRecalled` nên không thể dùng hằng số ước lượng: lệch bao nhiêu
/// thì quyết định lật menu sai bấy nhiêu.
@visibleForTesting
double measureMessageMenuHeight(List<Widget> items) {
  var height = _menuVerticalPadding * 2 + _menuBorderWidth * 2;
  for (final item in items) {
    height += item is Divider ? _menuDividerHeight : _menuItemHeight;
  }
  return height;
}

/// Vị trí menu desktop tính theo **điểm neo** (nơi con trỏ vừa click) — tách
/// khỏi widget để test được hình học mà không phải dựng cả màn chat.
///
/// Quy tắc: đúng một góc của menu nằm tại điểm neo, còn là góc nào thì tuỳ chỗ
/// trống quanh điểm đó — hệt menu ngữ cảnh của trình duyệt / Zalo PC. Vì vậy
/// đúng một trong [top] / [bottom] khác null: mở xuống thì neo mép trên vào
/// điểm click, lật lên thì neo mép dưới.
/// Dùng chung cho menu tin nhắn và menu thẻ bình chọn
/// (`poll_context_menu.dart`) — hai menu phải neo giống hệt nhau, nên hình học
/// chỉ được có một bản.
@immutable
class MessageMenuLayout {
  const MessageMenuLayout({
    required this.left,
    required this.maxHeight,
    required this.opensRightward,
    this.top,
    this.bottom,
  });

  static const double menuWidth = 260; // Viber ~270
  static const double edgePadding = 8;

  /// Chật cả trên lẫn dưới thì menu vẫn phải đủ cao để dùng được — phần dư
  /// tràn ra ngoài viewport ít hại hơn một menu cao 20px.
  static const double minMenuHeight = 120;

  final double left;
  final double? top;
  final double? bottom;
  final double maxHeight;

  /// Menu bung sang phải điểm neo (góc trái của menu nằm tại con trỏ) hay sang
  /// trái (góc phải nằm tại con trỏ).
  final bool opensRightward;

  bool get opensDownward => top != null;

  /// [anchorPoint] — điểm con trỏ vừa click, trong hệ toạ độ **overlay-local**.
  ///
  /// [isMe] chỉ quyết định hướng bung *ưu tiên*: tin của mình nằm sát mép phải
  /// nên bung sang trái đọc thuận hơn; tin của người khác thì ngược lại. Khi
  /// phía ưu tiên không đủ chỗ, menu tự lật sang phía còn lại.
  static MessageMenuLayout resolve({
    required Size overlaySize,
    required Offset anchorPoint,
    required double menuHeight,
    required bool isMe,
  }) {
    final spaceRight = overlaySize.width - anchorPoint.dx - edgePadding;
    final spaceLeft = anchorPoint.dx - edgePadding;
    final preferredFits = menuWidth <= (isMe ? spaceLeft : spaceRight);
    // Phía ưu tiên chứa đủ menu → theo ưu tiên. Không đủ → chọn phía rộng hơn.
    final opensRightward = preferredFits ? !isMe : spaceRight >= spaceLeft;

    final double left =
        (opensRightward ? anchorPoint.dx : anchorPoint.dx - menuWidth).clamp(
          edgePadding,
          math.max(edgePadding, overlaySize.width - menuWidth - edgePadding),
        );

    // Chỗ trống thực tế trên/dưới con trỏ. Mở xuống là mặc định; chỉ lật lên
    // khi bên dưới không chứa đủ menu mà bên trên rộng hơn.
    final spaceBelow = overlaySize.height - anchorPoint.dy - edgePadding;
    final spaceAbove = anchorPoint.dy - edgePadding;
    final opensDownward = menuHeight <= spaceBelow || spaceBelow >= spaceAbove;

    // QUAN TRỌNG — khi lật lên trên phải neo bằng `bottom`, không phải `top`.
    // Neo `top = anchor.dy - chiềuCaoMenu` buộc phải BIẾT TRƯỚC chiều cao
    // menu; số item lại đổi theo isMe / isRecalled nên mọi ước lượng đều lệch,
    // và menu bị đẩy xa con trỏ đúng bằng phần lệch đó. Neo mép dưới vào điểm
    // click thì góc menu luôn dính đúng con trỏ, bất kể menu cao bao nhiêu.
    return MessageMenuLayout(
      left: left,
      opensRightward: opensRightward,
      top: opensDownward ? anchorPoint.dy : null,
      bottom: opensDownward ? null : overlaySize.height - anchorPoint.dy,
      // Thiếu chỗ → menu tự cuộn thay vì tràn ra ngoài viewport.
      maxHeight: math.max(
        minMenuHeight,
        opensDownward ? spaceBelow : spaceAbove,
      ),
    );
  }
}

class _InstantMenuItem extends StatelessWidget {
  const _InstantMenuItem({
    required this.action,
    required this.icon,
    required this.label,
    this.destructive = false,
  });

  final MessageMenuAction action;

  /// Widget icon (thường là [Icon]) — cỡ và màu do menu áp qua `IconTheme`.
  final Widget icon;

  final String label;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    // Viber: mục nguy hiểm chỉ tô đỏ biểu tượng, chữ vẫn màu thường.
    final iconColor = destructive ? AppColors.danger : AppColors.textSecondary;
    // Vệt hover là viên bo 8 thụt vào trong menu, không tràn sát mép.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        borderRadius: BorderRadius.circular(8),
        onTap: () => Navigator.of(context).pop(action),
        hoverColor: AppColors.hover,
        child: Container(
          height: _menuItemHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              IconTheme.merge(
                data: IconThemeData(size: _menuIconSize, color: iconColor),
                child: icon,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.2,
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kẻ chia hai nhóm hành động. Phải là [Divider] "trần" (không bọc Padding) vì
/// [measureMessageMenuHeight] nhận dạng kẻ theo kiểu widget để tính chiều cao.
const Widget _menuGroupDivider = Divider(
  height: _menuDividerHeight,
  thickness: 1,
  indent: _menuDividerInset,
  endIndent: _menuDividerInset,
  color: AppColors.divider,
);

/// Các mục của menu chuột phải, đã chia nhóm bằng kẻ ngang.
///
/// Mỗi mục chỉ xuất hiện khi tin THẬT SỰ làm được hành động đó: tin ảnh không
/// lời nhắn thì không có "Copy tin nhắn", tin chữ thì không có "Copy hình ảnh".
@visibleForTesting
List<Widget> buildMessageMenuItems({
  required AppLocalizations l10n,
  required bool isMe,
  required bool isPinned,
  required bool isBookmarked,
  required bool isRecalled,
  required bool canRecall,
  required bool canForward,
  required bool canSaveToMyDocuments,
  required bool canCopyText,
  required bool canCopyImage,
  required bool canDownload,
  required bool canRevealDownload,
  required bool canPin,
  bool canSaveAsSticker = false,
}) {
  final groups = <List<Widget>>[
    // Nhóm 1 — trả lời / chuyển tiếp: hai hành động dùng nhiều nhất.
    [
      if (!isRecalled)
        _InstantMenuItem(
          action: MessageMenuAction.reply,
          icon: Icon(AppIcons.reply),
          label: l10n.reply,
        ),
      if (canForward)
        _InstantMenuItem(
          action: MessageMenuAction.share,
          icon: Icon(AppIcons.forward),
          label: l10n.share,
        ),
      if (canSaveToMyDocuments)
        _InstantMenuItem(
          action: MessageMenuAction.saveToMyDocuments,
          icon: Icon(AppIcons.saveToStore),
          label: l10n.saveToMyDocuments,
        ),
    ],
    // Nhóm 2 — thao tác với nội dung. "Copy hình ảnh" đứng trước "Copy tin
    // nhắn" vì với tin ảnh thì ảnh mới là thứ người dùng định lấy.
    [
      if (canCopyImage)
        _InstantMenuItem(
          action: MessageMenuAction.copyImage,
          icon: Icon(AppIcons.image),
          label: l10n.copyImage,
        ),
      if (canSaveAsSticker)
        _InstantMenuItem(
          action: MessageMenuAction.saveAsSticker,
          icon: Icon(AppIcons.saveAsSticker),
          label: l10n.personalStickerSaveAsSticker,
        ),
      if (canCopyText)
        _InstantMenuItem(
          action: MessageMenuAction.copy,
          icon: Icon(AppIcons.copy),
          label: l10n.copyMessage,
        ),
      if (canDownload)
        _InstantMenuItem(
          action: MessageMenuAction.download,
          icon: Icon(AppIcons.download),
          label: l10n.saveToDevice,
        ),
      if (canRevealDownload)
        _InstantMenuItem(
          action: MessageMenuAction.revealDownload,
          icon: Icon(AppIcons.folder),
          label: l10n.showInFolder,
        ),
    ],
    // Nhóm 3 — thao tác với tin nhắn trong hội thoại.
    [
      if (canPin)
        _InstantMenuItem(
          action: MessageMenuAction.pin,
          icon: Icon(isPinned ? AppIcons.unpin : AppIcons.pin),
          label: isPinned ? l10n.unpinMessage : l10n.pinMessage,
        ),
      _InstantMenuItem(
        action: MessageMenuAction.bookmark,
        icon: Icon(isBookmarked ? AppIcons.bookmarked : AppIcons.bookmark),
        label: isBookmarked ? l10n.removeBookmark : l10n.bookmarkMessage,
      ),
      _InstantMenuItem(
        action: MessageMenuAction.selectMultiple,
        icon: Icon(AppIcons.selectMultiple),
        label: l10n.selectMultipleMessages,
      ),
      _InstantMenuItem(
        action: MessageMenuAction.showDetails,
        icon: Icon(AppIcons.info),
        label: l10n.pollViewDetails,
      ),
    ],
    // Nhóm 4 — hành động phá huỷ, tách hẳn xuống cuối để khó bấm nhầm.
    [
      if (canRecall)
        _InstantMenuItem(
          action: MessageMenuAction.recall,
          icon: Icon(AppIcons.recall),
          label: l10n.recallSelectedConfirmAction,
          destructive: true,
        ),
      _InstantMenuItem(
        action: MessageMenuAction.deleteForMe,
        icon: Icon(AppIcons.delete),
        label: l10n.deleteForMeOnly,
        destructive: true,
      ),
    ],
  ];

  // Nhóm rỗng (vd tin ảnh không kèm lời nhắn thì nhóm nội dung chỉ còn vài
  // mục, tin sticker thì trống hẳn) không được để lại kẻ chia — hai kẻ liền
  // nhau trông như menu bị vỡ.
  final items = <Widget>[];
  for (final group in groups.where((group) => group.isNotEmpty)) {
    if (items.isNotEmpty) items.add(_menuGroupDivider);
    items.addAll(group);
  }
  return items;
}

/// Lưới hành động cho lớp phủ mobile — nhãn ngắn 1–2 chữ để vừa ô lưới,
/// icon có màu riêng theo Zalo. Thứ tự ưu tiên: hành động dùng nhiều nhất
/// trước, hành động phá huỷ (thu hồi / xoá) xuống cuối.
List<MessageActionItem> _mobileActionItems({
  required AppLocalizations l10n,
  required bool isMe,
  required bool isPinned,
  required bool isBookmarked,
  required bool isRecalled,
  required bool canRecall,
  required bool canForward,
  required bool canSaveToMyDocuments,
  required bool canCopyText,
  required bool canCopyImage,
  required bool canDownload,
  required bool canRevealDownload,
  required bool canPin,
  bool canSaveAsSticker = false,
}) => [
  // Tin đã thu hồi không còn nội dung để trả lời / sao chép / chuyển tiếp.
  if (!isRecalled) ...[
    MessageActionItem(
      action: MessageMenuAction.reply,
      icon: Icon(AppIcons.reply),
      label: l10n.reply,
      color: MessageActionColors.reply,
    ),
    if (canForward)
      MessageActionItem(
        action: MessageMenuAction.share,
        icon: Icon(AppIcons.forward),
        label: l10n.forwardShort,
        color: MessageActionColors.forward,
      ),
    if (canSaveToMyDocuments)
      MessageActionItem(
        action: MessageMenuAction.saveToMyDocuments,
        icon: Icon(AppIcons.saveToStore),
        label: l10n.saveToStoreShort,
        color: MessageActionColors.saveToStore,
      ),
    MessageActionItem(
      action: MessageMenuAction.bookmark,
      icon: Icon(isBookmarked ? AppIcons.bookmarked : AppIcons.bookmark),
      label: isBookmarked ? l10n.removeBookmark : l10n.bookmarkShort,
      color: MessageActionColors.bookmark,
    ),
    if (canCopyText)
      MessageActionItem(
        action: MessageMenuAction.copy,
        icon: Icon(AppIcons.copy),
        label: l10n.copyAction,
        color: MessageActionColors.copy,
      ),
    if (canCopyImage)
      MessageActionItem(
        action: MessageMenuAction.copyImage,
        icon: Icon(AppIcons.image),
        label: l10n.copyImageShort,
        color: MessageActionColors.copy,
      ),
    if (canSaveAsSticker)
      MessageActionItem(
        action: MessageMenuAction.saveAsSticker,
        icon: Icon(AppIcons.saveAsSticker),
        label: l10n.personalStickerSaveAsSticker,
        color: MessageActionColors.copy,
      ),
    if (canDownload)
      MessageActionItem(
        action: MessageMenuAction.download,
        icon: Icon(AppIcons.download),
        label: l10n.saveToDevice,
        color: MessageActionColors.download,
      ),
    if (canRevealDownload)
      MessageActionItem(
        action: MessageMenuAction.revealDownload,
        icon: Icon(AppIcons.folder),
        label: l10n.openContainingFolder,
        color: MessageActionColors.download,
      ),
    if (canPin)
      MessageActionItem(
        action: MessageMenuAction.pin,
        icon: Icon(isPinned ? AppIcons.unpin : AppIcons.pin),
        label: isPinned ? l10n.unpinMessage : l10n.pinMessage,
        color: MessageActionColors.pin,
      ),
  ],
  MessageActionItem(
    action: MessageMenuAction.selectMultiple,
    icon: Icon(AppIcons.selectMultiple),
    label: l10n.selectMultipleShort,
    color: MessageActionColors.select,
  ),
  MessageActionItem(
    action: MessageMenuAction.showDetails,
    icon: Icon(AppIcons.info),
    label: l10n.detailsShort,
    color: MessageActionColors.details,
  ),
  if (canRecall)
    MessageActionItem(
      action: MessageMenuAction.recall,
      icon: Icon(AppIcons.recall),
      label: l10n.recallSelectedConfirmAction,
      color: MessageActionColors.destructive,
    ),
  MessageActionItem(
    action: MessageMenuAction.deleteForMe,
    icon: Icon(AppIcons.delete),
    label: l10n.deleteLabel,
    color: MessageActionColors.destructive,
  ),
];

void _toast(BuildContext context, String msg) {
  AppToast.show(context, msg);
}

/// Feature 030 (FR-008) — Lưu tin vào kho cá nhân bằng một thao tác.
///
/// `clientBatchId` sinh mới mỗi lần bấm: người dùng chủ ý lưu lại cùng một tin
/// thì kho có thêm một mục, còn retry mạng của CÙNG lần bấm thì server nhận ra
/// và không tạo bản sao thừa.
Future<void> _saveToMyDocuments(BuildContext context, String messageId) async {
  final container = ProviderScope.containerOf(context, listen: false);
  try {
    await container
        .read(myDocumentsRepositoryProvider)
        .save(
          messageIds: [messageId],
          clientBatchId:
              'save-$messageId-${DateTime.now().microsecondsSinceEpoch}',
        );
    if (context.mounted)
      _toast(context, AppLocalizations.of(context)!.savedToMyDocuments);
  } catch (e) {
    // Nuốt lỗi ở đây là kiểu hỏng tệ nhất: người dùng tin rằng đã cất được thứ
    // quan trọng, tới lúc cần mới biết là không có.
    if (context.mounted)
      showErrorToast(
        context,
        e,
        action: AppLocalizations.of(context)!.saveToMyDocumentsFailed,
      );
  }
}

/// Lưu tệp đính kèm của tin nhắn xuống máy người dùng.
///
/// Trên desktop và web, [downloadFile] hỏi nơi lưu trước rồi mới tải; trên
/// mobile nó lưu thẳng vào thư mục Tải xuống (iOS: app Tệp) rồi báo đã xong. Toàn bộ toast tiến trình / lỗi
/// do [downloadFile] lo, ở đây chỉ cần đưa cho nó một link còn hạn.
Future<void> _downloadAttachment(
  BuildContext context,
  ChatMessage message,
) async {
  final attachment = message.attachment;
  if (attachment == null) return;

  // Lấy container trước mọi `await` — sau đó `context` có thể đã rời cây widget.
  final container = ProviderScope.containerOf(context, listen: false);

  final url = await freshAttachmentUrl(container, attachment);
  if (!context.mounted) return;

  final attachmentId = attachment.id;
  final savedPath = await downloadFile(
    url,
    filename: attachment.name,
    context: context,
    // Cùng khoá với bong bóng tệp đang hiện trong khung chat, nên tiến trình
    // vẽ ngay trên nó thay vì thành dải nổi che mất chỗ đọc tin.
    progressKey: attachmentId ?? attachment.url,
  );
  // Nhớ chỗ đã lưu để lần sau menu có mục "Hiển thị trong thư mục". Web và
  // mobile luôn trả null — ở đó không có đường dẫn cố định để nhớ.
  if (savedPath != null && attachmentId != null) {
    await container
        .read(downloadedFilesRegistryProvider.notifier)
        .remember(attachmentId: attachmentId, path: savedPath);
  }
}

/// Feature 039 — sticker cá nhân lưu thẳng (dùng chung ảnh); ảnh thì qua bước cắt.
Future<void> _saveAsSticker(BuildContext context, ChatMessage message) async {
  if (message.sticker?.personal ?? false) {
    await savePersonalStickerFromMessage(context, message.id);
    return;
  }
  final attachment = message.attachment;
  if (attachment != null) {
    await createPersonalStickerFromImage(context, attachment);
  }
}

/// Đặt ảnh của tin nhắn lên clipboard hệ thống để dán sang app khác.
Future<void> _copyImageAttachment(
  BuildContext context,
  ChatMessage message,
) async {
  final attachment = message.attachment;
  if (attachment == null) return;
  await copyAttachmentImage(context, attachment);
}

/// Mở trình quản lý tệp tại bản đã tải trước đó. Tệp đã bị xoá/di chuyển thì
/// gỡ khỏi registry để mục menu biến mất, thay vì mở nhầm một thư mục rỗng.
Future<void> _revealDownloadedAttachment(
  BuildContext context,
  ChatMessage message,
) async {
  final attachmentId = message.attachment?.id;
  if (attachmentId == null) return;

  final registry = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(downloadedFilesRegistryProvider.notifier);
  final savedPath = registry.pathOf(attachmentId);
  if (savedPath == null) return;

  if (!localFileExists(savedPath)) {
    await registry.forget(attachmentId);
    if (context.mounted) {
      _toast(context, AppLocalizations.of(context)!.savedFileMissing);
    }
    return;
  }
  await revealDownloadedFile(savedPath, context: context);
}

/// Toast kèm nút "Hoàn tác" — dùng cho thao tác phá huỷ nhưng đảo được, để
/// người bấm nhầm không mất tin (và dấu đánh dấu của tin đó) vĩnh viễn.
void _toastWithUndo(BuildContext context, String msg, VoidCallback onUndo) {
  AppToast.show(
    context,
    msg,
    actionLabel: AppLocalizations.of(context)!.undo,
    onAction: onUndo,
  );
}

/// US2 — Confirm dialog rồi gọi `controller.recall(messageId)`. Recall ảnh
/// hưởng cả 2 phía → cần xác nhận để tránh nhấn nhầm. Idempotent server-side
/// nên rollback không cần.
Future<void> _confirmAndRecall(
  BuildContext context,
  ChatInteractionsNotifier controller,
  String messageId,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: Text(AppLocalizations.of(context)!.recallSelectedConfirmTitle),
      content: Text(AppLocalizations.of(context)!.recallMessageConfirmBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(false),
          child: Text(AppLocalizations.of(context)!.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(true),
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          child: Text(
            AppLocalizations.of(context)!.recallSelectedConfirmAction,
          ),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  try {
    await controller.recall(messageId);
  } catch (e) {
    if (context.mounted)
      showErrorToast(
        context,
        e,
        action: AppLocalizations.of(context)!.recallFailed,
      );
  }
}
