import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/layout/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/poll.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'avatar_with_presence.dart';
import 'poll_card.dart';
import 'poll_context_menu.dart';
import 'poll_detail_sheet.dart';

/// Trang đang hiển thị trong khung hộp thoại bình chọn.
enum PollDialogPage { vote, detail }

/// Các hành động quản lý bình chọn mở từ **nút bánh răng** ở chân hộp thoại.
///
/// Hộp thoại chỉ dựng menu; việc ghim, chia sẻ hay kết thúc đều thuộc về nơi mở
/// nó (khung chat có tin nhắn gốc, bảng tin thì không) — callback `null` nghĩa
/// là ẩn hẳn mục đó khỏi menu.
@immutable
class PollDialogActions {
  const PollDialogActions({
    this.isPinned,
    this.onTogglePin,
    this.onShareToGroup,
    this.onClosePoll,
  });

  /// Đọc lại mỗi lần mở menu để nhãn Ghim/Bỏ ghim khớp trạng thái mới nhất
  /// ngay cả khi người dùng vừa đổi nó trong lúc hộp thoại còn mở.
  final bool Function()? isPinned;

  final Future<void> Function()? onTogglePin;
  final Future<void> Function()? onShareToGroup;

  /// Chỉ truyền khi người xem thực sự kết thúc được bình chọn (người tạo hoặc
  /// quản trị viên, và bình chọn chưa đóng).
  final Future<void> Function()? onClosePoll;

  bool get hasAny =>
      onTogglePin != null || onShareToGroup != null || onClosePoll != null;
}

/// Feature 026 — khung hộp thoại bình chọn: **một khung, hai trang**.
///
/// Ảnh tham chiếu cho thấy trang "Chi tiết bình chọn" vẫn giữ nguyên hàng chân
/// (cài đặt · huỷ · xác nhận) của trang bỏ phiếu, tức nó là *trang con* trong
/// cùng một hộp thoại chứ không phải một lớp phủ chồng lên. Nút quay lại đổi
/// trang; nút đóng thoát cả khung.
Future<void> showPollDialog(
  BuildContext context, {
  required ValueListenable<Poll?> poll,
  required String myUserId,
  required String creatorLabel,
  required List<PollVoter> Function(List<String> userIds) resolveVoters,
  required Future<void> Function(List<String> optionIds) onSubmitVote,
  PollDialogPage initialPage = PollDialogPage.vote,
  PollDialogActions actions = const PollDialogActions(),
}) {
  final content = PollDialogView(
    poll: poll,
    myUserId: myUserId,
    creatorLabel: creatorLabel,
    resolveVoters: resolveVoters,
    onSubmitVote: onSubmitVote,
    initialPage: initialPage,
    actions: actions,
  );

  if (!usesMobileUi(context)) {
    // Trang "Chi tiết bình chọn" liệt kê người bỏ phiếu theo từng phương án nên
    // cần chỗ; khung nở theo cửa sổ nhưng vẫn chừa mép để không dính viền màn.
    final screen = MediaQuery.sizeOf(context);
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: _pollDialogMaxWidth.clamp(0, screen.width - 48),
            maxHeight: _pollDialogMaxHeight.clamp(0, screen.height - 96),
          ),
          child: content,
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.92,
      child: SafeArea(child: content),
    ),
  );
}

/// Kích thước khung hộp thoại bình chọn trên màn rộng.
const double _pollDialogMaxWidth = 520;
const double _pollDialogMaxHeight = 720;

class PollDialogView extends StatefulWidget {
  const PollDialogView({
    super.key,
    required this.poll,
    required this.myUserId,
    required this.creatorLabel,
    required this.resolveVoters,
    required this.onSubmitVote,
    this.initialPage = PollDialogPage.vote,
    this.actions = const PollDialogActions(),
  });

  final ValueListenable<Poll?> poll;
  final String myUserId;
  final String creatorLabel;
  final List<PollVoter> Function(List<String> userIds) resolveVoters;
  final Future<void> Function(List<String> optionIds) onSubmitVote;
  final PollDialogPage initialPage;

  /// Hành động sau nút bánh răng ở chân hộp thoại — mặc định không có mục nào,
  /// khi đó nút chỉ là biểu tượng tĩnh như trước.
  final PollDialogActions actions;

  @override
  State<PollDialogView> createState() => _PollDialogViewState();
}

class _PollDialogViewState extends State<PollDialogView> {
  late PollDialogPage _page = widget.initialPage;

  /// Cờ đánh dấu hộp thoại đang trong quá trình đóng để tránh bị `_onPollChanged`
  /// gọi `maybePop()` lần thứ 2 gây pop nhầm màn hình chat bên dưới.
  bool _isClosing = false;

