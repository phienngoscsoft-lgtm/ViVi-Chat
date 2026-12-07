import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/data/models/shared_item.dart';
import 'package:chat_frontend/features/chat/info/media_item_viewer.dart';
import 'package:chat_frontend/features/chat/widgets/media_viewer.dart';
import 'package:chat_frontend/l10n/app_localizations.dart';

MediaItem _image(String id, {int daysAgo = 0}) => MediaItem(
  messageId: id,
  senderId: 'u1',
  contentType: 'image',
  url: 'https://example.test/$id.jpg',
  mime: 'image/jpeg',
  createdAt: DateTime(2026, 7, 20).subtract(Duration(days: daysAgo)),
);

MediaItem _video(String id) => MediaItem(
  messageId: id,
  senderId: 'u1',
  contentType: 'video',
  url: 'https://example.test/$id.mp4',
  mime: 'video/mp4',
  createdAt: DateTime(2026, 7, 20),
);

/// Đếm số route được push để verify helper có mở viewer hay không —
/// rẻ hơn là dựng hẳn viewer (cần network/plugin video).
class _RouteCounter extends NavigatorObserver {
  int pushed = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed++;
  }
}

void main() {
  group(
    'openMediaItemViewer — mở xem ảnh/video từ panel Thông tin hội thoại',
    () {
      testWidgets('Tap ảnh có trong danh sách → mở gallery MediaViewer, '
          'initialIndex trỏ đúng ảnh được tap', (tester) async {
        // given — 3 ảnh, tap ảnh cũ nhất (đứng cuối khi sort giảm dần)
        final items = [
          _image('m1'),
          _image('m2', daysAgo: 1),
          _image('m3', daysAgo: 2),
        ];
        late BuildContext ctx;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('vi'),
              home: Builder(
                builder: (context) {
                  ctx = context;
                  return const SizedBox();
                },
              ),
            ),
          ),
        );

        // when
        openMediaItemViewer(ctx, items: items, tapped: items[2]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        // then
        final viewer = tester.widget<MediaViewer>(find.byType(MediaViewer));
        expect(viewer.items.map((e) => e.messageId), ['m1', 'm2', 'm3']);
        expect(viewer.initialIndex, 2);
      });

      testWidgets('Danh sách lẫn video → gallery chỉ gồm ảnh', (tester) async {
        final items = [_image('m1'), _video('v1'), _image('m2', daysAgo: 1)];
        late BuildContext ctx;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('vi'),
              home: Builder(
                builder: (context) {
                  ctx = context;
                  return const SizedBox();
                },
              ),
            ),
          ),
        );

        openMediaItemViewer(ctx, items: items, tapped: items[0]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        final viewer = tester.widget<MediaViewer>(find.byType(MediaViewer));
        expect(viewer.items.map((e) => e.messageId), ['m1', 'm2']);
      });

      testWidgets(
        'Tap video → mở viewer video (push route), không mở gallery ảnh',
        (tester) async {
          final observer = _RouteCounter();
          final video = _video('v1');
          late BuildContext ctx;
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                locale: const Locale('vi'),
                navigatorObservers: [observer],
                home: Builder(
                  builder: (context) {
                    ctx = context;
                    return const SizedBox();
                  },
                ),
              ),
            ),
          );
          final pushedBefore = observer.pushed;

          openMediaItemViewer(ctx, items: [video], tapped: video);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));

          expect(observer.pushed, pushedBefore + 1);
          expect(find.byType(MediaViewer), findsNothing);
        },
      );

      testWidgets('Ảnh được tap không nằm trong danh sách → không mở gì', (
        tester,
      ) async {
        final observer = _RouteCounter();
        late BuildContext ctx;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('vi'),
              navigatorObservers: [observer],
              home: Builder(
                builder: (context) {
                  ctx = context;
                  return const SizedBox();
                },
              ),
            ),
          ),
        );
        final pushedBefore = observer.pushed;

        openMediaItemViewer(
          ctx,
          items: [_image('m1')],
          tapped: _image('other'),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(observer.pushed, pushedBefore);
      });
    },
  );
}
