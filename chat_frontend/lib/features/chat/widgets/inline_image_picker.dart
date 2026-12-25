import 'dart:io' as io;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:photo_manager/photo_manager.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/attachment_repository.dart';
import '../../../services/clipboard_service.dart';
import '../media/gallery_media_picker.dart' show maxGalleryPickCount;
import '../media/image_send_preparation.dart';
import '../../../l10n/app_localizations.dart';

/// Số ảnh/video nạp mỗi lần — bội số của 3 cột để trang nào cũng lấp đủ hàng.
const int _assetPageSize = 60;

/// Còn cách cuối lưới chừng này px (~3 hàng ô) thì nạp trang kế.
const double _loadMoreTriggerExtent = 400;

/// Truy vấn "ảnh/video gần đây" cho lưới: mới nhất trước, không lọc gì thêm.
///
/// Không được để `filterOption` null: khi đó photo_manager trên Android truy
/// vấn MediaStore không có ORDER BY → trả ảnh CŨ nhất trước. Nhưng
/// [FilterOptionGroup] mặc định lại bật các bộ lọc phải tắt:
/// - kích thước: ảnh chụp màn hình, ảnh/video Viber/Zalo lưu về… hay có
///   width/height NULL trong MediaStore nên bị loại oan;
/// - thời lượng: video có duration NULL trong MediaStore bị loại oan;
/// - ngày tạo: cận trên mặc định là `DateTime.now()` lúc tạo bộ lọc.
FilterOptionGroup _newestMediaFirstFilter() {
  return FilterOptionGroup(
    imageOption: const FilterOption(
      sizeConstraint: SizeConstraint(ignoreSize: true),
    ),
    videoOption: const FilterOption(
      sizeConstraint: SizeConstraint(ignoreSize: true),
      durationConstraint: DurationConstraint(allowNullable: true),
    ),
    createTimeCond: DateTimeCond.def().copyWith(ignore: true),
    orders: [
      // iOS để trống: plugin tự trả theo thứ tự đưa vào thư viện, mới trước.
      // Ép createDate trên iOS sẽ xếp theo ngày chụp gốc thay vì ngày lưu.
      if (defaultTargetPlatform == TargetPlatform.android)
        const OrderOption(type: OrderOptionType.createDate, asc: false),
    ],
  );
}

class InlineImagePicker extends StatefulWidget {
  const InlineImagePicker({super.key, required this.onSendImages});

  final Future<void> Function(List<ClipboardFile> files) onSendImages;

  @override
  State<InlineImagePicker> createState() => _InlineImagePickerState();
}

