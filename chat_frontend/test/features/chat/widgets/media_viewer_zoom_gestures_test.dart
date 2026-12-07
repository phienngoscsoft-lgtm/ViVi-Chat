import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/state/chat_interactions_state.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer_actions.dart';
import 'package:chat_frontend/features/chat/widgets/reaction_users_sheet.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

/// Cử chỉ trên trình xem ảnh mobile. Khách báo (11/2026): chụm 2 ngón hay bị
/// hiểu thành lướt ảnh, và ảnh đã phóng to thì không kéo xem được.
///
/// Ngưỡng chạm 8px mô phỏng Android (ViewConfiguration ~8dp) — chính ngưỡng
/// nhỏ này làm cú kéo lướt ảnh thắng cú chụm zoom.
const _androidTouchSlop = 8.0;

class _ViewOnlyActions extends ChangeNotifier implements MediaViewerActions {
  @override
  MediaViewerCapabilities get capabilities => MediaViewerCapabilities.viewOnly;

  @override
  Listenable get reactionsChanged => this;

  @override
  ChatInteractionsState get reactionState => const ChatInteractionsState();

  @override
  Stream<String> get removedMessageIds => const Stream.empty();

  @override
  List<ReactionUser> reactionUsersOf(String messageId) => const [];

  @override
  Future<void> toggleReaction(String messageId, String emoji) async {}

  @override
  Future<void> deleteForMe(String messageId) async {}

  @override
  Future<void> recall(String messageId) async {}

  @override
  Future<void> copyImage(BuildContext context, Attachment attachment) async {}

  @override
  void share(MediaGalleryItem item) {}

  @override
  void viewOriginalMessage(String messageId) {}

  @override
  Future<MediaGalleryPage> loadPage(DateTime? before) async =>
      const MediaGalleryPage(items: []);
}

MediaGalleryItem _photo(String id) => MediaGalleryItem(
  messageId: id,
  senderId: 'alice',
  senderName: 'Alice',
  attachment: Attachment(
    url: 'https://cdn.test/$id.png',
    mime: 'image/png',
    size: 1,
  ),
  ts: DateTime(2026, 11, 20),
);

