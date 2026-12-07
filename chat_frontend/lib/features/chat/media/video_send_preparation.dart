import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:video_compress/video_compress.dart';

import '../../../services/android_video_transcoder.dart';

/// Video đã sẵn sàng để tải lên: bản nén nếu đáng nén, không thì bản gốc.
class PreparedVideo {
  final Uint8List bytes;
  final String name;

  const PreparedVideo({required this.bytes, required this.name});
}

/// Dưới mức này tải lên đã đủ nhanh — nén chỉ tốn thêm thời gian và chất lượng.
const int _minBytesToCompress = 8 * 1024 * 1024;

/// Bộ nén cho ra khoảng 3–4 Mbps ở 720p: video gốc đã gọn hơn mức này thì nén
/// lại không nhỏ đi đáng kể (video tải từ mạng xã hội, video đã nén sẵn).
const int _compactBitsPerSecond = 4 * 1000 * 1000;

/// Cạnh ngắn tối đa của video gửi đi (720p, giống Zalo).
const int _maxShortSidePixels = 720;

/// Bitrate video yêu cầu khi nén trên Android. Bộ mã hoá phần cứng cho ra cao
/// hơn mức yêu cầu (đo trên Oppo CPH2363: yêu cầu 2 Mbps → thực tế ~2,8 Mbps).
const int _androidVideoBitsPerSecond = 2 * 1000 * 1000;

/// Bản nén phải nhỏ hơn bản gốc ít nhất chừng này mới đáng gửi thay.
const double _maxCompressedRatio = 0.8;

/// Bộ mã hoá phần cứng treo trên vài máy — quá hạn thì gửi bản gốc, không để
/// tin kẹt "đang gửi" mãi.
const Duration _compressionTimeout = Duration(minutes: 5);

/// Chuẩn bị video tại [path] để gửi: nén về tối đa 720p (giống Zalo) để tải
/// lên nhanh. Không đáng nén, nền tảng không có bộ nén, hoặc nén lỗi thì trả
/// bản gốc — nén chỉ là tối ưu, không bao giờ là lý do để không gửi được.
///
/// [onCompressProgress] nhận tiến độ nén (0..1); không được gọi khi bỏ qua nén.
Future<PreparedVideo> prepareVideoForSend(
  String path, {
  required String name,
  void Function(double progress)? onCompressProgress,
}) async {
  final compressed = await _compressIfWorthwhile(path, onCompressProgress);
  if (compressed != null) {
    return PreparedVideo(bytes: compressed, name: _mp4NameOf(name));
  }
  return PreparedVideo(bytes: await File(path).readAsBytes(), name: name);
}

/// Như [prepareVideoForSend] cho video đang nằm trong RAM (hàng đợi gửi tin):
/// bộ nén native chỉ đọc từ tệp nên phải ghi ra một bản tạm.
Future<PreparedVideo> prepareVideoBytesForSend(
  Uint8List bytes, {
  required String name,
}) async {
  final original = PreparedVideo(bytes: bytes, name: name);
  if (!_hasNativeCompressor || bytes.length < _minBytesToCompress) {
    return original;
  }
  final File source;
  try {
    source = await _writeTempCopy(bytes, name);
  } catch (e) {
    debugPrint('[VIDEO] không ghi được bản tạm, gửi bản gốc: ${e.runtimeType}');
    return original;
  }
  try {
    final compressed = await _compressIfWorthwhile(source.path, null);
    if (compressed == null) return original;
    return PreparedVideo(bytes: compressed, name: _mp4NameOf(name));
  } finally {
    await _deleteQuietly(source);
  }
}

/// Chỉ điện thoại mới nén: Android qua Media3, iOS qua plugin `video_compress`.
/// Máy tính bỏ qua vì video gửi từ đó thường là tệp người dùng chủ ý gửi nguyên
/// bản.
bool get _hasNativeCompressor =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Bytes bản nén, hoặc `null` khi không đáng nén / không nén được.
Future<Uint8List?> _compressIfWorthwhile(
  String path,
  void Function(double progress)? onProgress,
) async {
  if (!_hasNativeCompressor) return null;
  try {
    final sizeBytes = await File(path).length();
    if (!await _isWorthCompressing(path, sizeBytes)) return null;
    return await _serialized(() => _compress(path, sizeBytes, onProgress));
  } catch (e) {
    // Không log đường dẫn/tên tệp — chỉ loại lỗi để biết hỏng ở đâu.
    debugPrint('[VIDEO] nén lỗi, gửi bản gốc: ${e.runtimeType}');
    return null;
  }
}

Future<bool> _isWorthCompressing(String path, int sizeBytes) async {
  if (sizeBytes < _minBytesToCompress) return false;
  final durationMs = await _durationMsOf(path);
  // Không đọc được độ dài thì không ước được bitrate — cứ nén, kết quả không
  // nhỏ hơn sẽ bị bỏ ở bước sau.
  if (durationMs == null || durationMs <= 0) return true;
  final bitsPerSecond = sizeBytes * 8 * 1000 / durationMs;
  return bitsPerSecond > _compactBitsPerSecond;
}

