import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/attachment_repository.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/media_window/media_viewer_open_request.dart';
import 'package:chat_frontend/features/chat/media_window/media_viewer_window_host.dart';
import 'package:chat_frontend/features/chat/media_window/media_window_codec.dart';
import 'package:chat_frontend/features/chat/media_window/media_window_platform.dart';
import 'package:chat_frontend/features/chat/media_window/media_window_protocol.dart';
import 'package:chat_frontend/features/chat/widgets/media_gallery_models.dart';

/// Hệ điều hành giả: ghi lại mọi lời gọi sang cửa sổ ảnh và cho phép test
/// đóng vai cửa sổ ảnh gọi ngược về host.
class _FakeWindowPlatform implements MediaWindowPlatform {
  MediaWindowHandler? handler;
  int createdWindows = 0;
  int mainWindowRaised = 0;
  int mainWindowFocused = 0;
  bool viewerAlive = true;
  bool failCreate = false;
  final sent = <({MediaWindowMethod method, Map<String, Object?> args})>[];
  final _windowsChanged = StreamController<void>.broadcast();

  List<MediaWindowMethod> get sentMethods => [for (final c in sent) c.method];

  /// Phiên của lần `show` gần nhất.
  String get shownSessionId => MediaWindowCodec.decodeSession(
    sent
        .lastWhere((c) => c.method == MediaWindowMethod.show)
        .args[MediaWindowArg.session],
  ).sessionId;

  Future<Object?> fromViewer(
    MediaWindowMethod method, [
    Map<Object?, Object?> args = const {},
  ]) => handler!(method, args);

  void closeViewerWindowByOs() {
    viewerAlive = false;
    _windowsChanged.add(null);
  }

  @override
  Future<void> createViewerWindow() async {
    createdWindows++;
    if (failCreate) throw StateError('không tạo được cửa sổ');
    viewerAlive = true;
  }

  @override
  Future<bool> isViewerWindowAlive() async => viewerAlive;

  @override
  Stream<void> get windowsChanged => _windowsChanged.stream;

  @override
  Future<void> attachHandler(MediaWindowHandler handler) async =>
      this.handler = handler;

  @override
  void detachHandler(MediaWindowHandler handler) {
    if (this.handler == handler) this.handler = null;
  }

  @override
  Future<Object?> invoke(
    MediaWindowMethod method,
    Map<String, Object?> arguments,
  ) async {
    sent.add((method: method, args: arguments));
    return null;
  }

  @override
  Future<Rect> mainWindowBounds() async =>
      const Rect.fromLTWH(100, 100, 1200, 800);

  @override
  Future<void> bringMainWindowToFront() async => mainWindowRaised++;

  @override
  Future<void> focusMainWindowIfShown() async => mainWindowFocused++;
}

/// Repository giả: chỉ `refreshUrl` — cửa sổ ảnh xin link tài liệu qua đó.
class _FakeAttachmentRepository extends Fake implements AttachmentRepository {
  /// Mã HTTP lỗi khi refresh; null → trả link mới.
  int? refreshFailsWith;

  @override
  Future<Attachment> refreshUrl(String attachmentId) async {
    final status = refreshFailsWith;
    if (status != null) throw ApiException(status, 'FORBIDDEN', 'mất quyền');
    return _pdf.copyWithUrl(url: 'https://files.test/fresh.pdf');
  }
}

const _pdf = Attachment(
  id: 'att-pdf',
  url: 'https://files.test/report.pdf',
  mime: 'application/pdf',
  size: 1024,
  name: 'report.pdf',
);

MediaViewerOpenRequest _requestFor(
  String url, {
  MediaGalleryPageLoader? loadPage,
}) => MediaViewerOpenRequest(
  items: [MediaGalleryItem.standalone(url)],
  initialIndex: 0,
  headerTitle: 'Hội thoại',
  loadPage: loadPage,
);

