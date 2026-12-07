import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/attachment_repository.dart';
import '../../../l10n/app_localizations.dart';
import '../../../services/device_files_service.dart';
import 'device_file_picker_controller.dart';
import 'device_file_picker_preferences.dart';
import 'device_file_tile.dart';

/// Kết quả một lần mở màn chọn tệp.
sealed class DeviceFilePickerOutcome {
  const DeviceFilePickerOutcome();
}

class DeviceFilesSelected extends DeviceFilePickerOutcome {
  const DeviceFilesSelected(this.files);

  /// Theo đúng thứ tự người dùng tích — cũng là thứ tự gửi.
  final List<DeviceFile> files;
}

/// Mở trình chọn hệ thống (Duyệt thêm…, Dùng trình chọn của máy, Không hỏi lại).
class BrowseSystemPicker extends DeviceFilePickerOutcome {
  const BrowseSystemPicker();
}

class DeviceFilePickerCancelled extends DeviceFilePickerOutcome {
  const DeviceFilePickerCancelled();
}

/// Tỉ lệ chiều cao sheet so với màn hình — chừa một dải trên để thấy khung chat
/// phía sau, giống trình chọn tệp của iOS.
const double _sheetHeightFactor = 0.94;
const int _gridColumns = 3;

/// Khoảng trống cuối danh sách để thanh "Chọn tất cả / Bỏ chọn" nổi không che
/// ô cuối.
const double _floatingBarClearance = 88;

Future<DeviceFilePickerOutcome> showDeviceFilePickerSheet(
  BuildContext context,
) async {
  final outcome = await showModalBottomSheet<DeviceFilePickerOutcome>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    backgroundColor: AppColors.paneAltBg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const FractionallySizedBox(
      heightFactor: _sheetHeightFactor,
      child: DeviceFilePickerSheet(),
    ),
  );
  return outcome ?? const DeviceFilePickerCancelled();
}

class DeviceFilePickerSheet extends ConsumerWidget {
  const DeviceFilePickerSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(deviceFilePickerControllerProvider);
    return Stack(
      children: [
        Column(
          children: [
            _Header(state: state),
            const _SearchField(),
            Expanded(child: _FileArea(state: state)),
          ],
        ),
        if (state.visibleFiles.isNotEmpty)
          const Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: _SelectionBar(),
          ),
      ],
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.state});

  final DeviceFilePickerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final controller = ref.read(deviceFilePickerControllerProvider.notifier);
    final isGrid = state.viewMode == DeviceFileViewMode.grid;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            icon: const Icon(Icons.close),
            onPressed: () =>
                Navigator.of(context).pop(const DeviceFilePickerCancelled()),
          ),
          Expanded(
            child: Text(
              l10n.deviceFilePickerTitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            tooltip: isGrid
                ? l10n.deviceFilePickerListView
                : l10n.deviceFilePickerGridView,
            icon: Icon(isGrid ? Icons.view_list : Icons.grid_view),
            onPressed: controller.toggleViewMode,
          ),
          FilledButton(
            onPressed: state.canSend
                ? () => Navigator.of(
                    context,
                  ).pop(DeviceFilesSelected(controller.selectedFiles()))
                : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.brandBlue,
              shape: const StadiumBorder(),
            ),
            child: Text(l10n.deviceFilePickerSend(state.selectedUris.length)),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends ConsumerWidget {
  const _SearchField();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: TextField(
        onChanged: ref
            .read(deviceFilePickerControllerProvider.notifier)
            .setQuery,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: l10n.deviceFilePickerSearchHint,
          prefixIcon: const Icon(Icons.search),
          filled: true,
          fillColor: AppColors.paneBg,
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

class _FileArea extends ConsumerWidget {
  const _FileArea({required this.state});

  final DeviceFilePickerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    if (state.loadingFirstPage) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.visibleFiles.isEmpty) {
      final message = state.loadError
          ? l10n.deviceFilePickerLoadFailed
          : state.query.isEmpty
          ? l10n.deviceFilePickerEmpty
          : l10n.deviceFilePickerNoResults;
      return _EmptyState(message: message);
    }
    return CustomScrollView(
      slivers: [
        if (state.viewMode == DeviceFileViewMode.grid)
          _FileGrid(state: state)
        else
          _FileList(state: state),
        const SliverToBoxAdapter(child: _BrowseMoreButton()),
        const SliverToBoxAdapter(
          child: SizedBox(height: _floatingBarClearance),
        ),
      ],
    );
  }
}

class _FileGrid extends ConsumerWidget {
  const _FileGrid({required this.state});

  final DeviceFilePickerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: _gridColumns,
          childAspectRatio: 0.66,
        ),
        itemCount: state.visibleFiles.length,
        itemBuilder: (context, index) {
          final file = state.visibleFiles[index];
          return DeviceFileGridTile(
            key: ValueKey(file.uri),
            file: file,
            selected: state.isSelected(file),
            onTap: () => _toggleFile(context, ref, file),
          );
        },
      ),
    );
  }
}

class _FileList extends ConsumerWidget {
  const _FileList({required this.state});

  final DeviceFilePickerState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SliverList.builder(
      itemCount: state.visibleFiles.length,
      itemBuilder: (context, index) {
        final file = state.visibleFiles[index];
        return DeviceFileListTile(
          key: ValueKey(file.uri),
          file: file,
          selected: state.isSelected(file),
          onTap: () => _toggleFile(context, ref, file),
        );
      },
    );
  }
}

void _toggleFile(BuildContext context, WidgetRef ref, DeviceFile file) {
  final rejection = ref
      .read(deviceFilePickerControllerProvider.notifier)
      .toggle(file);
  _showRejection(context, rejection, fileName: file.name);
}

void _showRejection(
  BuildContext context,
  SelectionRejection? rejection, {
  String? fileName,
}) {
  if (rejection == null) return;
  final l10n = AppLocalizations.of(context)!;
  final message = switch (rejection) {
    SelectionRejection.oversize => l10n.errFileTooLarge(
      fileName ?? '',
      AttachmentRepository.maxGenericFileMb,
    ),
    SelectionRejection.limitReached => l10n.deviceFilePickerLimitReached(
      DeviceFilePickerController.maxSelectableFiles,
    ),
  };
  AppToast.show(context, message);
}

class _SelectionBar extends ConsumerWidget {
  const _SelectionBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final controller = ref.read(deviceFilePickerControllerProvider.notifier);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: _PillButton(
            label: l10n.deviceFilePickerSelectAll,
            onPressed: () =>
                _showRejection(context, controller.selectAllVisible()),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: _PillButton(
            label: l10n.deviceFilePickerDeselectAll,
            onPressed: controller.clearSelection,
          ),
        ),
      ],
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.paneBg,
      elevation: 3,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, color: AppColors.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _BrowseMoreButton extends StatelessWidget {
  const _BrowseMoreButton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: TextButton.icon(
          icon: const Icon(Icons.folder_open),
          label: Text(AppLocalizations.of(context)!.deviceFilePickerBrowseMore),
          onPressed: () =>
              Navigator.of(context).pop(const BrowseSystemPicker()),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.insert_drive_file_outlined,
            size: 48,
            color: AppColors.textSecondary,
          ),
          const SizedBox(height: 12),
          Text(message, style: const TextStyle(color: AppColors.textSecondary)),
          const _BrowseMoreButton(),
        ],
      ),
    );
  }
}
