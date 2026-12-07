import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/attachment_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// Chỉ trả kết quả presign trỏ về [uploadUrl] — phần còn lại không được gọi.
class _PresignOnlyApiClient implements ApiClient {
  @override
  Future<bool> refreshSession() async => false;

  _PresignOnlyApiClient(this.uploadUrl);

  final String uploadUrl;

  @override
  Future<dynamic> post(String path, {Object? body, bool auth = true}) async => {
    'uploadUrl': uploadUrl,
    'attachment': {
      'id': 'att_1',
      'url': 'https://cdn.test/att_1.mp4',
      'mime': 'video/mp4',
      'size': 0,
    },
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

const _chunkBytes = 64 * 1024;

void main() {
  group('Thân request tải lên báo tiến độ theo dữ liệu đã gửi', () {
    test(
      'Bên nhận chưa đọc tiếp sau mảnh đầu → tiến độ không nhảy lên 100%',
      () async {
        // given — tệp 4 mảnh, bên nhận dừng lại sau mảnh đầu (socket đang bận)
        final source = Uint8List(_chunkBytes * 4);
        final reported = <double>[];
        final firstChunkReceived = Completer<void>();
        late final StreamSubscription<List<int>> subscription;
        subscription = uploadBodyWithProgress(source, onProgress: reported.add)
            .listen((_) {
              if (firstChunkReceived.isCompleted) return;
              subscription.pause();
              firstChunkReceived.complete();
            });

        // when
        await firstChunkReceived.future;
        await pumpEventQueue();

        // then
        expect(
          reported,
          everyElement(lessThanOrEqualTo(0.25)),
          reason: 'chỉ mới gửi được 1/4 tệp',
        );
        await subscription.cancel();
      },
    );

    test(
      'Đọc hết → tiến độ kết thúc ở 1.0, ghép lại đúng nguyên tệp',
      () async {
        final source = Uint8List.fromList(
          List.generate(_chunkBytes * 2 + 10, (i) => i % 251),
        );
        final reported = <double>[];

        final chunks = await uploadBodyWithProgress(
          source,
          onProgress: reported.add,
        ).toList();

        expect(chunks.expand((chunk) => chunk).toList(), source);
        expect(reported.last, 1.0);
        expect(reported, orderedEquals([...reported]..sort()));
      },
    );
  });

  group('AttachmentRepository.upload — PUT lên storage', () {
    late HttpServer storage;

    setUp(() async {
      storage = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    });

    tearDown(() => storage.close(force: true));

    test(
      'Gửi Content-Length cố định (không chunked) và đúng nguyên nội dung tệp',
      () async {
        // given — presigned PUT của S3/MinIO bắt buộc có Content-Length
        final video = Uint8List.fromList(
          List.generate(_chunkBytes * 3 + 7, (i) => i % 256),
        );
        final received = Completer<(HttpHeaders, List<int>)>();
        storage.listen((request) async {
          final body = await request.expand((chunk) => chunk).toList();
          received.complete((request.headers, body));
          request.response.statusCode = HttpStatus.ok;
          await request.response.close();
        });
        final repository = AttachmentRepository(
          _PresignOnlyApiClient('http://127.0.0.1:${storage.port}/upload'),
        );
        final progress = <double>[];

        // when
        await repository.upload(
          video,
          filename: 'clip.mp4',
          onProgress: progress.add,
        );

        // then
        final (headers, body) = await received.future;
        expect(headers.contentLength, video.length);
        expect(headers.chunkedTransferEncoding, isFalse);
        expect(headers.contentType?.mimeType, 'video/mp4');
        expect(body, video);
        expect(progress.last, 1.0);
      },
    );

    test(
      'Mạng chưa nhận hết (storage chưa đọc) → thanh % chưa tới 100%',
      () async {
        // given — 24MB, lớn hơn hẳn bộ đệm socket loopback: storage chưa đọc
        // thì client chỉ đẩy được một phần nhỏ
        final video = Uint8List(24 * 1024 * 1024);
        final startReading = Completer<void>();
        storage.listen((request) async {
          await startReading.future;
          await request.drain<void>();
          request.response.statusCode = HttpStatus.ok;
          await request.response.close();
        });
        final repository = AttachmentRepository(
          _PresignOnlyApiClient('http://127.0.0.1:${storage.port}/upload'),
        );
        var latestProgress = 0.0;

        // when
        final uploading = repository.upload(
          video,
          filename: 'clip.mp4',
          onProgress: (progress) => latestProgress = progress,
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
        final progressWhileStalled = latestProgress;
        startReading.complete();
        await uploading;

        // then
        expect(
          progressWhileStalled,
          lessThan(0.5),
          reason: 'storage chưa đọc byte nào của thân request',
        );
        expect(latestProgress, 1.0);
      },
    );
  });
}