  /// Neo của menu bánh răng — cần ô của chính nút, không phải của hộp thoại.
  final GlobalKey _settingsButtonKey = GlobalKey();

  /// Lựa chọn tạm của người dùng — chỉ gửi lên máy chủ khi bấm xác nhận.
  late Set<String> _selected = _selectionFromServer();
  bool _submitting = false;

  Set<String> _selectionFromServer() {
    final poll = widget.poll.value;
    if (poll == null) return <String>{};
    return poll.selectedOptionIds(widget.myUserId).toSet();
  }

  @override
  void initState() {
    super.initState();
    widget.poll.addListener(_onPollChanged);
  }

  @override
  void dispose() {
    widget.poll.removeListener(_onPollChanged);
    super.dispose();
  }

  void _close() {
    if (_isClosing) return;
    _isClosing = true;
    if (mounted) {
      Navigator.of(context).maybePop();
    }
  }

  void _onPollChanged() {
    if (!mounted || _isClosing) return;
    if (widget.poll.value == null) {
      final route = ModalRoute.of(context);
      if (route != null && route.isCurrent) {
        _close();
      }
      return;
    }
    setState(() {});
  }

  bool get _dirty {
    final fromServer = _selectionFromServer();
    return !setEquals(_selected, fromServer);
  }