class _InlineImagePickerState extends State<InlineImagePicker>
    with WidgetsBindingObserver {
  AssetPathEntity? _recentPath;
  List<AssetEntity> _assets = [];
  final Set<AssetEntity> _selectedAssets = {};
  bool _permissionGranted = false;
  // Người dùng chỉ cho phép một số ảnh (iOS 14+, Android 14+).
  bool _limitedAccess = false;
  bool _loading = true;
  bool _hasMoreAssets = false;
  // Chặn nạp chồng: nạp lại và nạp trang kế cùng ghi `_assets`.
  bool _fetching = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAssets();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Quay lại từ camera / app khác → có thể có ảnh mới. Chưa có quyền thì
    // không nạp: nạp sẽ bật lại hộp thoại xin quyền mỗi lần mở app.
    if (state == AppLifecycleState.resumed && _permissionGranted) {
      _loadAssets(minCount: _assets.length);
    }
  }

  /// Nạp (lại) từ đầu. Giữ ít nhất [minCount] ảnh để lưới không bị cụt khi
  /// người dùng đã cuộn sâu rồi rời app.
  Future<void> _loadAssets({int minCount = 0}) async {
    if (_fetching) return;
    _fetching = true;
    try {
      final permission = await PhotoManager.requestPermissionExtend();
      if (!permission.hasAccess) {
        _showPermissionRequest();
        return;
      }
      final paths = await PhotoManager.getAssetPathList(
        // Khách quen kiểu Zalo: video nằm chung với ảnh, không ai đi tìm video
        // trong mục gửi tệp.
        type: RequestType.common,
        onlyAll: true,
        filterOption: _newestMediaFirstFilter(),
      );
      final recentPath = paths.isEmpty ? null : paths.first;
      final count = math.max(minCount, _assetPageSize);
      final assets = recentPath == null
          ? <AssetEntity>[]
          : await recentPath.getAssetListRange(start: 0, end: count);
      if (!mounted) return;
      setState(() {
        _recentPath = recentPath;
        _assets = assets;
        _hasMoreAssets = assets.length == count;
        _permissionGranted = true;
        _limitedAccess = permission == PermissionState.limited;
        _loading = false;
      });
    } catch (_) {
      _showPermissionRequest();
    } finally {
      _fetching = false;
    }
  }

  void _showPermissionRequest() {
    if (!mounted) return;
    setState(() {
      _permissionGranted = false;
      _loading = false;
    });
  }

  Future<void> _loadNextPage() async {
    final recentPath = _recentPath;
    if (recentPath == null || !_hasMoreAssets || _fetching) return;
    _fetching = true;
    try {
      final start = _assets.length;
      final page = await recentPath.getAssetListRange(
        start: start,
        end: start + _assetPageSize,
      );
      if (!mounted) return;
      setState(() {
        _assets = [..._assets, ...page];
        _hasMoreAssets = page.length == _assetPageSize;
      });
    } catch (_) {
      // Dừng phân trang thay vì thử lại theo từng nhịp cuộn; lần nạp lại kế
      // tiếp (quay lại app) sẽ mở lại.
      if (mounted) setState(() => _hasMoreAssets = false);
    } finally {
      _fetching = false;
    }
  }

  void _manageLimitedAccess() {
    _showLimitedAccessOptions(
      context,
      onSelectMore: _selectMorePhotos,
      // Đổi quyền xong quay lại app → `didChangeAppLifecycleState` nạp lại.
      onAllowAll: PhotoManager.openSetting,
    );
  }

  /// Trình chọn ảnh của hệ thống là modal trong app (iOS) — không làm app
  /// "resume" nên phải tự nạp lại sau khi đóng.
  Future<void> _selectMorePhotos() async {
    try {
      await PhotoManager.presentLimited(type: RequestType.common);
    } catch (_) {
      return;
    }
    await _loadAssets(minCount: _assets.length);
  }

  bool _onGridScroll(ScrollNotification notification) {
    if (notification.metrics.extentAfter < _loadMoreTriggerExtent) {
      _loadNextPage();
    }
    return false;
  }

  Future<void> _takePhoto() async {
    if (_sending) return;
    final picker = ImagePicker();
    final XFile? file;
    try {
      file = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
        maxWidth: 1600,
        maxHeight: 1600,
      );
    } catch (_) {
      return;
    }

    if (file == null) return;

    setState(() => _sending = true);
    try {
      final bytes = await file.readAsBytes();
      final clipboardFile = ClipboardFile(
        bytes: bytes,
        name: file.name,
        mimeType: 'image/jpeg',
      );
      await widget.onSendImages([clipboardFile]);
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  /// Trả null khi không gửi được tệp này (không lấy được tệp, video quá lớn).
  Future<ClipboardFile?> _toSendableFile(AssetEntity asset) async {
    final file = await asset.file;
    if (file == null) return null;
    if (asset.type == AssetType.video) return _toSendableVideo(asset, file);
    final prepared = await prepareImageForSend(XFile(file.path));
    return ClipboardFile(
      bytes: prepared.bytes,
      name: prepared.name,
      mimeType: prepared.mimeType,
    );
  }

  /// Video gửi nguyên bản: hàng đợi gửi tự nén về ≤720p trước khi tải lên.
  /// Kiểm dung lượng trước khi đọc để không nạp cả tệp khổng lồ vào RAM.
  Future<ClipboardFile?> _toSendableVideo(
    AssetEntity asset,
    io.File file,
  ) async {
    final name = p.basename(file.path);
    if (await file.length() > AttachmentRepository.maxGenericFileBytes) {
      if (mounted) {
        AppToast.show(
          context,
          AppLocalizations.of(
            context,
          )!.errFileTooLarge(name, AttachmentRepository.maxGenericFileMb),
        );
      }
      return null;
    }
    return ClipboardFile(
      bytes: await file.readAsBytes(),
      name: name,
      // iOS không báo mime trong AssetEntity.
      mimeType: asset.mimeType ?? AttachmentRepository.mimeTypeFor(name),
    );
  }

  Future<void> _sendSelected() async {
    if (_selectedAssets.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      final List<ClipboardFile> files = [];
      // Order selection by insertion order
      final selectedList = _selectedAssets.toList();
      for (final asset in selectedList) {
        final file = await _toSendableFile(asset);
        if (file != null) files.add(file);
      }
      if (files.isNotEmpty) {
        await widget.onSendImages(files);
      }
      if (mounted) {
        setState(() {
          _selectedAssets.clear();
        });
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  void _toggleSelect(AssetEntity asset) {
    setState(() {
      if (_selectedAssets.contains(asset)) {
        _selectedAssets.remove(asset);
      } else {
        if (_selectedAssets.length >= maxGalleryPickCount) return;
        _selectedAssets.add(asset);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (!_permissionGranted) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.photo_library_outlined,
                size: 48,
                color: Colors.grey,
              ),
              const SizedBox(height: 12),
              Text(
                AppLocalizations.of(context)!.photoPermissionForSend,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loadAssets,
                child: Text(AppLocalizations.of(context)!.grantPermission),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        if (_limitedAccess)
          _LimitedAccessBanner(onManage: _manageLimitedAccess),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onGridScroll,
            child: _buildAssetGrid(),
          ),
        ),
        if (_selectedAssets.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: AppColors.divider, width: 1),
              ),
            ),
            child: Row(
              children: [
                Text(
                  AppLocalizations.of(
                    context,
                  )!.selectedPhotosCount(_selectedAssets.length),
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                if (_sending)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  ElevatedButton(
                    onPressed: _sendSelected,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 8,
                      ),
                    ),
                    child: Text(
                      AppLocalizations.of(
                        context,
                      )!.sendWithCount(_selectedAssets.length),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildAssetGrid() {
    return GridView.builder(
      padding: const EdgeInsets.all(2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemCount: _assets.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _TakePhotoTile(onTap: _takePhoto);
        final asset = _assets[index - 1];
        final selectOrder = _selectedAssets.toList().indexOf(asset) + 1;
        return _AssetTile(
          asset: asset,
          selectOrder: selectOrder,
          onTap: () => _toggleSelect(asset),
        );
      },
    );
  }
}

/// Trình chọn của hệ thống chỉ cho chọn thêm ảnh (iOS luôn vậy, Android tự
/// quyết có hiện "Cho phép tất cả" hay không) → phải có lối sang Cài đặt.
Future<void> _showLimitedAccessOptions(
  BuildContext context, {
  required VoidCallback onSelectMore,
  required VoidCallback onAllowAll,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      void runAndClose(VoidCallback action) {
        Navigator.of(sheetContext).pop();
        action();
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.add_photo_alternate_outlined,
                color: AppColors.brandBlue,
              ),
              title: Text(l10n.photoLimitedAccessSelectMore),
              onTap: () => runAndClose(onSelectMore),
            ),
            ListTile(
              leading: const Icon(
                Icons.settings_outlined,
                color: AppColors.brandBlue,
              ),
              title: Text(l10n.photoLimitedAccessAllowAll),
              onTap: () => runAndClose(onAllowAll),
            ),
          ],
        ),
      );
    },
  );
}

class _LimitedAccessBanner extends StatelessWidget {
  const _LimitedAccessBanner({required this.onManage});

  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      color: AppColors.paneAltBg,
      padding: const EdgeInsets.only(left: 12, right: 4),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline,
            size: 18,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.photoLimitedAccessNotice,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          TextButton(
            onPressed: onManage,
            child: Text(l10n.photoLimitedAccessManage),
          ),
        ],
      ),
    );
  }
}

