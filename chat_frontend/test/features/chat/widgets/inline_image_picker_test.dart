import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:chat_frontend/features/chat/widgets/inline_image_picker.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/clipboard_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.fluttercandies/photo_manager');

  group('InlineImagePicker Widget Tests', () {
    testWidgets(
      'shows permission request UI when permission is denied/not determined',
      (WidgetTester tester) async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (MethodCall methodCall) async {
            if (methodCall.method == 'requestPermissionExtend' ||
                methodCall.method == 'getPermissionState') {
              return 2; // PermissionState.denied
            }
            return null;
          },
        );

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: const Scaffold(
              body: InlineImagePicker(onSendImages: _dummySend),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(Duration.zero);
        await tester.pump(Duration.zero);

        expect(
          find.textContaining('Ứng dụng cần quyền truy cập thư viện ảnh'),
          findsOneWidget,
        );
        expect(find.text('Cấp quyền'), findsOneWidget);
      },
    );

    testWidgets(
      'loads and renders image assets in grid when permission is granted',
      (WidgetTester tester) async {
        final dummyPng = Uint8List.fromList([
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
          0x00,
          0x00,
          0x00,
          0x0D,
          0x49,
          0x48,
          0x44,
          0x52,
          0x00,
          0x00,
          0x00,
          0x01,
          0x00,
          0x00,
          0x00,
          0x01,
          0x08,
          0x06,
          0x00,
          0x00,
          0x00,
          0x1F,
          0x15,
          0xC4,
          0x89,
          0x00,
          0x00,
          0x00,
          0x0D,
          0x49,
          0x44,
          0x41,
          0x54,
          0x78,
          0xDA,
          0x63,
          0x60,
          0x18,
          0x05,
          0xA3,
          0x60,
          0x14,
          0x8C,
          0x00,
          0x08,
          0x00,
          0x05,
          0x00,
          0xF9,
          0x24,
          0xB4,
          0xFC,
          0x00,
          0x00,
          0x00,
          0x00,
          0x49,
          0x45,
          0x4E,
          0x44,
          0xAE,
          0x42,
          0x60,
          0x82,
        ]);

        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (MethodCall methodCall) async {
            if (methodCall.method == 'requestPermissionExtend' ||
                methodCall.method == 'getPermissionState') {
              return 3; // PermissionState.authorized
            }
            if (methodCall.method == 'getAssetPathList') {
              return {
                'data': [
                  {
                    'id': 'all_photos',
                    'name': 'All Photos',
                    'isAll': true,
                    'assetCount': 2,
                  },
                ],
              };
            }
            if (methodCall.method == 'getAssetCountFromPath') {
              return 2;
            }
            if (methodCall.method == 'getAssetListRange') {
              return {
                'data': [
                  {
                    'id': 'photo_1',
                    'type': 1,
                    'width': 200,
                    'height': 200,
                    'duration': 0,
                    'orientation': 0,
                    'title': 'pic1.jpg',
                    'mimeType': 'image/jpeg',
                  },
                  {
                    'id': 'photo_2',
                    'type': 1,
                    'width': 200,
                    'height': 200,
                    'duration': 0,
                    'orientation': 0,
                    'title': 'pic2.jpg',
                    'mimeType': 'image/jpeg',
                  },
                ],
              };
            }
            if (methodCall.method == 'getThumb') {
              return dummyPng;
            }
            return null;
          },
        );

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('vi'),
            home: const Scaffold(
              body: InlineImagePicker(onSendImages: _dummySend),
            ),
          ),
        );

        // Run multiple pumps to drive the microtasks and futures to completion:
        await tester.pump();
        await tester.pump(Duration.zero);
        await tester.pump(Duration.zero);
        await tester.pump(Duration.zero);
        await tester.pump(); // lets paint happen

        // First item in the grid should be "Take Photo"
        expect(find.text('Take Photo'), findsOneWidget);
        expect(find.byIcon(Icons.camera_alt_outlined), findsOneWidget);

        // Verify that the GridView is populated
        expect(find.byType(GridView), findsOneWidget);

        // We have 1 camera tile + 2 asset tiles = 3 detectors total.
        final detectorFinder = find.byType(GestureDetector);
        expect(detectorFinder, findsNWidgets(3));

        // Selection state shouldn't show selection bar initially
        expect(find.textContaining('Đã chọn'), findsNothing);

        // Tap first image (index 1 in detectors)
        await tester.tap(detectorFinder.at(1));
        await tester.pump();

        // Verify bottom action bar shows up
        expect(find.text('Đã chọn 1 ảnh'), findsOneWidget);
        expect(find.text('Gửi (1)'), findsOneWidget);
        expect(
          find.text('1'),
          findsOneWidget,
        ); // selectOrder number is displayed

        // Tap second image (index 2 in detectors)
        await tester.tap(detectorFinder.at(2));
        await tester.pump();

        // Verify bottom action bar shows both
        expect(find.text('Đã chọn 2 ảnh'), findsOneWidget);
        expect(find.text('Gửi (2)'), findsOneWidget);
        expect(find.text('2'), findsOneWidget); // second order label

        // Untap first image (index 1 in detectors)
        await tester.tap(detectorFinder.at(1));
        await tester.pump();

        // Verify order shifts or counts adjust
        expect(find.text('Đã chọn 1 ảnh'), findsOneWidget);
        expect(find.text('Gửi (1)'), findsOneWidget);
        // Since first image was deselected, the remaining one should become order '1'
        expect(find.text('1'), findsOneWidget);
        expect(find.text('2'), findsNothing);
      },
    );
  });

  group('InlineImagePicker — nạp ảnh mới nhất', () {
    late List<MethodCall> channelCalls;

    List<int> rangeStarts() => [
      for (final call in channelCalls)
        if (call.method == 'getAssetListRange')
          (call.arguments as Map)['start'] as int,
    ];

    testWidgets(
      'Truy vấn thư viện → xếp mới nhất trước, không lọc kích thước/ngày tạo',
      (tester) async {
        // Filter null thì Android không ORDER BY → lưới hiện 50 ảnh CŨ nhất;
        // lọc kích thước giấu ảnh chụp màn hình có width/height NULL.
        channelCalls = _mockPhotoLibrary(tester, total: 3);

        await _pumpPicker(tester);

        final pathCall = channelCalls.firstWhere(
          (call) => call.method == 'getAssetPathList',
        );
        final filter = (pathCall.arguments as Map)['option'] as Map;
        final child = filter['child'] as Map;
        expect(child['orders'], [
          {'type': 0, 'asc': false}, // OrderOptionType.createDate, giảm dần
        ]);
        expect(((child['image'] as Map)['size'] as Map)['ignoreSize'], isTrue);
        expect((child['createDate'] as Map)['ignore'], isTrue);
      },
    );

    testWidgets(
      'Truy vấn lấy cả ảnh lẫn video, không loại video thiếu kích thước/thời lượng',
      (tester) async {
        // Khách tìm video trong lưới ảnh (kiểu Zalo) chứ không vào mục gửi tệp.
        channelCalls = _mockPhotoLibrary(tester, total: 3);

        await _pumpPicker(tester);

        final pathCall = channelCalls.firstWhere(
          (call) => call.method == 'getAssetPathList',
        );
        final args = pathCall.arguments as Map;
        expect(args['type'], 3, reason: 'RequestType.common = ảnh | video');
        final video = ((args['option'] as Map)['child'] as Map)['video'] as Map;
        expect((video['size'] as Map)['ignoreSize'], isTrue);
        expect((video['duration'] as Map)['allowNullable'], isTrue);
      },
    );

    testWidgets('Cuộn tới cuối lưới → nạp trang kế, hết ảnh thì dừng', (
      tester,
    ) async {
      channelCalls = _mockPhotoLibrary(tester, total: 150);
      await _pumpPicker(tester);
      expect(rangeStarts(), [0]);

      for (var i = 0; i < 3; i++) {
        await tester.drag(find.byType(GridView), const Offset(0, -30000));
        await _settleChannelCalls(tester);
      }

      expect(rangeStarts(), [
        0,
        60,
        120,
      ], reason: 'trang 3 chỉ có 30/60 ảnh → không gọi thêm trang 4');
    });

    testWidgets('Quay lại app từ nền → nạp lại từ đầu để thấy ảnh mới', (
      tester,
    ) async {
      channelCalls = _mockPhotoLibrary(tester, total: 3);
      await _pumpPicker(tester);
      expect(rangeStarts(), [0]);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _settleChannelCalls(tester);

      expect(rangeStarts(), [0, 0]);
    });
  });

  group('InlineImagePicker — video trong lưới', () {
    testWidgets('Ô video hiện thời lượng (m:ss, h:mm:ss), ô ảnh thì không', (
      tester,
    ) async {
      _mockPhotoLibrary(
        tester,
        assets: [
          _imageAssetMap(0),
          _videoAssetMap('short', seconds: 15),
          _videoAssetMap('long', seconds: 3725),
        ],
      );

      await _pumpPicker(tester);

      expect(find.text('0:15'), findsOneWidget);
      expect(find.text('1:02:05'), findsOneWidget);
      expect(
        find.byIcon(Icons.videocam),
        findsNWidgets(2),
        reason: 'chỉ 2 ô video có biểu tượng máy quay',
      );
    });

    testWidgets(
      'Chọn video rồi Gửi → chuyển nguyên tệp mp4, không đi đường nén ảnh',
      (tester) async {
        // given — thư viện có 1 video, tệp thật nằm ở thư mục tạm
        final tempDir = Directory.systemTemp.createTempSync('inline_picker');
        addTearDown(() => tempDir.deleteSync(recursive: true));
        final videoBytes = Uint8List.fromList(List.generate(64, (i) => i));
        final videoFile = File('${tempDir.path}/clip.mp4')
          ..writeAsBytesSync(videoBytes);
        _mockPhotoLibrary(
          tester,
          assets: [_videoAssetMap('clip', seconds: 8)],
          fullFilePath: videoFile.path,
        );
        final sent = Completer<List<ClipboardFile>>();
        await _pumpPicker(
          tester,
          onSendImages: (files) async {
            sent.complete(files);
          },
        );

        // when
        await tester.tap(find.text('0:08'));
        await tester.pump();
        await tester.tap(find.text('Gửi (1)'));
        // Đọc tệp là IO thật — phải cho vòng lặp sự kiện thật chạy.
        for (var i = 0; i < 20 && !sent.isCompleted; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }

        // then
        expect(sent.isCompleted, isTrue, reason: 'đã gọi onSendImages');
        final files = await sent.future;
        expect(files, hasLength(1));
        expect(files.single.name, 'clip.mp4');
        expect(files.single.mimeType, 'video/mp4');
        expect(
          files.single.bytes,
          videoBytes,
          reason: 'video gửi nguyên bản, hàng đợi gửi mới nén',
        );
      },
    );
  });

  group('InlineImagePicker — quyền chỉ một số ảnh', () {
    const limitedPermission = 4; // PermissionState.limited

    testWidgets(
      'Chỉ cho phép một số ảnh → vẫn hiện ảnh được phép kèm dải "Quản lý"',
      (tester) async {
        // Trước đây dùng `isAuth` nên quyền giới hạn bị coi như bị từ chối →
        // kẹt ở màn "Cấp quyền" dù đã có ảnh được phép.
        _mockPhotoLibrary(tester, total: 2, permissionState: limitedPermission);

        await _pumpPicker(tester);

        expect(find.text('Cấp quyền'), findsNothing);
        expect(find.byType(GridView), findsOneWidget);
        expect(
          find.text('Bạn chỉ cho phép truy cập một số ảnh.'),
          findsOneWidget,
        );
        expect(find.text('Quản lý'), findsOneWidget);
      },
    );

    testWidgets('Quản lý → Chọn thêm ảnh → nạp lại để hiện ảnh vừa cho phép', (
      tester,
    ) async {
      final calls = _mockPhotoLibrary(
        tester,
        total: 2,
        permissionState: limitedPermission,
      );
      await _pumpPicker(tester);
      int rangeCallCount() =>
          calls.where((call) => call.method == 'getAssetListRange').length;
      expect(rangeCallCount(), 1);

      await tester.tap(find.text('Quản lý'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400)); // sheet trượt lên
      expect(find.text('Cho phép truy cập tất cả ảnh'), findsOneWidget);
      await tester.tap(find.text('Chọn thêm ảnh'));
      await _settleChannelCalls(tester);

      expect(rangeCallCount(), 2);
    });

    testWidgets('Cho phép toàn bộ thư viện → không hiện dải "Quản lý"', (
      tester,
    ) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        MethodCall call,
      ) async {
        switch (call.method) {
          case 'requestPermissionExtend':
            return 3; // PermissionState.authorized
          case 'getAssetPathList':
            return {'data': <Object>[]};
        }
        return null;
      });

      await _pumpPicker(tester);

      expect(find.byType(GridView), findsOneWidget);
      expect(find.text('Quản lý'), findsNothing);
    });
  });
}

