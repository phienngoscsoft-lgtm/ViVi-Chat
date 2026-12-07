import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_toast.dart';
import '../../../data/api_client.dart';
import '../call_controller.dart';
import '../../../core/call/call_interaction_constants.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 022 — Sheet tạo bình chọn, CHỈ host mở được (gate ở nơi gọi, FR-014).
/// Nhập câu hỏi, chọn kiểu single/multiple, thêm/xoá 2..[kMaxPollOptions] phương
/// án rồi gọi controller.createPoll (T022).
Future<void> showPollCreateSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1D3038),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _PollCreateConnector(),
  );
}

class _PollCreateConnector extends ConsumerWidget {
  const _PollCreateConnector();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PollCreateView(
      onCreate: (question, type, options) async {
        try {
          await ref
              .read(callControllerProvider.notifier)
              .createPoll(question: question, type: type, options: options);
          if (context.mounted) Navigator.of(context).pop();
        } on ApiException catch (e) {
          if (!context.mounted) return;
          // 409 = đã có bình chọn đang mở (R6) — nhắc host đóng cái cũ trước.
          final message = e.code == 'CONFLICT'
              ? AppLocalizations.of(context)!.pollAlreadyOpen
              : AppLocalizations.of(context)!.pollCreateFailedShort;
          AppToast.show(context, message);
        }
      },
    );
  }
}

/// Phần thuần UI (tách khỏi provider để test trực tiếp): quản lý form + validate
/// tại chỗ, phát kết quả qua [onCreate].
class PollCreateView extends StatefulWidget {
  final Future<void> Function(
    String question,
    String type,
    List<String> options,
  )
  onCreate;

  const PollCreateView({super.key, required this.onCreate});

  @override
  State<PollCreateView> createState() => _PollCreateViewState();
}

class _PollCreateViewState extends State<PollCreateView> {
  final _questionController = TextEditingController();
  final _optionControllers = <TextEditingController>[
    TextEditingController(),
    TextEditingController(),
  ];
  String _type = kPollTypeSingle;
  bool _submitting = false;

  @override
  void dispose() {
    _questionController.dispose();
    for (final c in _optionControllers) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _isValid {
    if (_questionController.text.trim().isEmpty) return false;
    final filled = _optionControllers
        .where((c) => c.text.trim().isNotEmpty)
        .length;
    return filled >= kMinPollOptions;
  }

  void _addOption() {
    if (_optionControllers.length >= kMaxPollOptions) return;
    setState(() => _optionControllers.add(TextEditingController()));
  }

  void _removeOption(int index) {
    if (_optionControllers.length <= kMinPollOptions) return;
    setState(() {
      _optionControllers.removeAt(index).dispose();
    });
  }

  Future<void> _submit() async {
    if (!_isValid || _submitting) return;
    final options = _optionControllers
        .map((c) => c.text.trim())
        .where((t) => t.isNotEmpty)
        .toList(growable: false);
    setState(() => _submitting = true);
    try {
      await widget.onCreate(_questionController.text.trim(), _type, options);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(context)!.createPollButton,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('poll-question-input'),
                controller: _questionController,
                maxLength: kPollQuestionMaxLength,
                style: const TextStyle(color: Colors.white),
                onChanged: (_) => setState(() {}),
                decoration: _inputDecoration(
                  AppLocalizations.of(context)!.question,
                ),
              ),
              const SizedBox(height: 8),
              _typeSelector(),
              const SizedBox(height: 12),
              for (var i = 0; i < _optionControllers.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: Key('poll-option-input-$i'),
                          controller: _optionControllers[i],
                          maxLength: kPollOptionMaxLength,
                          buildCounter:
                              (
                                _, {
                                required currentLength,
                                required isFocused,
                                maxLength,
                              }) => null,
                          style: const TextStyle(color: Colors.white),
                          onChanged: (_) => setState(() {}),
                          decoration: _inputDecoration(
                            AppLocalizations.of(context)!.optionNumber(i + 1),
                          ),
                        ),
                      ),
                      if (_optionControllers.length > kMinPollOptions)
                        IconButton(
                          key: Key('poll-option-remove-$i'),
                          icon: const Icon(Icons.close, color: Colors.white54),
                          onPressed: () => _removeOption(i),
                        ),
                    ],
                  ),
                ),
              if (_optionControllers.length < kMaxPollOptions)
                TextButton.icon(
                  key: const Key('poll-add-option'),
                  onPressed: _addOption,
                  icon: const Icon(Icons.add, color: Colors.white),
                  label: Text(
                    AppLocalizations.of(context)!.pollAddOption,
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('poll-create-submit'),
                  onPressed: _isValid && !_submitting ? _submit : null,
                  child: Text(AppLocalizations.of(context)!.startPoll),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _typeSelector() {
    return SegmentedButton<String>(
      key: const Key('poll-type-selector'),
      showSelectedIcon: false,
      segments: [
        ButtonSegment<String>(
          value: kPollTypeSingle,
          label: Text(AppLocalizations.of(context)!.singleChoice),
        ),
        ButtonSegment<String>(
          value: kPollTypeMultiple,
          label: Text(AppLocalizations.of(context)!.multipleChoice),
        ),
      ],
      selected: {_type},
      onSelectionChanged: (selected) => setState(() => _type = selected.first),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white38),
      filled: true,
      fillColor: Colors.white10,
      counterStyle: const TextStyle(color: Colors.white38),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
    );
  }
}