  void _toggle(String optionId) {
    final poll = widget.poll.value;
    if (poll == null || poll.closed) return;
    setState(() {
      if (poll.allowMultiple) {
        _selected.contains(optionId)
            ? _selected.remove(optionId)
            : _selected.add(optionId);
      } else {
        _selected = _selected.contains(optionId) ? {} : {optionId};
      }
    });
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    try {
      await widget.onSubmitVote(_selected.toList());
      if (mounted) _close();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final poll = widget.poll.value;
    if (poll == null) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(),
        const Divider(height: 1, color: AppColors.divider),
        Flexible(
          child: _page == PollDialogPage.vote
              ? _buildVoteBody(poll)
              : PollDetailList(poll: poll, resolveVoters: widget.resolveVoters),
        ),
        const Divider(height: 1, color: AppColors.divider),
        _footer(),
      ],
    );
  }

  Widget _header() {
    final isDetail = _page == PollDialogPage.detail;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      child: Row(
        children: [
          if (isDetail)
            IconButton(
              icon: const Icon(Icons.arrow_back_ios_new, size: 16),
              tooltip: AppLocalizations.of(context)!.cancel,
              color: AppColors.textPrimary,
              onPressed: () => setState(() => _page = PollDialogPage.vote),
            )
          else
            const SizedBox(width: 12),
          Expanded(
            child: Text(
              isDetail
                  ? AppLocalizations.of(context)!.pollDetailTitle
                  : AppLocalizations.of(context)!.pollCreateTitle,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 19),
            tooltip: AppLocalizations.of(context)!.close,
            color: AppColors.textPrimary,
            onPressed: _close,
          ),
        ],
      ),
    );
  }

  Widget _buildVoteBody(Poll poll) {
    final l10n = AppLocalizations.of(context)!;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            poll.question,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.creatorLabel,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          // Tầng hộp thoại: dòng kiểu chọn có biểu tượng danh sách + kẻ ngăn.
          Row(
            children: [
              const Icon(
                Icons.format_list_bulleted,
                size: 16,
                color: AppColors.textPrimary,
              ),
              const SizedBox(width: 8),
              Text(
                poll.allowMultiple
                    ? l10n.pollAllowMultiple
                    : l10n.pollAllowSingle,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: AppColors.divider),
          const SizedBox(height: 10),
          _votersLink(poll),
          const SizedBox(height: 8),
          for (final option in poll.options)
            PollOptionRow(
              option: option,
              selected: _selected.contains(option.id),
              onTap: poll.closed ? null : () => _toggle(option.id),
              leading: _SelectCircle(
                selected: _selected.contains(option.id),
                onTap: poll.closed ? null : () => _toggle(option.id),
              ),
              trailingInside: _OptionVoterAvatars(
                voters: widget.resolveVoters(option.voterIds),
              ),
            ),
        ],
      ),
    );
  }

  Widget _votersLink(Poll poll) {
    final l10n = AppLocalizations.of(context)!;
    final label = poll.totalVoters == 0
        ? l10n.pollNoVotersYet
        : (poll.allowMultiple
              ? l10n.pollVoterSelectionSummary(
                  poll.totalVoters,
                  totalPollSelections(poll),
                )
              : l10n.pollVoterCount(poll.totalVoters));
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        mouseCursor: WidgetStateMouseCursor.clickable,
        onTap: () => setState(() => _page = PollDialogPage.detail),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.brandBlue,
                ),
              ),
            ),
            const Icon(Icons.arrow_right, size: 17, color: AppColors.brandBlue),
          ],
        ),
      ),
    );
  }

  /// Nút bánh răng ở góc trái chân hộp thoại. Không có hành động nào khả dụng
  /// (vd bình chọn mở từ nơi không ghim/chia sẻ được) → giữ biểu tượng tĩnh,
  /// tránh mở ra một menu rỗng.
  Widget _settingsButton() {
    final l10n = AppLocalizations.of(context)!;
    const icon = Icon(
      Icons.settings_outlined,
      size: 19,
      color: AppColors.textPrimary,
    );
    if (!widget.actions.hasAny) {
      return const Padding(padding: EdgeInsets.all(8), child: icon);
    }
    return IconButton(
      key: _settingsButtonKey,
      icon: icon,
      tooltip: l10n.pollOptionsHeader,
      visualDensity: VisualDensity.compact,
      onPressed: _openSettingsMenu,
    );
  }

  /// Menu neo vào mép dưới-trái của nút bánh răng — [showPollSettingsMenu] nhận
  /// toạ độ toàn cục nên phải quy đổi từ ô của chính nút.
  Future<void> _openSettingsMenu() async {
    final button =
        _settingsButtonKey.currentContext?.findRenderObject() as RenderBox?;
    if (button == null) return;
    final anchor = button.localToGlobal(Offset(0, button.size.height));

    final actions = widget.actions;
    final poll = widget.poll.value;
    final selected = await showPollSettingsMenu(
      context,
      globalPosition: anchor,
      isPinned: actions.isPinned?.call() ?? false,
      canTogglePin: actions.onTogglePin != null,
      canShare: actions.onShareToGroup != null,
      canClose: actions.onClosePoll != null && !(poll?.closed ?? true),
    );
    if (!mounted || selected == null) return;

    switch (selected) {
      case PollMenuAction.togglePin:
        await actions.onTogglePin?.call();
      case PollMenuAction.shareInGroup:
        await actions.onShareToGroup?.call();
      case PollMenuAction.closePoll:
        await actions.onClosePoll?.call();
      // Các mục điều hướng không có trong menu bánh răng — người dùng đã ở
      // trong hộp thoại rồi, và hộp thoại chỉ mở từ bình chọn gốc (thẻ chia sẻ
      // không mở được hộp thoại nên không có "Xem bình chọn").
      case PollMenuAction.vote:
      case PollMenuAction.viewDetail:
      case PollMenuAction.openSource:
        break;
    }
  }

  Widget _footer() {
    final l10n = AppLocalizations.of(context)!;
    final canConfirm = _dirty && !_submitting;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Row(
        children: [
          _settingsButton(),
          const Spacer(),
          TextButton(
            onPressed: _close,
            style: TextButton.styleFrom(
              backgroundColor: const Color(0xFFEBECF0),
              foregroundColor: AppColors.textPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: Text(
              l10n.cancel,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: canConfirm ? _submit : null,
            style: TextButton.styleFrom(
              backgroundColor: canConfirm
                  ? AppColors.brandBlue
                  : const Color(0xFF9EC5FF),
              foregroundColor: Colors.white,
              disabledBackgroundColor: const Color(0xFF9EC5FF),
              disabledForegroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            child: Text(
              l10n.confirm,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ô chọn hình tròn — **luôn tròn**, kể cả bình chọn cho chọn nhiều phương án
/// (đúng như ảnh tham chiếu).
class _SelectCircle extends StatelessWidget {
  const _SelectCircle({required this.selected, this.onTap});

  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 21,
          height: 21,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? AppColors.brandBlue : Colors.transparent,
            border: Border.all(
              color: selected ? AppColors.brandBlue : const Color(0xFFC5CCD6),
              width: 1.6,
            ),
          ),
          child: selected
              ? const Icon(Icons.check, size: 14, color: Colors.white)
              : null,
        ),
      ),
    );
  }
}

/// Ảnh đại diện người bỏ phiếu, hiển thị **bên trong** khối phương án.
class _OptionVoterAvatars extends StatelessWidget {
  const _OptionVoterAvatars({required this.voters});

  final List<PollVoter> voters;

  static const int _maxShown = 3;

  @override
  Widget build(BuildContext context) {
    if (voters.isEmpty) return const SizedBox.shrink();
    final shown = voters.take(_maxShown).toList();
    final extra = voters.length - shown.length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final voter in shown)
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: AvatarWithPresence(
              displayName: voter.displayName,
              seed: voter.userId,
              avatar: voter.avatar,
              size: 21,
            ),
          ),
        if (extra > 0)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              '+$extra',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}
