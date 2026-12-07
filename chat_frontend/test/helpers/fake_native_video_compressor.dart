import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Giả lập phần native của hai bộ nén video — kênh `app.chat/video_transcoder`
/// (Media3, Android) và plugin `video_compress` (iOS) — cùng thư mục tạm của
/// `path_provider`, để luồng nén video chạy được trong test.
class FakeNativeVideoCompressor {
  FakeNativeVideoCompressor(this.workDir);

  static const _compressChannel = MethodChannel('video_compress');
  static const _media3Channel = MethodChannel('app.chat/video_transcoder');
  static const _pathProviderChannel = MethodChannel(
    'plugins.flutter.io/path_provider',
  );

  /// Thư mục chứa bản nén "plugin" ghi ra, đồng thời là thư mục tạm của app.
  final Directory workDir;

  /// Độ dài video plugin đọc được (ms); `null` = không đọc được.
  double? durationMs = 10000;

  /// Dung lượng bản nén ghi ra; `null` = nén thất bại (plugin trả `null`,
  /// Media3 ném `transcode_failed`).
  int? compressedBytes = 1024;

  /// % tiến độ plugin bắn về Dart trước khi nén xong.
  List<double> progressPercents = const [];

  /// Thời gian một lần nén — để test các lần nén có chạy chồng nhau không.
  Duration compressDelay = Duration.zero;

  final List<MethodCall> calls = [];
  final List<String> outputPaths = [];
  int _running = 0;
  int maxConcurrentCompressions = 0;

  bool get compressCalled =>
      calls.any((c) => c.method == 'compressVideo' || c.method == 'transcode');

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void install() {
    _messenger.setMockMethodCallHandler(_compressChannel, _handle);
    _messenger.setMockMethodCallHandler(_media3Channel, _handleMedia3);
    _messenger.setMockMethodCallHandler(
      _pathProviderChannel,
      (_) async => workDir.path,
    );
  }

  void uninstall() {
    _messenger.setMockMethodCallHandler(_compressChannel, null);
    _messenger.setMockMethodCallHandler(_media3Channel, null);
    _messenger.setMockMethodCallHandler(_pathProviderChannel, null);
  }

  Future<Object?> _handle(MethodCall call) async {
    calls.add(call);
    final args = call.arguments as Map?;
    return switch (call.method) {
      'getMediaInfo' => jsonEncode({
        'path': args!['path'],
        'duration': durationMs,
      }),
      'compressVideo' => _compressWithPlugin(),
      _ => null,
    };
  }

  Future<Object?> _handleMedia3(MethodCall call) async {
    calls.add(call);
    if (call.method != 'transcode') return null;
    final outputPath = (call.arguments as Map)['outputPath'] as String;
    final written = await _runCompression(
      File(outputPath),
      // Media3 báo tiến độ bằng số nguyên phần trăm.
      (percent) => _sendToDart(_media3Channel, 'progress', percent.round()),
    );
    if (!written) throw PlatformException(code: 'transcode_failed');
    return null;
  }

  Future<String?> _compressWithPlugin() async {
    final output = File(
      p.join(workDir.path, 'VID_compressed_${outputPaths.length}.mp4'),
    );
    final written = await _runCompression(
      output,
      (percent) => _sendToDart(_compressChannel, 'updateProgress', percent),
    );
    if (!written) return null;
    return jsonEncode({'path': output.path, 'duration': durationMs});
  }

  /// Một lần "nén": bắn tiến độ, chờ, rồi ghi bản nén ra [output]. Trả `false`
  /// khi được cấu hình cho nén thất bại.
  Future<bool> _runCompression(
    File output,
    Future<void> Function(double percent) sendProgress,
  ) async {
    _running++;
    if (_running > maxConcurrentCompressions) {
      maxConcurrentCompressions = _running;
    }
    try {
      for (final percent in progressPercents) {
        await sendProgress(percent);
      }
      await Future<void>.delayed(compressDelay);
      final size = compressedBytes;
      if (size == null) return false;
      await output.writeAsBytes(Uint8List(size));
      outputPaths.add(output.path);
      return true;
    } finally {
      _running--;
    }
  }

  Future<void> _sendToDart(
    MethodChannel channel,
    String method,
    Object argument,
  ) => _messenger.handlePlatformMessage(
    channel.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall(method, argument)),
    (_) {},
  );
}
