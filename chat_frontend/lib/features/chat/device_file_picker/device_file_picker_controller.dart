import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/text/vietnamese_fold.dart';
import '../../../data/attachment_repository.dart';
import '../../../services/device_files_service.dart';
import 'device_file_picker_preferences.dart';

/// Lý do một thao tác chọn bị từ chối — màn hình dịch ra thông báo.
enum SelectionRejection { oversize, limitReached }

@immutable
class DeviceFilePickerState {
  const DeviceFilePickerState({
    this.files = const [],
    this.visibleFiles = const [],
    this.loadingFirstPage = true,
    this.loadedAll = false,
    this.loadError = false,
    this.query = '',
    this.selectedUris = const [],
    this.viewMode = DeviceFileViewMode.grid,
  });

  /// Mọi tệp đã nạp, mới sửa nhất trước.
  final List<DeviceFile> files;

  /// [files] sau khi lọc theo [query].
  final List<DeviceFile> visibleFiles;
  final bool loadingFirstPage;
  final bool loadedAll;
  final bool loadError;
  final String query;

  /// Thứ tự tích — cũng là thứ tự gửi (FR-017, FR-022).
  final List<String> selectedUris;
  final DeviceFileViewMode viewMode;

  bool get canSend => selectedUris.isNotEmpty;

  bool isSelected(DeviceFile file) => selectedUris.contains(file.uri);

  DeviceFilePickerState copyWith({
    List<DeviceFile>? files,
    List<DeviceFile>? visibleFiles,
    bool? loadingFirstPage,
    bool? loadedAll,
    bool? loadError,
    String? query,
    List<String>? selectedUris,
    DeviceFileViewMode? viewMode,
  }) {
    return DeviceFilePickerState(
      files: files ?? this.files,
      visibleFiles: visibleFiles ?? this.visibleFiles,
      loadingFirstPage: loadingFirstPage ?? this.loadingFirstPage,
      loadedAll: loadedAll ?? this.loadedAll,
      loadError: loadError ?? this.loadError,
      query: query ?? this.query,
      selectedUris: selectedUris ?? this.selectedUris,
      viewMode: viewMode ?? this.viewMode,
    );
  }
}

bool isOversizeDeviceFile(DeviceFile file) =>
    file.sizeBytes > AttachmentRepository.maxGenericFileBytes;

final deviceFilePickerControllerProvider =
    NotifierProvider.autoDispose<
      DeviceFilePickerController,
      DeviceFilePickerState
    >(DeviceFilePickerController.new);