Future<double?> _durationMsOf(String path) async {
  try {
    return (await VideoCompress.getMediaInfo(path)).duration;
  } catch (_) {
    return null;
  }
}

Future<Uint8List?> _compress(
  String path,
  int originalBytes,
  void Function(double progress)? onProgress,
) async {
  final pending = _transcode(path, onProgress);
  final output = await pending.timeout(
    _compressionTimeout,
    onTimeout: () => _cancelAfterTimeout(pending),
  );
  if (output == null) return null;
  return _readSmallerOutput(output, originalBytes);
}

/// Nén ra một tệp MP4 mới; `null` khi bộ nén không cho ra kết quả.
///
/// Android gọi thẳng Media3 Transformer: nhanh hơn thư viện của plugin
/// `video_compress` (đo trên Oppo CPH2363, video 1080p 13,5 giây: ~5 giây so với
/// 7–10 giây) và đặt được bitrate. iOS dùng AVFoundation qua plugin.
Future<File?> _transcode(
  String path,
  void Function(double progress)? onProgress,
) => AndroidVideoTranscoder.isSupported
    ? _transcodeWithMedia3(path, onProgress)
    : _transcodeWithVideoCompress(path, onProgress);

Future<File?> _transcodeWithMedia3(
  String path,
  void Function(double progress)? onProgress,
) async {
  final output = await _newTempFile('out', '.mp4');
  await const AndroidVideoTranscoder().transcode(
    inputPath: path,
    outputPath: output.path,
    maxShortSide: _maxShortSidePixels,
    videoBitrate: _androidVideoBitsPerSecond,
    onProgress: onProgress,
  );
  return output;
}

Future<File?> _transcodeWithVideoCompress(
  String path,
  void Function(double progress)? onProgress,
) async {
  final progress = VideoCompress.compressProgress$.subscribe(
    (percent) => onProgress?.call((percent / 100).clamp(0.0, 1.0)),
  );
  try {
    final info = await VideoCompress.compressVideo(
      path,
      quality: VideoQuality.Res1280x720Quality,
      includeAudio: true,
    );
    final outputPath = info?.path;
    return outputPath == null ? null : File(outputPath);
  } finally {
    progress.unsubscribe();
  }
}

Future<File?> _cancelAfterTimeout(Future<File?> pending) async {
  debugPrint('[VIDEO] nén quá ${_compressionTimeout.inMinutes} phút, huỷ');
  if (AndroidVideoTranscoder.isSupported) {
    await const AndroidVideoTranscoder().cancel();
  } else {
    await VideoCompress.cancelCompression();
  }
  // Bộ nén có thể vẫn kịp xong ngay lúc huỷ — dọn bản nén về muộn đó. Huỷ thành
  // công thì lần nén kết thúc bằng lỗi, không còn gì để dọn.
  unawaited(
    pending.then<void>((late) async {
      if (late != null) await _deleteQuietly(late);
    }, onError: (_) {}),
  );
  return null;
}

/// Đọc bản nén rồi xoá nó (plugin `video_compress` không tự dọn thư mục của nó).
Future<Uint8List?> _readSmallerOutput(File output, int originalBytes) async {
  try {
    final compressed = await output.readAsBytes();
    final isWorthIt = compressed.length <= originalBytes * _maxCompressedRatio;
    return isWorthIt ? compressed : null;
  } finally {
    await _deleteQuietly(output);
  }
}

/// Cả hai bộ nén chỉ cho một phiên tại một thời điểm (gọi chồng là lỗi `busy`
/// trên Android, `StateError` trên iOS) — các lần nén xếp hàng chờ nhau.
Future<void> _compressionQueue = Future.value();

Future<T> _serialized<T>(Future<T> Function() task) {
  final result = _compressionQueue.then((_) => task());
  _compressionQueue = result.then<void>((_) {}, onError: (_) {});
  return result;
}

Future<File> _writeTempCopy(Uint8List bytes, String name) async {
  // Giữ đuôi gốc: bộ đọc native dựa vào nó để nhận đúng định dạng chứa.
  final file = await _newTempFile('in', p.extension(name));
  return file.writeAsBytes(bytes, flush: true);
}

/// Tệp (chưa tạo) trong thư mục tạm của app; [role] phân biệt bản vào với bản ra.
Future<File> _newTempFile(String role, String extension) async {
  final dir = await getTemporaryDirectory();
  final stamp = DateTime.now().microsecondsSinceEpoch;
  return File(p.join(dir.path, 'video_send_${role}_$stamp$extension'));
}

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } catch (_) {
    // Tệp tạm sót lại không ảnh hưởng việc gửi; hệ điều hành tự dọn thư mục tạm.
  }
}

/// Bản nén luôn là MP4 — đổi đuôi để mime khai báo khớp nội dung thật.
String _mp4NameOf(String name) => '${p.basenameWithoutExtension(name)}.mp4';
