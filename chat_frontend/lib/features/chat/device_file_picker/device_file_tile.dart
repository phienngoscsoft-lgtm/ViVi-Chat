import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/my_documents_storage.dart' show formatBytes;
import '../../../services/device_files_service.dart';
import 'device_file_kind.dart';
import 'device_file_picker_controller.dart';

/// Cạnh dài ảnh thu nhỏ yêu cầu native — đủ nét cho ô lưới 3 cột ở mật độ 3x.
const int _thumbnailSizePx = 256;

/// Độ mờ của tệp vượt giới hạn dung lượng — vẫn đọc được tên và dung lượng.
const double _oversizeOpacity = 0.4;

/// Tên dài hơn mức này bị cắt giữa để giữ phần đuôi (FR-011).
const int _maxNameChars = 28;
const int _nameTailChars = 10;

final _dateFormat = DateFormat('d/M/yy');

/// Ô lưới: ảnh thu nhỏ vuông, dấu tích, tên, ngày, dung lượng.
class DeviceFileGridTile extends StatelessWidget {
  const DeviceFileGridTile({
    super.key,
    required this.file,
    required this.selected,
    required this.onTap,
  });

  final DeviceFile file;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: isOversizeDeviceFile(file) ? _oversizeOpacity : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  children: [
                    Positioned.fill(child: _FilePreview(file: file)),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 6,
                      child: Center(child: _SelectionMark(selected: selected)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                shortenFileName(file.name),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.2,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              _FileMeta(file: file, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hàng danh sách: icon/ảnh nhỏ, tên đầy đủ, ngày · dung lượng, dấu tích.
class DeviceFileListTile extends StatelessWidget {
  const DeviceFileListTile({
    super.key,
    required this.file,
    required this.selected,
    required this.onTap,
  });

  final DeviceFile file;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: isOversizeDeviceFile(file) ? _oversizeOpacity : 1,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              SizedBox.square(dimension: 48, child: _FilePreview(file: file)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    _FileMeta(file: file, textAlign: TextAlign.start),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _SelectionMark(selected: selected),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cắt giữa tên dài, giữ phần đuôi để vẫn thấy đuôi tệp và số thứ tự
/// ("Screenshot 2026-….10.45").
String shortenFileName(String name) {
  if (name.length <= _maxNameChars) return name;
  final headLength = _maxNameChars - _nameTailChars - 1;
  return '${name.substring(0, headLength)}…'
      '${name.substring(name.length - _nameTailChars)}';
}

class _FileMeta extends StatelessWidget {
  const _FileMeta({required this.file, required this.textAlign});

  final DeviceFile file;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    return Text(
      '${_dateFormat.format(file.modifiedAt)} · ${formatBytes(file.sizeBytes)}',
      textAlign: textAlign,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
    );
  }
}

class _SelectionMark extends StatelessWidget {
  const _SelectionMark({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.brandBlue : Colors.white.withAlpha(200),
        border: Border.all(
          color: selected ? Colors.white : AppColors.textSecondary,
          width: 2,
        ),
      ),
      child: selected
          ? const Icon(Icons.check, size: 16, color: Colors.white)
          : null,
    );
  }
}

/// Ảnh thu nhỏ khi loại tệp hỗ trợ và native tạo được; ngược lại icon theo loại.
class _FilePreview extends ConsumerStatefulWidget {
  const _FilePreview({required this.file});

  final DeviceFile file;

  @override
  ConsumerState<_FilePreview> createState() => _FilePreviewState();
}

class _FilePreviewState extends ConsumerState<_FilePreview> {
  late final DeviceFileKind _kind = DeviceFileKind.of(
    name: widget.file.name,
    mime: widget.file.mime,
  );
  Future<String?>? _thumbnail;

  @override
  void initState() {
    super.initState();
    if (_kind.hasThumbnail) {
      _thumbnail = ref
          .read(deviceFilesServiceProvider)
          .thumbnailPath(widget.file, sizePx: _thumbnailSizePx)
          .catchError((_) => null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: ColoredBox(
        color: AppColors.hover,
        child: FutureBuilder<String?>(
          future: _thumbnail,
          builder: (context, snapshot) {
            final path = snapshot.data;
            if (path == null) return _KindIcon(kind: _kind);
            return Image.file(
              File(path),
              fit: BoxFit.cover,
              cacheWidth: _thumbnailSizePx,
              errorBuilder: (_, _, _) => _KindIcon(kind: _kind),
            );
          },
        ),
      ),
    );
  }
}

class _KindIcon extends StatelessWidget {
  const _KindIcon({required this.kind});

  final DeviceFileKind kind;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FractionallySizedBox(
        widthFactor: 0.45,
        heightFactor: 0.45,
        child: FittedBox(child: Icon(kind.icon, color: kind.color)),
      ),
    );
  }
}