/// Giả lập kênh photo_manager: thư viện có [total] ảnh (hoặc đúng [assets]),
/// trả về danh sách lời gọi kênh để test đối chiếu.
List<MethodCall> _mockPhotoLibrary(
  WidgetTester tester, {
  int? total,
  List<Map<String, Object>>? assets,
  String? fullFilePath,
  int permissionState = 3, // PermissionState.authorized
}) {
  final library =
      assets ?? [for (var i = 0; i < (total ?? 0); i++) _imageAssetMap(i)];
  final calls = <MethodCall>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('com.fluttercandies/photo_manager'),
    (MethodCall call) async {
      calls.add(call);
      switch (call.method) {
        case 'requestPermissionExtend':
        case 'getPermissionState':
          return permissionState;
        case 'getAssetPathList':
          return {
            'data': [
              {
                'id': 'recent',
                'name': 'Recent',
                'isAll': true,
                'assetCount': library.length,
              },
            ],
          };
        case 'getAssetCountFromPath':
          return library.length;
        case 'getAssetListRange':
          final args = call.arguments as Map;
          final start = args['start'] as int;
          final end = math.min(args['end'] as int, library.length);
          return {
            'data': [for (var i = start; i < end; i++) library[i]],
          };
        case 'getFullFile':
          return fullFilePath;
      }
      return null;
    },
  );
  return calls;
}

Future<void> _dummySend(List<dynamic> files) async {}

Future<void> _pumpPicker(
  WidgetTester tester, {
  Future<void> Function(List<ClipboardFile> files) onSendImages = _dummySend,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('vi'),
      home: Scaffold(body: InlineImagePicker(onSendImages: onSendImages)),
    ),
  );
  await _settleChannelCalls(tester);
}

/// Thumbnail mock trả null nên vòng xoay chạy mãi — không dùng pumpAndSettle.
Future<void> _settleChannelCalls(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(Duration.zero);
  }
}

Map<String, Object> _imageAssetMap(int index) => {
  'id': 'photo_$index',
  'type': 1,
  'width': 200,
  'height': 200,
  'duration': 0,
  'orientation': 0,
  'mimeType': 'image/jpeg',
};

Map<String, Object> _videoAssetMap(String id, {required int seconds}) => {
  'id': id,
  'type': 2, // AssetType.video
  'width': 1280,
  'height': 720,
  'duration': seconds,
  'orientation': 0,
  'mimeType': 'video/mp4',
};
