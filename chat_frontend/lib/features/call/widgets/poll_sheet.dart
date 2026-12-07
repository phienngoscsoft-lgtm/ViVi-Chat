import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_toast.dart';
import '../../../data/api_client.dart';
import '../../../data/models/call_interaction.dart';
import '../../../services/auth_storage.dart';
import '../call_controller.dart';
import 'poll_create_sheet.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 022 — Sheet bình chọn (T023). Hiển thị poll đang mở để bỏ phiếu
/// (single = một lựa chọn, multiple = nhiều lựa chọn), KHOÁ sau khi đã gửi
/// (myVote != null), hiển thị số phiếu/tỷ lệ realtime; khi đóng hiện kết quả
/// cuối. Host còn thấy nút đóng bình chọn và (khi chưa có poll) nút tạo mới.
Future<void> showPollSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1D3038),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _PollSheetConnector(),
  );
}

class _PollSheetConnector extends ConsumerStatefulWidget {
  const _PollSheetConnector();

  @override
  ConsumerState<_PollSheetConnector> createState() =>
      _PollSheetConnectorState();
}

class _PollSheetConnectorState extends ConsumerState<_PollSheetConnector> {
  @override
  void initState() {
    super.initState();
    // Nạp snapshot khi mở sheet lần đầu / join giữa chừng (FR-015/016).
    Future.microtask(
      () => ref.read(callControllerProvider.notifier).loadPollSnapshot(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final poll = ref.watch(callControllerProvider.select((s) => s.activePoll));
    final initiatorId = ref.watch(
      callControllerProvider.select((s) => s.initiatorId),
    );
    final myId = ref.watch(myUserIdProvider).valueOrNull;
    final isHost = myId != null && myId == initiatorId;
    final controller = ref.read(callControllerProvider.notifier);

    if (poll == null) {
      return _EmptyPoll(
        isHost: isHost,
        onCreate: () {
          Navigator.of(context).pop();
          showPollCreateSheet(context);
        },
      );
    }

    return PollSheetView(
      poll: poll,
      isHost: isHost,
      onSubmitVote: (optionIds) async {
        try {
          await controller.submitVote(poll.id, optionIds);
        } on ApiException catch (e) {
          if (!context.mounted) return;
          final message = e.code == 'CONFLICT'
              ? AppLocalizations.of(context)!.voteLockedOrClosed
              : AppLocalizations.of(context)!.voteSendFailed;
          AppToast.show(context, message);
        }
      },
      onClose: () async {
        try {
          await controller.closePoll(poll.id);
        } on ApiException {
          if (context.mounted) {
            AppToast.show(
              context,
              AppLocalizations.of(context)!.closePollFailedShort,
            );
          }
        }
      },
    );
  }
}

class _EmptyPoll extends StatelessWidget {
  final bool isHost;
  final VoidCallback onCreate;

  const _EmptyPoll({required this.isHost, required this.onCreate});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              AppLocalizations.of(context)!.boardEmptyPoll,
              style: TextStyle(color: Colors.white70),
            ),
            if (isHost) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('poll-empty-create'),
                onPressed: onCreate,
                icon: const Icon(Icons.add_chart),
                label: Text(AppLocalizations.of(context)!.createPollButton),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Phần thuần UI của sheet bình chọn — tách khỏi provider để test trực tiếp.
class PollSheetView extends StatefulWidget {
  final PollView poll;
  final bool isHost;
  final Future<void> Function(List<String> optionIds) onSubmitVote;
  final Future<void> Function() onClose;

  const PollSheetView({
    super.key,
    required this.poll,
    required this.isHost,
    required this.onSubmitVote,
    required this.onClose,
  });

  @override
  State<PollSheetView> createState() => _PollSheetViewState();
}

class _PollSheetViewState extends State<PollSheetView> {
  /// Lựa chọn đang chọn (chưa gửi) — người dùng đổi thoải mái trước khi bấm gửi.
  final _selected = <String>{};
  bool _submitting = false;

  /// Chỉ hiển thị kết quả (không cho vote) khi poll đã đóng hoặc mình đã bỏ phiếu
  /// (khoá sau submit — R3).
  bool get _showResults => widget.poll.closed || widget.poll.hasVoted;

  bool get _canSubmit {
    if (_submitting || _showResults) return false;
    if (widget.poll.isMultiple) return _selected.isNotEmpty;
    return _selected.length == 1;
  }

  void _toggle(String optionId) {
    setState(() {
      if (widget.poll.isMultiple) {
        _selected.contains(optionId)
            ? _selected.remove(optionId)
            : _selected.add(optionId);
      } else {
        _selected
          ..clear()
          ..add(optionId);
      }
    });
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _submitting = true);
    try {
      await widget.onSubmitVote(_selected.toList(growable: false));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final poll = widget.poll;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('📊', style: TextStyle(fontSize: 18)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    poll.question,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (poll.closed)
                  Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Text(
                      AppLocalizations.of(context)!.closedLabel,
                      key: Key('poll-closed-badge'),
                      style: TextStyle(
                        color: Colors.orangeAccent,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final option in poll.options)
                      _showResults
                          ? _ResultRow(
                              option: option,
                              totalVotes: poll.totalVotes,
                              mine:
                                  poll.myVote?.contains(option.optionId) ??
                                  false,
                            )
                          : _ChoiceRow(
                              option: option,
                              multiple: poll.isMultiple,
                              selected: _selected.contains(option.optionId),
                              onTap: () => _toggle(option.optionId),
                            ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (!_showResults)
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('poll-submit-vote'),
                  onPressed: _canSubmit ? _submit : null,
                  child: Text(AppLocalizations.of(context)!.submitVote),
                ),
              )
            else if (poll.hasVoted && !poll.closed)
              Text(
                AppLocalizations.of(context)!.voteLocked,
                key: Key('poll-voted-note'),
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            if (widget.isHost && !poll.closed) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  key: const Key('poll-close'),
                  onPressed: widget.onClose,
                  child: Text(
                    AppLocalizations.of(context)!.closePoll,
                    style: TextStyle(color: Colors.orangeAccent),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Một phương án đang cho chọn (chưa gửi). Dùng icon thay cho Radio/Checkbox
/// (đã deprecated ở Flutter 3.32+) để tự chủ style và tránh cảnh báo.
class _ChoiceRow extends StatelessWidget {
  final OptionResult option;
  final bool multiple;
  final bool selected;
  final VoidCallback onTap;

  const _ChoiceRow({
    required this.option,
    required this.multiple,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final IconData icon = multiple
        ? (selected ? Icons.check_box : Icons.check_box_outline_blank)
        : (selected
              ? Icons.radio_button_checked
              : Icons.radio_button_unchecked);
    return InkWell(
      mouseCursor: WidgetStateMouseCursor.clickable,
      key: Key('poll-option-${option.optionId}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(
              icon,
              color: selected ? Colors.lightBlueAccent : Colors.white54,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                option.text,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Một phương án ở chế độ kết quả: thanh tỷ lệ + số phiếu. Ô của mình được đánh
/// dấu để phân biệt lựa chọn đã chốt.
class _ResultRow extends StatelessWidget {
  final OptionResult option;
  final int totalVotes;
  final bool mine;

  const _ResultRow({
    required this.option,
    required this.totalVotes,
    required this.mine,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = totalVotes == 0 ? 0.0 : option.voteCount / totalVotes;
    final percent = (ratio * 100).round();
    return Padding(
      key: Key('poll-result-${option.optionId}'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (mine)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.check_circle,
                    size: 16,
                    color: Colors.lightBlueAccent,
                  ),
                ),
              Expanded(
                child: Text(
                  option.text,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              Text(
                '${option.voteCount} · $percent%',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: Colors.white12,
              valueColor: AlwaysStoppedAnimation(
                mine ? Colors.lightBlueAccent : Colors.white38,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
