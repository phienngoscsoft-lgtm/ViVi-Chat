import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Wrapper quanh method channel `app.chat/video_transcoder` (native ở
/// `VideoTranscodeChannel.kt`). Chỉ Android.
///
/// Native chỉ nén một video mỗi lúc và trả lỗi `busy` nếu bị gọi chồng — bên gọi
/// phải tự xếp hàng.
class AndroidVideoTranscoder {
  const AndroidVideoTranscoder();

  static const _channel = MethodChannel('app.chat/video_transcoder');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Nén [inputPath] thành MP4 (H.264 + AAC) tại [outputPath], thu nhỏ để cạnh
  /// ngắn không vượt [maxShortSide] (không phóng to video vốn nhỏ hơn).
  ///
  /// Ném [PlatformException] khi nén lỗi hoặc bị [cancel]; khi đó native đã xoá
  /// tệp đầu ra dở.
  Future<void> transcode({
    required String inputPath,
    required String outputPath,
    required int maxShortSide,
    required int videoBitrate,
    void Function(double progress)? onProgress,
  }) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'progress') return;
      final percent = (call.arguments as num).toDouble();
      onProgress?.call((percent / 100).clamp(0.0, 1.0));
    });
    try {
      await _channel.invokeMethod<void>('transcode', {
        'inputPath': inputPath,
        'outputPath': outputPath,
        'maxShortSide': maxShortSide,
        'videoBitrate': videoBitrate,
      });
    } finally {
      _channel.setMethodCallHandler(null);
    }
  }

  Future<void> cancel() => _channel.invokeMethod<void>('cancel');
}
