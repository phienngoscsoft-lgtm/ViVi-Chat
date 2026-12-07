import 'dart:typed_data';

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import '../core/call/call_interaction_constants.dart';
import '../core/l10n/current_l10n.dart';

/// Feature 023 — Một nguồn chia sẻ màn hình trên desktop (một màn hình hoặc một
/// cửa sổ). Dữ liệu thuần cho UI picker — [id] là thứ truyền vào LiveKit
/// `ScreenShareCaptureOptions(sourceId:)` khi người dùng chọn.
class ScreenSource {
  final String id;
  final String name;

  /// Ảnh thu nhỏ JPEG (có thể null nếu OS chưa dựng kịp) để người dùng nhận diện.
  final Uint8List? thumbnail;

  /// true = một màn hình; false = một cửa sổ ứng dụng.
  final bool isScreen;

  const ScreenSource({
    required this.id,
    required this.name,
    required this.thumbnail,
    required this.isScreen,
  });
}

/// Feature 023 — Bọc `desktopCapturer` của flutter_webrtc để liệt kê nguồn chia
/// sẻ trên desktop (Windows/macOS). LiveKit không re-export API này nên gọi
/// trực tiếp ở tầng service (không import widget — Nguyên tắc II). Chỉ dùng trên
/// desktop native; Web tự có hộp thoại getDisplayMedia nên không cần picker.
class ScreenSourcePickerService {
  const ScreenSourcePickerService();

  static const _sourceTypes = [rtc.SourceType.Screen, rtc.SourceType.Window];

  /// Liệt kê mọi màn hình và cửa sổ đang mở (FR-002). Trên macOS ảnh thu nhỏ ở
  /// lần này thường CÒN TRỐNG — thumbnail được điền sau qua [thumbnailChanges]
  /// (native phát bất đồng bộ). Picker hợp nhất hai nguồn dữ liệu đó.
  Future<List<ScreenSource>> listSources() async {
    final sources = await rtc.desktopCapturer.getSources(
      types: _sourceTypes,
      thumbnailSize: rtc.ThumbnailSize(
        kScreenSourceThumbnailWidth,
        kScreenSourceThumbnailHeight,
      ),
    );
    return sources.map(_toScreenSource).toList(growable: false);
  }

  /// Stream các nguồn có ảnh thu nhỏ MỚI. flutter_webrtc điền thumbnail bất đồng
  /// bộ (đặc biệt macOS/ScreenCaptureKit): sau [refreshThumbnails], native phát
  /// từng nguồn kèm ảnh thật qua đây → picker cập nhật đúng ô theo `id`.
  Stream<ScreenSource> thumbnailChanges() =>
      rtc.desktopCapturer.onThumbnailChanged.stream.map(_toScreenSource);

  /// Buộc native dựng lại ảnh thu nhỏ cho mọi nguồn → kích hoạt [thumbnailChanges].
  /// Bọc try/catch vì vài nền tảng không hỗ trợ updateSources.
  Future<void> refreshThumbnails() async {
    try {
      await rtc.desktopCapturer.updateSources(types: _sourceTypes);
    } catch (_) {
      // Không sao — thiếu ảnh thì ô hiện icon mặc định.
    }
  }

  ScreenSource _toScreenSource(rtc.DesktopCapturerSource s) => ScreenSource(
    id: s.id,
    name: s.name.isNotEmpty ? s.name : currentL10n().unnamedSource,
    thumbnail: s.thumbnail,
    isScreen: s.type == rtc.SourceType.Screen,
  );
}