void main() {
  late _FakeWindowPlatform platform;
  late ProviderContainer container;
  late MediaViewerWindowHost host;
  late _FakeAttachmentRepository attachments;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    platform = _FakeWindowPlatform();
    attachments = _FakeAttachmentRepository();
    container = ProviderContainer(
      overrides: [attachmentRepositoryProvider.overrideWithValue(attachments)],
    );
    host = MediaViewerWindowHost(container: container, platform: platform);
  });

  tearDown(() async {
    await host.dispose();
    container.dispose();
  });

  /// Mở ảnh lần đầu và đóng vai cửa sổ ảnh báo sẵn sàng.
  Future<void> openFirstImage(String url) async {
    final opening = host.open(_requestFor(url));
    await Future<void>.delayed(Duration.zero);
    await platform.fromViewer(MediaWindowMethod.ready);
    await opening;
  }

  group('Mở ảnh — chỉ một cửa sổ ảnh (US1, US2)', () {
    test('Lần đầu → tạo cửa sổ, đợi cửa sổ sẵn sàng rồi mới gửi ảnh', () async {
      // given
      final opening = host.open(_requestFor('https://files.test/a.jpg'));
      await Future<void>.delayed(Duration.zero);

      // then — chưa sẵn sàng thì chưa gửi gì
      expect(platform.createdWindows, 1);
      expect(platform.sent, isEmpty);

      // when
      await platform.fromViewer(MediaWindowMethod.ready);
      await opening;

      // then
      expect(platform.sentMethods, [MediaWindowMethod.show]);
      final show = platform.sent.single.args;
      final session = MediaWindowCodec.decodeSession(
        show[MediaWindowArg.session],
      );
      expect(session.items.single.messageId, 'https://files.test/a.jpg');
      expect(session.headerTitle, 'Hội thoại');
      expect(
        show[MediaWindowArg.anchorBounds],
        isNotNull,
        reason: 'lần đầu phải gửi vị trí cửa sổ chính để đặt cửa sổ ảnh',
      );
    });

    test(
      'Bấm 5 ảnh dồn dập khi cửa sổ đang khởi động → 1 cửa sổ, hiện ảnh cuối',
      () async {
        // given
        final openings = [
          for (var i = 1; i <= 5; i++)
            host.open(_requestFor('https://files.test/$i.jpg')),
        ];
        await Future<void>.delayed(Duration.zero);

        // when
        await platform.fromViewer(MediaWindowMethod.ready);
        await Future.wait(openings);

        // then
        expect(platform.createdWindows, 1);
        expect(platform.sentMethods, [MediaWindowMethod.show]);
        final session = MediaWindowCodec.decodeSession(
          platform.sent.single.args[MediaWindowArg.session],
        );
        expect(session.items.single.messageId, 'https://files.test/5.jpg');
      },
    );

    test(
      'Cửa sổ ảnh đã có (kể cả đang ẩn) → không tạo thêm, chỉ thay nội dung',
      () async {
        // given
        await openFirstImage('https://files.test/a.jpg');
        await platform.fromViewer(MediaWindowMethod.closedByUser, {
          MediaWindowArg.sessionId: platform.shownSessionId,
        });

        // when
        await host.open(_requestFor('https://files.test/b.jpg'));

        // then
        expect(platform.createdWindows, 1);
        expect(platform.sentMethods, [
          MediaWindowMethod.show,
          MediaWindowMethod.show,
        ]);
        expect(
          platform.sent.last.args[MediaWindowArg.anchorBounds],
          isNull,
          reason: 'lần sau giữ vị trí người dùng đã kéo cửa sổ ảnh tới',
        );
      },
    );

    test('Hệ điều hành đã đóng cửa sổ ảnh → lần mở sau tạo lại', () async {
      // given
      await openFirstImage('https://files.test/a.jpg');
      platform.closeViewerWindowByOs();
      await Future<void>.delayed(Duration.zero);

      // when
      final reopening = host.open(_requestFor('https://files.test/b.jpg'));
      await Future<void>.delayed(Duration.zero);

      // then
      expect(platform.createdWindows, 2);
      await platform.fromViewer(MediaWindowMethod.ready);
      await reopening;
    });

    test(
      'Không tạo được cửa sổ ảnh → open báo lỗi để rơi về lớp phủ',
      () async {
        platform.failCreate = true;

        await expectLater(
          host.open(_requestFor('https://files.test/a.jpg')),
          throwsA(isA<StateError>()),
        );
      },
    );
  });

  group('Mở tài liệu — dùng chung cửa sổ ảnh (Feature 038 mở rộng)', () {
    /// Mở [_pdf] và đóng vai cửa sổ ảnh báo sẵn sàng nếu cửa sổ còn mới.
    Future<String> openPdf() async {
      final opening = host.openDocument(_pdf);
      await Future<void>.delayed(Duration.zero);
      if (platform.sent.isEmpty)
        await platform.fromViewer(MediaWindowMethod.ready);
      await opening;
      return MediaWindowCodec.decodeDocument(
        platform.sent.last.args[MediaWindowArg.document],
      ).sessionId;
    }

    test('Mở PDF → gửi phiên tài liệu, không kèm phiên ảnh', () async {
      await openPdf();

      final show = platform.sent.single.args;
      expect(show[MediaWindowArg.session], isNull);
      final document = MediaWindowCodec.decodeDocument(
        show[MediaWindowArg.document],
      );
      expect(document.attachment.name, 'report.pdf');
    });

    test('Đang xem ảnh rồi mở PDF → cùng một cửa sổ, thay nội dung', () async {
      await openFirstImage('https://files.test/a.jpg');

      await host.openDocument(_pdf);

      expect(platform.createdWindows, 1);
      expect(platform.sentMethods, [
        MediaWindowMethod.show,
        MediaWindowMethod.show,
      ]);
      expect(platform.sent.last.args[MediaWindowArg.document], isNotNull);
    });

    test('Cửa sổ tài liệu xin link → cửa sổ chính trả link mới', () async {
      final sessionId = await openPdf();

      final fresh = await platform.fromViewer(MediaWindowMethod.freshUrl, {
        MediaWindowArg.sessionId: sessionId,
      });

      expect(fresh, 'https://files.test/fresh.pdf');
    });

    test('Người xem đã mất quyền (403) → ACCESS_DENIED', () async {
      final sessionId = await openPdf();
      attachments.refreshFailsWith = 403;

      await expectLater(
        platform.fromViewer(MediaWindowMethod.freshUrl, {
          MediaWindowArg.sessionId: sessionId,
        }),
        throwsA(
          isA<PlatformException>().having(
            (e) => e.code,
            'code',
            MediaWindowError.accessDenied,
          ),
        ),
      );
    });

    test(
      'Phiên tài liệu xin hành động của ảnh (thả cảm xúc) → ACTION_FAILED',
      () async {
        final sessionId = await openPdf();

        await expectLater(
          platform.fromViewer(MediaWindowMethod.toggleReaction, {
            MediaWindowArg.sessionId: sessionId,
            MediaWindowArg.messageId: 'm1',
            MediaWindowArg.emoji: '👍',
          }),
          throwsA(
            isA<PlatformException>().having(
              (e) => e.code,
              'code',
              MediaWindowError.actionFailed,
            ),
          ),
        );
      },
    );
  });

  group('Lời gọi từ cửa sổ ảnh', () {
    test('Yêu cầu của phiên đã bị thay → STALE_VIEWER_SESSION', () async {
      // given — phiên cũ bị thay bởi ảnh khác
      await openFirstImage('https://files.test/a.jpg');
      final oldSessionId = platform.shownSessionId;
      await host.open(_requestFor('https://files.test/b.jpg'));

      // when / then
      await expectLater(
        platform.fromViewer(MediaWindowMethod.loadPage, {
          MediaWindowArg.sessionId: oldSessionId,
        }),
        throwsA(
          isA<PlatformException>().having(
            (e) => e.code,
            'code',
            MediaWindowError.staleViewerSession,
          ),
        ),
      );
    });

    test(
      'Người dùng đã đóng cửa sổ ảnh → yêu cầu muộn của phiên đó bị từ chối',
      () async {
        await openFirstImage('https://files.test/a.jpg');
        final sessionId = platform.shownSessionId;
        await platform.fromViewer(MediaWindowMethod.closedByUser, {
          MediaWindowArg.sessionId: sessionId,
        });

        await expectLater(
          platform.fromViewer(MediaWindowMethod.loadPage, {
            MediaWindowArg.sessionId: sessionId,
          }),
          throwsA(isA<PlatformException>()),
        );
      },
    );

    test(
      'Người dùng đóng cửa sổ ảnh → trả focus về cửa sổ chính (macOS không nhảy sang app khác)',
      () async {
        await openFirstImage('https://files.test/a.jpg');

        await platform.fromViewer(MediaWindowMethod.closedByUser, {
          MediaWindowArg.sessionId: platform.shownSessionId,
        });

        expect(platform.mainWindowFocused, 1);
        expect(
          platform.mainWindowRaised,
          0,
          reason: 'chỉ trả focus, không lôi cửa sổ chính đang ẩn/thu nhỏ lên',
        );
      },
    );

    test(
      'Nạp trang kho hỏng → ACTION_FAILED kèm câu thân thiện, không lộ lỗi gốc',
      () async {
        // given
        final opening = host.open(
          _requestFor(
            'https://files.test/a.jpg',
            loadPage: (_) async => throw Exception('SQLState 23505 leaked'),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        await platform.fromViewer(MediaWindowMethod.ready);
        await opening;

        // when / then
        await expectLater(
          platform.fromViewer(MediaWindowMethod.loadPage, {
            MediaWindowArg.sessionId: platform.shownSessionId,
          }),
          throwsA(
            isA<PlatformException>()
                .having((e) => e.code, 'code', MediaWindowError.actionFailed)
                .having(
                  (e) => e.message,
                  'message',
                  isNot(contains('SQLState')),
                ),
          ),
        );
      },
    );

    test(
      'Nạp trang kho thành công → trả trang đã mã hoá cho cửa sổ ảnh',
      () async {
        final older = MediaGalleryItem.standalone('https://files.test/old.jpg');
        final opening = host.open(
          _requestFor(
            'https://files.test/a.jpg',
            loadPage: (_) async => MediaGalleryPage(items: [older]),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        await platform.fromViewer(MediaWindowMethod.ready);
        await opening;

        final raw = await platform.fromViewer(MediaWindowMethod.loadPage, {
          MediaWindowArg.sessionId: platform.shownSessionId,
        });

        final page = MediaWindowCodec.decodePage(raw);
        expect(page.items.single.messageId, older.messageId);
        expect(page.nextBefore, isNull);
      },
    );
  });

  group(
    'Cửa sổ ảnh theo vòng đời cửa sổ chính & phiên đăng nhập (US1, US4)',
    () {
      test('Cửa sổ chính xuống khay → cửa sổ ảnh ẩn theo', () async {
        await openFirstImage('https://files.test/a.jpg');

        await host.hideWithMainWindow();

        expect(platform.sentMethods.last, MediaWindowMethod.hide);
      });

      test(
        'Đổi tài khoản / đăng xuất → huỷ hẳn cửa sổ ảnh, thôi nhận lời gọi',
        () async {
          await openFirstImage('https://files.test/a.jpg');

          await host.dispose();

          expect(platform.sentMethods.last, MediaWindowMethod.dispose);
          expect(platform.handler, isNull);
        },
      );

      test('Host cũ bị huỷ muộn → không gỡ mất handler của host mới', () async {
        // given — host mới đã gắn handler trước khi host cũ kịp dọn
        final newHost = MediaViewerWindowHost(
          container: container,
          platform: platform,
        );
        await Future<void>.delayed(Duration.zero);

        // when
        await host.dispose();

        // then
        expect(platform.handler, isNotNull);
        await newHost.dispose();
      });
    },
  );
}
