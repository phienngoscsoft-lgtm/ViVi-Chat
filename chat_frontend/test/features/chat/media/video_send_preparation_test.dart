import 'dart:io';

import 'package:chat_frontend/features/chat/media/video_send_preparation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:video_compress/video_compress.dart';

import '../../../helpers/fake_native_video_compressor.dart';

const _mb = 1024 * 1024;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late FakeNativeVideoCompressor native;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('video_send_test');
    native = FakeNativeVideoCompressor(tempDir)..install();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    native.uninstall();
    await tempDir.delete(recursive: true);
  });

  /// Video giả trên đĩa — bộ nén giả chỉ đọc dung lượng, không đọc nội dung.
  Future<String> videoFile(String name, {required int sizeBytes}) async {
    final file = File(p.join(tempDir.path, name));
    await file.writeAsBytes(Uint8List(sizeBytes));
    return file.path;
  }

  group('prepareVideoForSend — khi nào nén', () {
    test(
      'Video 9MB bitrate cao trên Android → gửi bản nén 720p, đuôi .mp4',
      () async {
        // given — 9MB trong 10 giây ≈ 7.5 Mbps, cao hơn mức bộ nén cho ra
        final path = await videoFile('IMG_0001.MOV', sizeBytes: 9 * _mb);
        native
          ..durationMs = 10000
          ..compressedBytes = 2 * _mb;

        // when
        final prepared = await prepareVideoForSend(path, name: 'IMG_0001.MOV');

        // then
        expect(prepared.bytes.length, 2 * _mb);
        expect(prepared.name, 'IMG_0001.mp4');
        final transcodeCall = native.calls.singleWhere(
          (call) => call.method == 'transcode',
        );
        expect(transcodeCall.arguments, containsPair('maxShortSide', 720));
        expect(transcodeCall.arguments, containsPair('videoBitrate', 2000000));
        expect(
          File(native.outputPaths.single).existsSync(),
          isFalse,
          reason: 'bản nén tạm phải được dọn sau khi đọc',
        );
      },
    );

    test(
      'Video 9MB bitrate cao trên iPhone → nén bằng plugin ở mức 720p',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        final path = await videoFile('IMG_0001.MOV', sizeBytes: 9 * _mb);
        native.compressedBytes = 2 * _mb;

        final prepared = await prepareVideoForSend(path, name: 'IMG_0001.MOV');

        expect(prepared.bytes.length, 2 * _mb);
        expect(prepared.name, 'IMG_0001.mp4');
        final compressCall = native.calls.singleWhere(
          (call) => call.method == 'compressVideo',
        );
        expect(
          (compressCall.arguments as Map)['quality'],
          VideoQuality.Res1280x720Quality.index,
        );
        expect(File(native.outputPaths.single).existsSync(), isFalse);
      },
    );

    test('Video dưới 8MB → gửi nguyên bản, không gọi bộ nén', () async {
      final path = await videoFile('short.mp4', sizeBytes: 3 * _mb);

      final prepared = await prepareVideoForSend(path, name: 'short.mp4');

      expect(prepared.bytes.length, 3 * _mb);
      expect(prepared.name, 'short.mp4');
      expect(native.compressCalled, isFalse);
    });

    test(
      'Video đã gọn sẵn (bitrate thấp) → gửi nguyên bản, không gọi bộ nén',
      () async {
        // given — 9MB trong 60 giây ≈ 1.3 Mbps, nén lại không nhỏ đi được
        final path = await videoFile('forwarded.mp4', sizeBytes: 9 * _mb);
        native.durationMs = 60000;

        final prepared = await prepareVideoForSend(path, name: 'forwarded.mp4');

        expect(prepared.bytes.length, 9 * _mb);
        expect(native.compressCalled, isFalse);
      },
    );

    test('Không đọc được độ dài video → vẫn thử nén', () async {
      final path = await videoFile('unknown.mp4', sizeBytes: 9 * _mb);
      native.durationMs = null;

      await prepareVideoForSend(path, name: 'unknown.mp4');

      expect(native.compressCalled, isTrue);
    });

    test('Nền tảng không có bộ nén (Windows) → gửi nguyên bản', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final path = await videoFile('desktop.mp4', sizeBytes: 9 * _mb);

      final prepared = await prepareVideoForSend(path, name: 'desktop.mp4');

      expect(prepared.bytes.length, 9 * _mb);
      expect(native.calls, isEmpty);
    });
  });

  group('prepareVideoForSend — nén hỏng thì vẫn gửi được', () {
    test('Bộ nén iPhone thất bại (plugin trả null) → gửi nguyên bản', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final path = await videoFile('broken.mov', sizeBytes: 9 * _mb);
      native.compressedBytes = null;

      final prepared = await prepareVideoForSend(path, name: 'broken.mov');

      expect(prepared.bytes.length, 9 * _mb);
      expect(prepared.name, 'broken.mov');
    });

    test('Bộ nén Android thất bại (ném lỗi) → gửi nguyên bản', () async {
      final path = await videoFile('broken.mp4', sizeBytes: 9 * _mb);
      native.compressedBytes = null;

      final prepared = await prepareVideoForSend(path, name: 'broken.mp4');

      expect(prepared.bytes.length, 9 * _mb);
      expect(prepared.name, 'broken.mp4');
    });

    test(
      'Bản nén không nhỏ hơn đáng kể (> 80% bản gốc) → gửi nguyên bản',
      () async {
        final path = await videoFile('dense.mp4', sizeBytes: 9 * _mb);
        native.compressedBytes = (8.5 * _mb).toInt();

        final prepared = await prepareVideoForSend(path, name: 'dense.mp4');

        expect(prepared.bytes.length, 9 * _mb);
        expect(prepared.name, 'dense.mp4');
        expect(File(native.outputPaths.single).existsSync(), isFalse);
      },
    );
  });

  group('prepareVideoForSend — tiến độ và xếp hàng', () {
    test('% tiến độ của bộ nén → onCompressProgress nhận 0..1', () async {
      final path = await videoFile('clip.mp4', sizeBytes: 9 * _mb);
      native.progressPercents = [25, 50, 100];
      final reported = <double>[];

      await prepareVideoForSend(
        path,
        name: 'clip.mp4',
        onCompressProgress: reported.add,
      );

      expect(reported, [0.25, 0.5, 1.0]);
    });

    test('Hai video cùng lúc → nén lần lượt, không gọi chồng bộ nén', () async {
      // given — bộ nén native từ chối (busy) nếu bị gọi khi đang nén dở
      final first = await videoFile('first.mov', sizeBytes: 9 * _mb);
      final second = await videoFile('second.mov', sizeBytes: 9 * _mb);
      native.compressDelay = const Duration(milliseconds: 50);

      // when
      final results = await Future.wait([
        prepareVideoForSend(first, name: 'first.mov'),
        prepareVideoForSend(second, name: 'second.mov'),
      ]);

      // then
      expect(native.maxConcurrentCompressions, 1);
      expect(
        results.map((video) => video.name),
        ['first.mp4', 'second.mp4'],
        reason: 'cả hai đều được nén (bản nén đổi đuôi .mp4)',
      );
      expect(native.outputPaths, hasLength(2));
    });
  });

  group('prepareVideoBytesForSend — video đang nằm trong RAM', () {
    test('Video lớn → nén qua bản tạm rồi dọn sạch bản tạm', () async {
      final original = Uint8List(9 * _mb);

      final prepared = await prepareVideoBytesForSend(
        original,
        name: 'from_outbox.mov',
      );

      expect(prepared.bytes.length, native.compressedBytes);
      expect(prepared.name, 'from_outbox.mp4');
      expect(
        tempDir.listSync(),
        isEmpty,
        reason: 'không để sót bản tạm lẫn bản nén',
      );
    });

    test('Video nhỏ → trả nguyên bytes, không ghi bản tạm', () async {
      final original = Uint8List(2 * _mb);

      final prepared = await prepareVideoBytesForSend(
        original,
        name: 'small.mp4',
      );

      expect(identical(prepared.bytes, original), isTrue);
      expect(native.calls, isEmpty);
    });
  });
}
