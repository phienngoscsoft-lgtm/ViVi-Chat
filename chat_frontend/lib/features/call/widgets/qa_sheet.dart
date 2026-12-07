import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_toast.dart';
import '../../../data/api_client.dart';
import '../../../data/models/call_interaction.dart';
import '../../../services/auth_storage.dart';
import '../../../services/call_media_service.dart';
import '../call_controller.dart';
import '../../../core/call/call_interaction_constants.dart';
import '../call_participant_names.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 022 — Sheet Hỏi–Đáp (T030/T036). Ô nhập câu hỏi + danh sách đã xếp
/// ưu tiên theo upvote (desc) rồi mới nhất; nút upvote + số đếm (đổi theo
/// upvotedByMe); badge đã/chưa trả lời; nút "đã trả lời" CHỈ host thấy.
Future<void> showQaSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1D3038),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _QaSheetConnector(),
  );
}

class _QaSheetConnector extends ConsumerStatefulWidget {
  const _QaSheetConnector();

  @override
  ConsumerState<_QaSheetConnector> createState() => _QaSheetConnectorState();
}

class _QaSheetConnectorState extends ConsumerState<_QaSheetConnector> {
  @override
  void initState() {
    super.initState();
    // Snapshot khi mở lần đầu / join giữa chừng (FR-015/016).
    Future.microtask(
      () => ref.read(callControllerProvider.notifier).loadQuestionSnapshot(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final questions = ref.watch(
      callControllerProvider.select((s) => s.questions),
    );
    final initiatorId = ref.watch(
      callControllerProvider.select((s) => s.initiatorId),
    );
    final myId = ref.watch(myUserIdProvider).valueOrNull;
    final isHost = myId != null && myId == initiatorId;
    final controller = ref.read(callControllerProvider.notifier);
    final media = ref.read(callMediaServiceProvider);

    // Ánh xạ identity → tên hiển thị từ các ô hiện tại (đẹp hơn hiện raw id).
    // Tên gợi nhớ người xem tự đặt được ưu tiên, để cùng một người không mang
    // hai tên ở lưới video và ở bảng hỏi đáp.
    final preferredNames = ref.watch(callParticipantNamesProvider);
    final names = <String, String>{
      for (final tile in media.remoteParticipants())
        tile.identity: callDisplayName(
          preferredNames,
          tile.identity,
          tile.name,
        ),
      if (media.localTile() != null)
        media.localTile()!.identity: media.localTile()!.name,
    };

    return QaSheetView(
      questions: questions,
      isHost: isHost,
      myId: myId,
      resolveName: (askerId) => names[askerId],
      onAsk: (text) async {
        try {
          await controller.askQuestion(text);
        } on ApiException catch (e) {
          if (!context.mounted) return;
          final message = e.code == 'VALIDATION_FAILED'
              ? AppLocalizations.of(context)!.questionInvalid
              : AppLocalizations.of(context)!.questionSendFailed;
          AppToast.show(context, message);
        }
      },
      onUpvote: (id, up) async {
        try {
          await controller.upvoteQuestion(id, up: up);
        } on ApiException {
          if (context.mounted) {
            AppToast.show(context, AppLocalizations.of(context)!.upvoteFailed);
          }
        }
      },
      onAnswer: (id, answered) async {
        try {
          await controller.answerQuestion(id, answered: answered);
        } on ApiException {
          if (context.mounted) {
            AppToast.show(
              context,
              AppLocalizations.of(context)!.statusUpdateFailed,
            );
          }
        }
      },
    );
  }
}

/// Phần thuần UI của sheet Q&A — tách khỏi provider để test trực tiếp.
class QaSheetView extends StatefulWidget {
  final List<QuestionView> questions;
  final bool isHost;
  final String? myId;

  /// Ánh xạ askerId → tên hiển thị (null nếu không rõ → fallback).
  final String? Function(String askerId)? resolveName;
  final Future<void> Function(String text) onAsk;
  final Future<void> Function(String questionId, bool up) onUpvote;
  final Future<void> Function(String questionId, bool answered) onAnswer;

  const QaSheetView({
    super.key,
    required this.questions,
    required this.isHost,
    required this.myId,
    this.resolveName,
    required this.onAsk,
    required this.onUpvote,
    required this.onAnswer,
  });

  @override
  State<QaSheetView> createState() => _QaSheetViewState();
}

class _QaSheetViewState extends State<QaSheetView> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.onAsk(text);
      if (mounted) _controller.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('❓', style: TextStyle(fontSize: 18)),
                const SizedBox(width: 8),
                Text(
                  AppLocalizations.of(
                    context,
                  )!.qaWithCount(widget.questions.length),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (widget.questions.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  AppLocalizations.of(context)!.noQuestions,
                  style: TextStyle(color: Colors.white54),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.questions.length,
                  itemBuilder: (context, index) {
                    final question = widget.questions[index];
                    return _QuestionRow(
                      question: question,
                      isHost: widget.isHost,
                      askerLabel: _askerLabel(question),
                      onUpvote: () =>
                          widget.onUpvote(question.id, !question.upvotedByMe),
                      onToggleAnswered: () =>
                          widget.onAnswer(question.id, !question.answered),
                    );
                  },
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('qa-input'),
                    controller: _controller,
                    maxLength: kQuestionTextMaxLength,
                    minLines: 1,
                    maxLines: 3,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: AppLocalizations.of(context)!.askQuestionHint,
                      hintStyle: const TextStyle(color: Colors.white38),
                      filled: true,
                      fillColor: Colors.white10,
                      counterText: '',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  key: const Key('qa-send'),
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.send, color: Colors.lightBlueAccent),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _askerLabel(QuestionView question) {
    if (question.askerId == widget.myId)
      return AppLocalizations.of(context)!.you;
    return widget.resolveName?.call(question.askerId) ??
        AppLocalizations.of(context)!.participant;
  }
}

class _QuestionRow extends StatelessWidget {
  final QuestionView question;
  final bool isHost;
  final String askerLabel;
  final VoidCallback onUpvote;
  final VoidCallback onToggleAnswered;

  const _QuestionRow({
    required this.question,
    required this.isHost,
    required this.askerLabel,
    required this.onUpvote,
    required this.onToggleAnswered,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: Key('qa-item-${question.id}'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cụm upvote: mũi tên + số, đổi màu khi chính mình đã upvote.
          Column(
            children: [
              IconButton(
                key: Key('qa-upvote-${question.id}'),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: onUpvote,
                icon: Icon(
                  question.upvotedByMe
                      ? Icons.arrow_drop_up
                      : Icons.arrow_drop_up_outlined,
                  color: question.upvotedByMe
                      ? Colors.lightBlueAccent
                      : Colors.white54,
                ),
              ),
              Text(
                '${question.upvoteCount}',
                key: Key('qa-upvote-count-${question.id}'),
                style: TextStyle(
                  color: question.upvotedByMe
                      ? Colors.lightBlueAccent
                      : Colors.white70,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  question.text,
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 2),
                Text(
                  askerLabel,
                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (question.answered)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: _AnsweredBadge(),
            ),
          if (isHost)
            TextButton(
              key: Key('qa-answer-${question.id}'),
              onPressed: onToggleAnswered,
              child: Text(
                question.answered
                    ? AppLocalizations.of(context)!.removeBookmark
                    : AppLocalizations.of(context)!.answered,
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _AnsweredBadge extends StatelessWidget {
  const _AnsweredBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        AppLocalizations.of(context)!.answered,
        key: Key('qa-answered-badge'),
        style: TextStyle(color: Colors.greenAccent, fontSize: 11),
      ),
    );
  }
}
