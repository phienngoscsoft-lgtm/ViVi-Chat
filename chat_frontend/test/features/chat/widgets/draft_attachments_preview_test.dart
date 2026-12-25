import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/core/theme/app_icons.dart';
import 'package:chat_frontend/features/chat/text/rich_composer/composer_format_state.dart';
import 'package:chat_frontend/features/chat/widgets/composer_draft.dart';
import 'package:chat_frontend/features/chat/widgets/draft_attachments_preview.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer.dart';
import 'package:chat_frontend/features/chat/widgets/message_composer.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:chat_frontend/services/clipboard_service.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Khung ảnh chờ gửi trong ô soạn, kiểu Zalo PC: đếm số ảnh, xoá tất cả, ô "+"
/// để chọn thêm ảnh gửi cùng lượt.
void main() {
  /// Ảnh PNG 1×1 thật để `Image.memory` giải mã được.
  final onePixelPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  );

  ClipboardFile image(String name) =>
      ClipboardFile(bytes: onePixelPng, name: name, mimeType: 'image/png');
  final document = ClipboardFile(
    bytes: onePixelPng,
    name: 'bao-gia.pdf',
    mimeType: 'application/pdf',
  );
  List<ClipboardFile> images(int count) => [
    for (int i = 0; i < count; i++) image('anh_$i.png'),
  ];

  final addTile = find.byIcon(Icons.add);
  const overLimitMessage = 'Chỉ được chọn tối đa 10 ảnh/file';

  /// Chờ toast tự tắt để không còn timer treo khi test kết thúc.
  const toastLifetime = Duration(seconds: 3);

  /// Dựng ô soạn với sẵn [draftFiles] trong khung chờ gửi.
  Future<void> pumpComposer(
    WidgetTester tester, {
    required List<ClipboardFile> draftFiles,
    Stream<ClipboardFile> Function(int limit)? onPickDraftImages,
    VoidCallback? onPickImages,
    void Function(List<ClipboardFile> files)? onSendFiles,
    double width = 1200,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final draftStore = ComposerDraftStore()
      ..save(
        'u_an',
        ComposerDraft(
          text: '',
          files: draftFiles,
          mentions: const [],
          format: ComposerFormatState.empty,
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MessageComposer(
                draftStore: draftStore,
                draftKey: 'u_an',
                enabled: true,
                onSend: (_, [files = const [], _ = const [], _ = false, _]) =>
                    Future.sync(() => onSendFiles?.call(files)),
                onPickDraftImages: onPickDraftImages,
                onPickImages: onPickImages,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  List<ClipboardFile> filesInTray(WidgetTester tester) => tester
      .widget<DraftAttachmentsPreview>(find.byType(DraftAttachmentsPreview))
      .files;

  group('Dòng đầu khung', () {
    testWidgets('Toàn ảnh → đếm theo ảnh', (tester) async {
      await pumpComposer(tester, draftFiles: images(3));

      expect(find.text('3 ảnh'), findsOneWidget);
    });

    testWidgets('Có lẫn tệp khác → đếm theo tệp', (tester) async {
      await pumpComposer(tester, draftFiles: [image('anh.png'), document]);

      expect(find.text('2 tệp'), findsOneWidget);
    });

    testWidgets('Bấm "Xoá tất cả" → khung biến mất', (tester) async {
      await pumpComposer(tester, draftFiles: images(3));

      await tester.tap(find.text('Xoá tất cả'));
      await tester.pump();

      expect(find.byType(DraftAttachmentsPreview), findsNothing);
    });

    testWidgets('Rê chuột vào "Xoá tất cả" → chữ đổi xanh, rời ra lại xám', (
      tester,
    ) async {
      await pumpComposer(tester, draftFiles: images(1));
      final removeAll = find.text('Xoá tất cả');
      Color? textColor() =>
          DefaultTextStyle.of(tester.element(removeAll)).style.color;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      expect(textColor(), AppColors.textSecondary);

      await mouse.moveTo(tester.getCenter(removeAll));
      await tester.pumpAndSettle();
      expect(textColor(), AppColors.brandBlue);

      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(textColor(), AppColors.textSecondary);
    });
  });

  group('Bấm vào ảnh trong khung → mở trình xem ảnh', () {
    MediaViewer viewer(WidgetTester tester) =>
        tester.widget<MediaViewer>(find.byType(MediaViewer));

    Future<void> tapThumbnail(WidgetTester tester, int index) async {
      await tester.tap(
        find
            .descendant(
              of: find.byType(DraftAttachmentsPreview),
              matching: find.byType(Image),
            )
            .at(index),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Mở đúng ảnh vừa bấm, mũi tên phải sang ảnh kế bên phải', (
      tester,
    ) async {
      await pumpComposer(tester, draftFiles: images(3));

      await tapThumbnail(tester, 1);
      expect(viewer(tester).items, hasLength(3));
      expect(
        viewer(tester).items[viewer(tester).initialIndex].messageId,
        'draft-1',
      );

      await tester.tap(find.byIcon(AppIcons.next));
      await tester.pumpAndSettle();
      final page = tester.widget<PageView>(find.byType(PageView)).controller!;
      expect(viewer(tester).items[page.page!.round()].messageId, 'draft-2');
    });

    testWidgets('Khung lẫn tệp khác → chỉ lướt qua các ảnh', (tester) async {
      await pumpComposer(
        tester,
        draftFiles: [document, image('a.png'), document, image('b.png')],
      );

      await tapThumbnail(tester, 0);

      expect(viewer(tester).items.map((item) => item.messageId), [
        'draft-3',
        'draft-1',
      ]);
      expect(viewer(tester).initialIndex, 1);
    });

    testWidgets('Bấm vào tệp không phải ảnh → không mở gì', (tester) async {
      await pumpComposer(tester, draftFiles: [document]);

      await tester.tap(find.byIcon(Icons.insert_drive_file));
      await tester.pumpAndSettle();

      expect(find.byType(MediaViewer), findsNothing);
    });

    testWidgets('Ảnh chưa gửi → không có nút tải về / copy, không có menu', (
      tester,
    ) async {
      await pumpComposer(tester, draftFiles: images(1));
      await tapThumbnail(tester, 0);

      await tester.tap(find.byType(PageView), buttons: kSecondaryButton);
      await tester.pumpAndSettle();

      expect(find.byIcon(AppIcons.download), findsNothing);
      expect(find.byIcon(AppIcons.copy), findsNothing);
      expect(find.text('Lưu về máy'), findsNothing);
      expect(find.byType(MediaViewer), findsOneWidget);
    });

    testWidgets('Đóng trình xem → ảnh vẫn còn trong khung', (tester) async {
      await pumpComposer(tester, draftFiles: images(2));
      await tapThumbnail(tester, 0);

      await tester.tap(
        find.descendant(
          of: find.byType(MediaViewer),
          matching: find.text('Đóng'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MediaViewer), findsNothing);
      expect(filesInTray(tester), hasLength(2));
    });
  });

  testWidgets('Bấm nút xoá ở góc ảnh → chỉ ảnh đó bị bỏ', (tester) async {
    await pumpComposer(tester, draftFiles: images(3));

    await tester.tap(find.byIcon(Icons.close).at(1));
    await tester.pump();

    expect(filesInTray(tester).map((file) => file.name), [
      'anh_0.png',
      'anh_2.png',
    ]);
  });

  group('Ô "+" thêm ảnh', () {
    testWidgets('Chọn thêm 2 ảnh → nối sau ảnh cũ và gửi cùng một lượt', (
      tester,
    ) async {
      List<ClipboardFile>? sentFiles;
      await pumpComposer(
        tester,
        draftFiles: images(1),
        onPickDraftImages: (_) =>
            Stream.fromIterable([image('them_1.png'), image('them_2.png')]),
        onSendFiles: (files) => sentFiles = files,
      );

      await tester.tap(addTile);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(AppIcons.send));
      await tester.pump();

      expect(sentFiles!.map((file) => file.name), [
        'anh_0.png',
        'them_1.png',
        'them_2.png',
      ]);
    });

    testWidgets('Đang có 7 mục → chỉ xin thêm tối đa 3 ảnh', (tester) async {
      int? requestedLimit;
      await pumpComposer(
        tester,
        draftFiles: images(7),
        onPickDraftImages: (limit) {
          requestedLimit = limit;
          return const Stream.empty();
        },
      );

      await tester.tap(addTile);
      await tester.pump();

      expect(requestedLimit, 3);
    });

    testWidgets('Chọn nhiều hơn số chỗ còn lại → lấy đủ 10, báo quá giới hạn', (
      tester,
    ) async {
      await pumpComposer(
        tester,
        draftFiles: images(6),
        onPickDraftImages: (_) => Stream.fromIterable([
          for (int i = 1; i <= 6; i++) image('them_$i.png'),
        ]),
      );

      await tester.tap(addTile);
      await tester.pump();

      expect(find.text(overLimitMessage), findsOneWidget);
      expect(filesInTray(tester), hasLength(10));
      expect(filesInTray(tester).last.name, 'them_4.png');
      await tester.pumpAndSettle(toastLifetime);
    });

    testWidgets('Ảnh thừa → dừng ngay, không nén tiếp các ảnh còn lại', (
      tester,
    ) async {
      int preparedCount = 0;
      Stream<ClipboardFile> prepareSixImages() async* {
        for (int i = 1; i <= 6; i++) {
          preparedCount++;
          yield image('them_$i.png');
        }
      }

      await pumpComposer(
        tester,
        draftFiles: images(9),
        onPickDraftImages: (_) => prepareSixImages(),
      );

      await tester.tap(addTile);
      await tester.pump();

      expect(preparedCount, 2, reason: '1 ảnh vừa chỗ + 1 ảnh phát hiện thừa');
      await tester.pumpAndSettle(toastLifetime);
    });

    testWidgets('Chọn vừa đủ 10 → không báo gì', (tester) async {
      await pumpComposer(
        tester,
        draftFiles: images(6),
        onPickDraftImages: (_) => Stream.fromIterable(images(4)),
      );

      await tester.tap(addTile);
      await tester.pump();

      expect(filesInTray(tester), hasLength(10));
      expect(find.text(overLimitMessage), findsNothing);
    });

    testWidgets('Đã đủ 10 mục → ẩn ô "+"', (tester) async {
      await pumpComposer(
        tester,
        draftFiles: images(10),
        onPickDraftImages: (_) => const Stream.empty(),
      );

      expect(addTile, findsNothing);
    });

    testWidgets('Ảnh nén xong khi khung soạn đã đóng → bỏ qua, không lỗi', (
      tester,
    ) async {
      final preparedImages = StreamController<ClipboardFile>();
      addTearDown(preparedImages.close);
      await pumpComposer(
        tester,
        draftFiles: images(1),
        onPickDraftImages: (_) => preparedImages.stream,
      );
      await tester.tap(addTile);
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
      preparedImages.add(image('toi_muon.png'));
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Bấm nút Ảnh/Video → gửi thẳng như Zalo, không qua khung chờ', (
    tester,
  ) async {
    var hasOpenedDirectSend = false;
    await pumpComposer(
      tester,
      draftFiles: const [],
      onPickImages: () => hasOpenedDirectSend = true,
      onPickDraftImages: (_) => Stream.fromIterable(images(2)),
    );

    await tester.tap(find.byIcon(AppIcons.image));
    await tester.pumpAndSettle();

    expect(hasOpenedDirectSend, isTrue);
    expect(find.byType(DraftAttachmentsPreview), findsNothing);
  });

  testWidgets('Màn điện thoại, nhiều ảnh → cuộn ngang, không tràn khung', (
    tester,
  ) async {
    await pumpComposer(
      tester,
      draftFiles: images(9),
      onPickDraftImages: (_) => const Stream.empty(),
      width: 360,
    );
    expect(tester.takeException(), isNull);

    await tester.drag(
      find.byType(DraftAttachmentsPreview),
      const Offset(-1000, 0),
    );
    await tester.pumpAndSettle();

    expect(tester.getRect(addTile).right, lessThan(360));
  });
}
