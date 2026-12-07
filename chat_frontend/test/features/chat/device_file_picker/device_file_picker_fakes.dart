import 'dart:async';

import 'package:chat_frontend/features/chat/device_file_picker/device_file_picker_preferences.dart';
import 'package:chat_frontend/services/device_files_service.dart';

DeviceFile fakeDeviceFile(
  String name, {
  int sizeBytes = 1024,
  int minutesAgo = 0,
  String? mime,
}) {
  return DeviceFile(
    uri: 'content://media/external/file/$name',
    name: name,
    mime: mime,
    sizeBytes: sizeBytes,
    modifiedAt: DateTime(
      2026,
      9,
      15,
      12,
    ).subtract(Duration(minutes: minutesAgo)),
  );
}

/// Service giả: trả [files] theo trang như native (đã sắp sẵn), ghi lại các
/// lần gọi; [pageGate] cho phép giữ các trang sau lô đầu để test trạng thái
/// "đã hiện lô đầu nhưng chưa nạp xong".
class FakeDeviceFilesService extends DeviceFilesService {
  FakeDeviceFilesService({
    this.files = const [],
    this.access = true,
    this.canRequest = true,
    this.grantOnRequest = false,
    this.failQuery = false,
  });

  final List<DeviceFile> files;
  bool access;

  /// false = máy Android 11+ (bản Play không còn xin được quyền đọc tệp).
  bool canRequest;
  bool grantOnRequest;
  bool failQuery;
  Completer<void>? pageGate;
  final List<({int offset, int limit})> queries = [];
  int requestCount = 0;

  @override
  Future<DeviceFilesPage> queryFiles({
    required int offset,
    required int limit,
  }) async {
    queries.add((offset: offset, limit: limit));
    if (failQuery) throw StateError('query_failed');
    if (offset > 0 && pageGate != null) await pageGate!.future;
    final end = (offset + limit).clamp(0, files.length);
    final page = offset >= files.length
        ? <DeviceFile>[]
        : files.sublist(offset, end);
    return DeviceFilesPage(files: page, scanned: page.length);
  }

  @override
  Future<String?> thumbnailPath(DeviceFile file, {required int sizePx}) async =>
      null;

  @override
  Future<bool> hasAccess() async => access;

  @override
  Future<bool> canRequestAccess() async => canRequest;

  @override
  Future<bool> requestAccess() async {
    requestCount++;
    if (grantOnRequest) access = true;
    return access;
  }
}

class FakeDeviceFilePickerPreferences implements DeviceFilePickerPreferences {
  FakeDeviceFilePickerPreferences({
    this.mode = DeviceFileViewMode.grid,
    this.skip = false,
  });

  DeviceFileViewMode mode;
  bool skip;

  @override
  Future<DeviceFileViewMode> viewMode() async => mode;

  @override
  Future<void> setViewMode(DeviceFileViewMode mode) async => this.mode = mode;

  @override
  Future<bool> skipAccessPrompt() async => skip;

  @override
  Future<void> setSkipAccessPrompt(bool skip) async => this.skip = skip;
}
