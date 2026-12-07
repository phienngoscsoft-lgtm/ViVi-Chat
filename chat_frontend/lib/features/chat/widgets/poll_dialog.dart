import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Feature Bình chọn — dialog tạo poll (Zalo-style). Câu hỏi + 2..10 phương án
/// (thêm/bớt động) + tuỳ chọn "Chọn nhiều phương án". Trả về Map:
/// `{question, options: List<String>, allowMultiple}` qua `Navigator.pop`.
class PollDialog extends StatefulWidget {
  const PollDialog({super.key});

  @override
  State<PollDialog> createState() => _PollDialogState();
}

class _PollDialogState extends State<PollDialog> {
  static const int _maxOptions = 10;

  final _questionCtrl = TextEditingController();
  final List<TextEditingController> _optionCtrls = [
    TextEditingController(),
    TextEditingController(),
  ];
  bool _allowMultiple = false;

  @override
  void dispose() {
    _questionCtrl.dispose();
    for (final c in _optionCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  void _addOption() {
    if (_optionCtrls.length >= _maxOptions) return;
    setState(() => _optionCtrls.add(TextEditingController()));
  }

  void _removeOption(int index) {
    if (_optionCtrls.length <= 2) return;
    setState(() {
      _optionCtrls.removeAt(index).dispose();
    });
  }

  void _submit() {
    final l10n = AppLocalizations.of(context)!;
    final question = _questionCtrl.text.trim();
    if (question.isEmpty) {
      AppToast.show(context, l10n.pollEnterQuestion);
      return;
    }
    final options = _optionCtrls
        .map((c) => c.text.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (options.length < 2) {
      AppToast.show(context, l10n.pollNeedMinOptions);
      return;
    }
    Navigator.of(context).pop({
      'question': question,
      'options': options,
      'allowMultiple': _allowMultiple,
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 310, maxHeight: 430),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 6, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.pollCreateTitle,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _questionCtrl,
                      autofocus: true,
                      maxLength: 500,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        hintText: l10n.pollQuestionLabel,
                        border: const OutlineInputBorder(),
                        counterText: '',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.pollOptionLabel,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (int i = 0; i < _optionCtrls.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _optionCtrls[i],
                                maxLength: 200,
                                style: const TextStyle(fontSize: 14),
                                decoration: InputDecoration(
                                  hintText: l10n.pollOptionPlaceholder(i + 1),
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                  counterText: '',
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                ),
                              ),
                            ),
                            if (_optionCtrls.length > 2)
                              IconButton(
                                tooltip: l10n.pollDeleteOption,
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(
                                  minWidth: 34,
                                  minHeight: 34,
                                ),
                                padding: EdgeInsets.zero,
                                icon: const Icon(
                                  Icons.remove_circle_outline,
                                  size: 20,
                                  color: AppColors.textSecondary,
                                ),
                                onPressed: () => _removeOption(i),
                              ),
                          ],
                        ),
                      ),
                    if (_optionCtrls.length < _maxOptions)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _addOption,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.add, size: 17),
                          label: Text(
                            l10n.pollAddOption,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                        ),
                      ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.pollAllowMultiple,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        Transform.scale(
                          scale: 0.85,
                          child: Switch(
                            value: _allowMultiple,
                            activeThumbColor: AppColors.brandBlue,
                            onChanged: (v) =>
                                setState(() => _allowMultiple = v),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      l10n.cancel,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brandBlue,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _submit,
                    child: Text(
                      l10n.createShort,
                      style: const TextStyle(fontSize: 14),
                    ), // Or l10n.pollCreateTitle / create button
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