class _TakePhotoTile extends StatelessWidget {
  const _TakePhotoTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        color: Colors.grey.shade200,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.camera_alt_outlined, size: 32, color: Colors.grey),
            const SizedBox(height: 8),
            Text(
              AppLocalizations.of(context)!.takePhoto,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AssetTile extends StatelessWidget {
  const _AssetTile({
    required this.asset,
    required this.selectOrder,
    required this.onTap,
  });

  final AssetEntity asset;

  /// Thứ tự chọn, bắt đầu từ 1; 0 là chưa chọn.
  final int selectOrder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isSelected = selectOrder > 0;
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _AssetThumbnail(asset: asset),
          if (asset.type == AssetType.video)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _VideoDurationBadge(duration: asset.videoDuration),
            ),
          if (isSelected)
            Container(color: Colors.black.withValues(alpha: 0.15)),
          Positioned(
            top: 6,
            right: 6,
            child: Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? AppColors.brandBlue
                    : Colors.black.withValues(alpha: 0.3),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              alignment: Alignment.center,
              child: isSelected
                  ? Text(
                      '$selectOrder',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dải dưới ô video: biểu tượng máy quay + thời lượng, để phân biệt với ảnh.
class _VideoDurationBadge extends StatelessWidget {
  const _VideoDurationBadge({required this.duration});

  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.55)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
        child: Row(
          children: [
            const Icon(Icons.videocam, size: 16, color: Colors.white),
            const Spacer(),
            Text(
              _formatVideoDuration(duration),
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `m:ss`, thêm giờ khi video dài từ 1 tiếng (`h:mm:ss`).
String _formatVideoDuration(Duration duration) {
  final minutes = duration.inMinutes.remainder(60);
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (duration.inHours == 0) return '$minutes:$seconds';
  final paddedMinutes = minutes.toString().padLeft(2, '0');
  return '${duration.inHours}:$paddedMinutes:$seconds';
}

/// Giữ Future thumbnail theo ô: gọi `asset.thumbnailData` ngay trong build sẽ
/// tạo Future mới mỗi lần lưới setState (vd chạm chọn ảnh) → mọi ô nạp lại
/// thumbnail và nháy vòng xoay.
class _AssetThumbnail extends StatefulWidget {
  const _AssetThumbnail({required this.asset});

  final AssetEntity asset;

  @override
  State<_AssetThumbnail> createState() => _AssetThumbnailState();
}

class _AssetThumbnailState extends State<_AssetThumbnail> {
  late Future<Uint8List?> _thumbnail = widget.asset.thumbnailData;

  @override
  void didUpdateWidget(covariant _AssetThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    // GridView tái dùng ô theo vị trí: sau khi nạp lại, ô này có thể mang
    // ảnh khác.
    if (oldWidget.asset.id != widget.asset.id) {
      _thumbnail = widget.asset.thumbnailData;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _thumbnail,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (snapshot.connectionState == ConnectionState.done && bytes != null) {
          return Image.memory(bytes, fit: BoxFit.cover);
        }
        return const Center(child: CircularProgressIndicator(strokeWidth: 2));
      },
    );
  }
}