/// Trạng thái màn chọn tệp trong một lần mở (Feature 034).
///
/// Nạp một lô nhỏ để hiện ngay rồi nạp tiếp phần còn lại ở nền: tìm kiếm phải
/// thấy cả tệp cũ (bỏ dấu tiếng Việt chỉ làm được phía Dart), mà metadata vài
/// chục nghìn tệp vẫn chỉ vài MB.
class DeviceFilePickerController
    extends AutoDisposeNotifier<DeviceFilePickerState> {
  static const maxSelectableFiles = 20;
  static const firstPageSize = 60;
  static const backgroundPageSize = 500;

  final Map<String, String> _foldedNames = {};

  @override
  DeviceFilePickerState build() {
    // Cờ cục bộ theo từng lần build: notifier có thể được dựng lại, cờ gắn vào
    // instance sẽ bị onDispose của lần trước tắt vĩnh viễn.
    var active = true;
    ref.onDispose(() => active = false);
    Future.microtask(() => _loadAll(() => active));
    Future.microtask(() => _restoreViewMode(() => active));
    return const DeviceFilePickerState();
  }

  Future<void> _restoreViewMode(bool Function() isActive) async {
    final mode = await ref.read(deviceFilePickerPreferencesProvider).viewMode();
    if (isActive()) state = state.copyWith(viewMode: mode);
  }

  Future<void> _loadAll(bool Function() isActive) async {
    final service = ref.read(deviceFilesServiceProvider);
    final stopwatch = Stopwatch()..start();
    var offset = 0;
    var pageSize = firstPageSize;
    try {
      while (isActive()) {
        final page = await service.queryFiles(offset: offset, limit: pageSize);
        if (!isActive()) return;
        offset += page.scanned;
        final done = page.scanned < pageSize;
        _appendFiles(page.files, loadedAll: done);
        if (pageSize == firstPageSize) {
          debugPrint(
            '[FILEPICKER] lô đầu ${page.files.length} tệp sau '
            '${stopwatch.elapsedMilliseconds}ms',
          );
        }
        if (done) break;
        pageSize = backgroundPageSize;
      }
      debugPrint(
        '[FILEPICKER] nạp xong ${state.files.length} tệp sau '
        '${stopwatch.elapsedMilliseconds}ms',
      );
    } catch (e) {
      debugPrint('[FILEPICKER] nạp danh sách lỗi: ${e.runtimeType}');
      if (isActive()) {
        state = state.copyWith(loadingFirstPage: false, loadError: true);
      }
    }
  }

  void _appendFiles(List<DeviceFile> page, {required bool loadedAll}) {
    for (final file in page) {
      _foldedNames[file.uri] = foldVietnamese(file.name);
    }
    final files = [...state.files, ...page];
    state = state.copyWith(
      files: files,
      visibleFiles: _filter(files, state.query),
      loadingFirstPage: false,
      loadedAll: loadedAll,
    );
  }

  List<DeviceFile> _filter(List<DeviceFile> files, String query) {
    final folded = foldVietnamese(query.trim());
    if (folded.isEmpty) return files;
    return [
      for (final file in files)
        if (_foldedNames[file.uri]!.contains(folded)) file,
    ];
  }

  void setQuery(String query) {
    state = state.copyWith(
      query: query,
      visibleFiles: _filter(state.files, query),
    );
  }

  Future<void> toggleViewMode() async {
    final next = state.viewMode == DeviceFileViewMode.grid
        ? DeviceFileViewMode.list
        : DeviceFileViewMode.grid;
    state = state.copyWith(viewMode: next);
    await ref.read(deviceFilePickerPreferencesProvider).setViewMode(next);
  }

  /// Bật/tắt dấu tích. Trả lý do nếu bị từ chối, null nếu thành công.
  SelectionRejection? toggle(DeviceFile file) {
    if (state.isSelected(file)) {
      state = state.copyWith(
        selectedUris: [
          for (final uri in state.selectedUris)
            if (uri != file.uri) uri,
        ],
      );
      return null;
    }
    if (isOversizeDeviceFile(file)) return SelectionRejection.oversize;
    if (state.selectedUris.length >= maxSelectableFiles) {
      return SelectionRejection.limitReached;
    }
    state = state.copyWith(selectedUris: [...state.selectedUris, file.uri]);
    return null;
  }

  /// Tích mọi tệp hợp lệ đang hiển thị theo thứ tự hiển thị, dừng ở giới hạn.
  SelectionRejection? selectAllVisible() {
    final selected = [...state.selectedUris];
    var truncated = false;
    for (final file in state.visibleFiles) {
      if (isOversizeDeviceFile(file) || selected.contains(file.uri)) continue;
      if (selected.length >= maxSelectableFiles) {
        truncated = true;
        break;
      }
      selected.add(file.uri);
    }
    state = state.copyWith(selectedUris: selected);
    return truncated ? SelectionRejection.limitReached : null;
  }

  void clearSelection() {
    state = state.copyWith(selectedUris: const []);
  }

  /// Tệp đã chọn theo đúng thứ tự tích — kể cả tệp đang bị ẩn bởi bộ lọc.
  List<DeviceFile> selectedFiles() {
    final byUri = {for (final file in state.files) file.uri: file};
    return [
      for (final uri in state.selectedUris)
        if (byUri[uri] != null) byUri[uri]!,
    ];
  }
}
