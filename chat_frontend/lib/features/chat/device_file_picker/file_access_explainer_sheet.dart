import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';

enum FileAccessChoice { allow, useSystemPicker }

/// Lựa chọn ở màn giải thích quyền. `null` [choice] = người dùng đóng sheet.
@immutable
class FileAccessExplainerResult {
  const FileAccessExplainerResult({this.choice, required this.dontAskAgain});

  final FileAccessChoice? choice;
  final bool dontAskAgain;
}

/// Màn giải thích vì sao cần quyền "Truy cập tất cả tệp" (FR-004).
Future<FileAccessExplainerResult> showFileAccessExplainerSheet(
  BuildContext context,
) async {
  var dontAskAgain = false;
  final choice = await showModalBottomSheet<FileAccessChoice>(
    context: context,
    useRootNavigator: true,
    backgroundColor: AppColors.paneBg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => FileAccessExplainerSheet(
      onDontAskAgainChanged: (value) => dontAskAgain = value,
    ),
  );
  return FileAccessExplainerResult(choice: choice, dontAskAgain: dontAskAgain);
}

class FileAccessExplainerSheet extends StatefulWidget {
  const FileAccessExplainerSheet({
    super.key,
    required this.onDontAskAgainChanged,
  });

  final ValueChanged<bool> onDontAskAgainChanged;

  @override
  State<FileAccessExplainerSheet> createState() =>
      _FileAccessExplainerSheetState();
}

class _FileAccessExplainerSheetState extends State<FileAccessExplainerSheet> {
  bool _dontAskAgain = false;

  void _setDontAskAgain(bool? value) {
    setState(() => _dontAskAgain = value ?? false);
    widget.onDontAskAgainChanged(_dontAskAgain);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.folder_shared_outlined,
              size: 48,
              color: AppColors.brandBlue,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.fileAccessExplainerTitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.fileAccessExplainerBody,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(FileAccessChoice.allow),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.brandBlue,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(l10n.fileAccessExplainerAllow),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pop(FileAccessChoice.useSystemPicker),
              child: Text(l10n.fileAccessExplainerUseSystemPicker),
            ),
            CheckboxListTile(
              value: _dontAskAgain,
              onChanged: _setDontAskAgain,
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.fileAccessExplainerDontAskAgain),
            ),
          ],
        ),
      ),
    );
  }
}
