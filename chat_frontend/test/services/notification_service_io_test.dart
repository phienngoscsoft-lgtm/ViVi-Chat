import 'dart:async';
import 'dart:io' as io;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fake_async/fake_async.dart';
import 'package:chat_frontend/services/notification_service_io.dart';

/// Tạo PNG hợp lệ (hình chữ nhật đặc màu) để test `roundAvatarForWindowsLogo` —
/// hàm đó cần decode được ảnh thật qua `dart:ui`, không thể chỉ dùng bytes giả.
Future<io.File> _writeTestPng(
  String path, {
  int width = 64,
  int height = 64,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFFF00FF),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final file = io.File(path);
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file;
}

/// Đọc pixel thô (RGBA, 64x64) của PNG kết quả để kiểm hình dạng thật sự đã vẽ.
Future<ByteData> _readPixels(io.File png) async {
  final codec = await ui.instantiateImageCodec(await png.readAsBytes());
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return data!;
}

int _alphaAt(ByteData rgba, int x, int y, {int width = 64}) =>
    rgba.getUint8((y * width + x) * 4 + 3);

/// Feature 032, US3 (FR-006/FR-007) — [loadAvatarFileForNotification] KHÔNG
/// BAO GIỜ được để lỗi/timeout thoát ra ngoài hay treo notification: mọi
/// nhánh lỗi phải rơi về ảnh mặc định trong đúng giới hạn thời gian.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getTemporaryDirectory') {
            return io.Directory.systemTemp.path;
          }
          return null;
        });
  });

  tearDown(() {
    // Trả seam về mặc định để không rò rỉ fake sang test khác import chung
    // instance top-level này (biến module-level, không phải field instance).
    avatarCacheFetcher = (url) => throw UnimplementedError(
      'avatarCacheFetcher chưa được set lại trong test này',
    );
  });

  group('loadAvatarFileForNotification', () {
    test(
      'avatarUrl null → trả ảnh mặc định (app_icon.png), không gọi mạng',
      () async {
        var fetcherCalled = false;
        avatarCacheFetcher = (url) {
          fetcherCalled = true;
          throw StateError('không được gọi khi avatarUrl null');
        };

        final file = await loadAvatarFileForNotification(null);

        expect(fetcherCalled, isFalse);
        expect(file, isNotNull);
        expect(file!.existsSync(), isTrue);
      },
    );

    test('avatarUrl rỗng → trả ảnh mặc định, không gọi mạng', () async {
      avatarCacheFetcher = (url) => throw StateError('không được gọi');

      final file = await loadAvatarFileForNotification('');

      expect(file, isNotNull);
      expect(file!.existsSync(), isTrue);
    });

    test(
      'Tải thành công → trả đúng file đã tải, không phải ảnh mặc định',
      () async {
        final fakeFile = io.File(
          '${io.Directory.systemTemp.path}/fake_avatar.png',
        )..writeAsBytesSync([1, 2, 3]);
        avatarCacheFetcher = (url) async => fakeFile;

        final file = await loadAvatarFileForNotification(
          'https://cdn.example.com/avatars/u1/64.png',
        );

        expect(file?.path, fakeFile.path);
      },
    );

    test('Tải lỗi (throw) → KHÔNG ném ra ngoài, rơi về ảnh mặc định', () async {
      avatarCacheFetcher = (url) async => throw Exception('network error');

      final file = await loadAvatarFileForNotification(
        'https://cdn.example.com/avatars/u1/64.png',
      );

      expect(file, isNotNull);
      expect(file!.existsSync(), isTrue);
    });

    test('Tải treo quá ngưỡng timeout → KHÔNG chờ vô hạn, rơi về ảnh mặc định '
        'trong đúng giới hạn thời gian (FR-006)', () {
      fakeAsync((async) {
        avatarCacheFetcher = (url) {
          // Không bao giờ hoàn tất trong đời test — mô phỏng mạng treo.
          return Completer<io.File>().future;
        };

        io.File? result;
        var completed = false;
        loadAvatarFileForNotification('https://cdn.example.com/u1.png').then((
          file,
        ) {
          result = file;
          completed = true;
        });

        // Ngay trước ngưỡng timeout: vẫn đang chờ, chưa fallback.
        async.elapse(const Duration(milliseconds: 1900));
        expect(completed, isFalse);

        // Qua ngưỡng timeout (2s, xem _avatarFetchTimeout): phải fallback.
        async.elapse(const Duration(milliseconds: 200));
        expect(completed, isTrue);
        expect(result, isNotNull);
        expect(result!.existsSync(), isTrue);
      });
    });
  });

  group('loadAvatarFileForNotification — gộp thông báo (FR-005)', () {
    test(
      'Gọi liên tiếp với avatarUrl khác nhau (mô phỏng 2 người gửi kế tiếp '
      'trong cùng hội thoại) → mỗi lần trả đúng file của avatarUrl vừa gọi, '
      'không có cache/nhớ theo hội thoại khiến lần sau dùng nhầm avatar cũ',
      () async {
        // showLocalNotification() không tự giữ state gì theo chatId — nó chỉ
        // forward avatarUrl xuống thẳng loadAvatarFileForNotification(), nên
        // bất biến FR-005 thực chất nằm ở đây: hàm này có stateless đúng
        // avatarUrl đưa vào hay không.
        final files = <String, io.File>{};
        avatarCacheFetcher = (url) async {
          final safeName = url.replaceAll(RegExp(r'[^a-zA-Z0-9_.]'), '_');
          final file = io.File('${io.Directory.systemTemp.path}/$safeName')
            ..writeAsBytesSync([1]);
          files[url] = file;
          return file;
        };

        // given — tin của Alice tới trước
        final aliceFile = await loadAvatarFileForNotification(
          'https://cdn.example.com/alice.png',
        );

        // when — tin của Bob tới sau, cùng hội thoại (ghi đè thông báo cũ)
        final bobFile = await loadAvatarFileForNotification(
          'https://cdn.example.com/bob.png',
        );

        // then — mỗi lần gọi trả đúng file của avatarUrl vừa yêu cầu.
        expect(
          aliceFile?.path,
          files['https://cdn.example.com/alice.png']!.path,
        );
        expect(bobFile?.path, files['https://cdn.example.com/bob.png']!.path);
        expect(bobFile?.path, isNot(equals(aliceFile?.path)));
      },
    );
  });

  group(
    'roundAvatarForWindowsLogo — bo tròn + thu nhỏ avatar trong khung appLogoOverride',
    () {
      test('Ảnh hợp lệ → trả file PNG mới, cùng kích thước khung (side x side) '
          'với ảnh gốc, decode được', () async {
        final source = await _writeTestPng(
          '${io.Directory.systemTemp.path}/round_test_source.png',
          width: 64,
          height: 64,
        );

        final rounded = await roundAvatarForWindowsLogo(source);

        expect(rounded, isNotNull);
        expect(rounded!.existsSync(), isTrue);
        final codec = await ui.instantiateImageCodec(
          await rounded.readAsBytes(),
        );
        final frame = await codec.getNextFrame();
        expect(frame.image.width, 64);
        expect(frame.image.height, 64);
        frame.image.dispose();
        codec.dispose();
      });

      test(
        'Ảnh hợp lệ → tâm khung đặc màu avatar, 4 góc khung trong suốt '
        '(đã bo tròn) và cạnh giữa khung cũng trong suốt (đã thu nhỏ)',
        () async {
          final source = await _writeTestPng(
            '${io.Directory.systemTemp.path}/round_test_shape.png',
            width: 64,
            height: 64,
          );

          final rounded = await roundAvatarForWindowsLogo(source);
          final pixels = await _readPixels(rounded!);

          // Tâm khung = giữa avatar → phải còn nguyên màu nguồn.
          expect(_alphaAt(pixels, 32, 32), 255, reason: 'tâm avatar phải đặc');
          // 4 góc khung: nằm ngoài hình tròn → trong suốt.
          for (final corner in const [(2, 2), (61, 2), (2, 61), (61, 61)]) {
            expect(
              _alphaAt(pixels, corner.$1, corner.$2),
              0,
              reason:
                  'góc (${corner.$1},${corner.$2}) phải trong suốt sau bo tròn',
            );
          }
          // Điểm giữa cạnh trên khung: bên trong hình tròn nội tiếp khung nhưng
          // NGOÀI avatar đã thu nhỏ → trong suốt. Đây là điểm mà crop:circle của
          // Windows không xử lý được, chứng minh phải tự vẽ.
          expect(
            _alphaAt(pixels, 32, 2),
            0,
            reason: 'viền quanh avatar phải trong suốt (avatar đã thu nhỏ)',
          );
        },
      );

      test('File không phải ảnh hợp lệ → trả null, không ném lỗi', () async {
        final invalid = io.File(
          '${io.Directory.systemTemp.path}/round_test_invalid.png',
        )..writeAsBytesSync([1, 2, 3, 4]);

        final rounded = await roundAvatarForWindowsLogo(invalid);

        expect(rounded, isNull);
      });
    },
  );
}
