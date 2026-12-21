import 'package:chat_frontend/core/theme/app_icons.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Dải thumbnail bên phải trình xem ảnh: ảnh đang xem hiện rõ, các ảnh khác
/// bị làm mờ để người dùng nhận ra ngay mình đang ở ảnh nào.
void main() {
  /// Kích thước bộ đệm của thumbnail sidebar — phân biệt với ảnh lớn ở giữa.
  const sidebarThumbCacheSize = 120;
  const fullOpacity = 1.0;

  MediaGalleryItem itemOf(String id, DateTime ts) => MediaGalleryItem(
    messageId: id,
    senderId: id,
    senderName: id,
    attachment: Attachment(
      url: 'https://cdn.test/$id.png',
      mime: 'image/png',
      size: 1024,
    ),
    ts: ts,
  );

  final newest = itemOf('m2', DateTime(2026, 8, 9, 21, 30));
  final older = itemOf('m1', DateTime(2026, 8, 8, 10, 15));

  /// Độ mờ đang áp lên thumbnail sidebar của [item].
  double sidebarThumbOpacityOf(WidgetTester tester, MediaGalleryItem item) {
    final thumbImage = find.byWidgetPredicate(
      (widget) =>
          widget is CachedNetworkImage &&
          widget.imageUrl == item.attachment.url &&
          widget.memCacheWidth == sidebarThumbCacheSize,
    );
    final opacity = find.ancestor(
      of: thumbImage,
      matching: find.byType(AnimatedOpacity),
    );
    return tester.widget<AnimatedOpacity>(opacity).opacity;
  }

  /// Mở gallery trên màn hình rộng (sidebar chỉ hiện ở layout rộng).
  Future<void> openGallery(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('vi'),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => MediaViewer.openGallery(
                  context,
                  items: [newest, older],
                  initialIndex: 0,
                  headerTitle: 'Công ty ABC',
                ),
                child: const Text('mở ảnh'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('mở ảnh'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // Kiểu Viber: dải ảnh nhỏ mặc định đóng — mở bằng nút trên thanh đầu.
    await tester.tap(find.byTooltip('Hiện danh sách ảnh'));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('Ảnh đang xem hiện rõ, các ảnh khác trong sidebar bị làm mờ', (
    tester,
  ) async {
    await openGallery(tester);

    expect(sidebarThumbOpacityOf(tester, newest), fullOpacity);
    expect(
      sidebarThumbOpacityOf(tester, older),
      lessThan(fullOpacity),
      reason: 'Ảnh không đang xem phải bị làm mờ',
    );
  });

  testWidgets('Chuyển sang ảnh khác → độ mờ đổi theo ảnh đang xem', (
    tester,
  ) async {
    // given
    await openGallery(tester);

    // when — lùi về ảnh cũ hơn (mũi tên trái)
    await tester.tap(find.byIcon(AppIcons.previous));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // then
    expect(sidebarThumbOpacityOf(tester, older), fullOpacity);
    expect(
      sidebarThumbOpacityOf(tester, newest),
      lessThan(fullOpacity),
      reason: 'Ảnh vừa rời khỏi phải bị làm mờ',
    );
  });
}