void main() {
  late int closeCount;

  setUp(() => closeCount = 0);

  Future<void> pumpPhoneViewer(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('vi'),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              gestureSettings: const DeviceGestureSettings(
                touchSlop: _androidTouchSlop,
              ),
            ),
            child: MediaViewer(
              items: [_photo('m1'), _photo('m2')],
              initialIndex: 0,
              actions: _ViewOnlyActions(),
              presentation: MediaViewerPresentation.overlay,
              onClose: () => closeCount++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  double currentPage(WidgetTester tester) =>
      tester.widget<PageView>(find.byType(PageView)).controller!.page!;

  TransformationController visibleImageTransform(WidgetTester tester) => tester
      .widget<InteractiveViewer>(find.byType(InteractiveViewer))
      .transformationController!;

  Offset stageCenter(WidgetTester tester) =>
      tester.getCenter(find.byType(PageView));

  /// Ảnh đang tải (vòng xoay) nên không chờ "settle" được — đợi quá thời gian
  /// hoạt ảnh lướt trang / kéo-để-đóng là đủ. Khung đầu chỉ khởi động ticker,
  /// khung sau mới cho hoạt ảnh chạy tới đích.
  Future<void> waitForAnimations(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  /// Kéo 1 ngón theo từng bước 4px như ngón tay thật — recognizer kéo vượt
  /// ngưỡng 8px trước recognizer zoom (ngưỡng pan 16px), đúng thế trận gây lỗi.
  Future<void> dragLikeFinger(WidgetTester tester, Offset by) async {
    const stepLength = 4.0;
    final steps = (by.distance / stepLength).ceil();
    final finger = await tester.startGesture(stageCenter(tester));
    for (var step = 0; step < steps; step++) {
      await finger.moveBy(by / steps.toDouble());
      await tester.pump(const Duration(milliseconds: 8));
    }
    await finger.up();
    await waitForAnimations(tester);
  }

  /// Ngón cái đứng yên, ngón trỏ kéo ra xa — kiểu chụm phổ biến nhất trên
  /// điện thoại, và cũng là kiểu dễ bị hiểu nhầm thành lướt ngang nhất.
  Future<void> pinchOutWithIndexFinger(WidgetTester tester) async {
    final center = stageCenter(tester);
    final thumb = await tester.startGesture(center - const Offset(30, 0));
    final indexFinger = await tester.startGesture(center + const Offset(30, 0));
    for (var step = 0; step < 12; step++) {
      await indexFinger.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await indexFinger.up();
    await thumb.up();
    await waitForAnimations(tester);
  }

  void zoomVisibleImage(WidgetTester tester, double scale) {
    visibleImageTransform(tester).value = Matrix4.diagonal3Values(
      scale,
      scale,
      1,
    );
  }

  group('Ảnh ở cỡ gốc', () {
    testWidgets('Chụm 2 ngón → ảnh phóng to, KHÔNG lướt sang ảnh khác', (
      tester,
    ) async {
      await pumpPhoneViewer(tester);
      final transform = visibleImageTransform(tester);

      await pinchOutWithIndexFinger(tester);

      expect(currentPage(tester), 0, reason: 'chụm không được tính là lướt');
      expect(transform.value.getMaxScaleOnAxis(), greaterThan(1.5));
    });

    testWidgets('Kéo ngang 1 ngón → lướt sang ảnh kế', (tester) async {
      await pumpPhoneViewer(tester);

      await dragLikeFinger(tester, const Offset(-250, 0));

      expect(currentPage(tester), closeTo(1, 0.05));
    });

    testWidgets(
      'Lướt nhanh (sự kiện đầu đã đi 20px, vượt cả ngưỡng zoom) → vẫn sang ảnh kế',
      (tester) async {
        await pumpPhoneViewer(tester);

        await tester.dragFrom(stageCenter(tester), const Offset(-250, 0));
        await waitForAnimations(tester);

        expect(currentPage(tester), closeTo(1, 0.05));
      },
    );

    testWidgets('Kéo dọc 1 ngón → đóng trình xem như cũ', (tester) async {
      await pumpPhoneViewer(tester);

      await dragLikeFinger(tester, const Offset(0, 300));

      expect(closeCount, 1);
    });
  });

  group('Ảnh đang phóng to', () {
    testWidgets('Kéo ngang → di chuyển trong ảnh, KHÔNG lướt sang ảnh khác', (
      tester,
    ) async {
      await pumpPhoneViewer(tester);
      zoomVisibleImage(tester, 3);
      final transform = visibleImageTransform(tester);
      await tester.pump();

      await dragLikeFinger(tester, const Offset(-150, 0));

      expect(currentPage(tester), 0);
      expect(
        transform.value.getTranslation().x,
        lessThan(-50),
        reason: 'ảnh phải trôi theo ngón tay sang trái',
      );
    });

    testWidgets('Kéo dọc → di chuyển trong ảnh, KHÔNG đóng trình xem', (
      tester,
    ) async {
      await pumpPhoneViewer(tester);
      zoomVisibleImage(tester, 3);
      final transform = visibleImageTransform(tester);
      await tester.pump();

      await dragLikeFinger(tester, const Offset(0, -150));

      expect(closeCount, 0);
      expect(
        transform.value.getTranslation().y,
        lessThan(-50),
        reason: 'ảnh phải trôi theo ngón tay lên trên',
      );
    });

    testWidgets('Thu về cỡ gốc → kéo ngang lại lướt được sang ảnh kế', (
      tester,
    ) async {
      await pumpPhoneViewer(tester);
      zoomVisibleImage(tester, 3);
      await tester.pump();
      zoomVisibleImage(tester, 1);
      await tester.pump();

      await dragLikeFinger(tester, const Offset(-250, 0));

      expect(currentPage(tester), closeTo(1, 0.05));
    });
  });
}
