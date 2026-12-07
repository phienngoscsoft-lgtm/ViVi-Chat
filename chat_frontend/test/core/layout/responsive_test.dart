import 'package:chat_frontend/core/layout/responsive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Dựng một widget ở độ rộng [width] và trả về context bên trong để gọi
/// các hàm responsive (chúng đọc `MediaQuery`).
Future<BuildContext> _contextAtWidth(WidgetTester tester, double width) async {
  late BuildContext captured;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: Size(width, 800)),
      child: Builder(
        builder: (context) {
          captured = context;
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return captured;
}

void main() {
  group('Máy tính (macOS/Windows/Linux) — không bao giờ thành UI điện thoại', () {
    for (final platform in [
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    ]) {
      // FR-012: kiểu tương tác không phụ thuộc độ rộng.
      testWidgets(
        '$platform ở 360px vẫn không dùng UI mobile',
        (tester) async {
          final context = await _contextAtWidth(tester, 360);
          expect(usesDesktopInteraction, isTrue);
          expect(usesMobileUi(context), isFalse);
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }

    final cases = <double, (PaneLayout, SidePanelPresentation)>{
      360: (PaneLayout.singlePane, SidePanelPresentation.drawer),
      600: (PaneLayout.singlePane, SidePanelPresentation.drawer),
      799: (PaneLayout.singlePane, SidePanelPresentation.drawer),
      800: (PaneLayout.listAndChat, SidePanelPresentation.drawer),
      1100: (PaneLayout.listAndChat, SidePanelPresentation.drawer),
      1159: (PaneLayout.listAndChat, SidePanelPresentation.drawer),
      1160: (PaneLayout.listChatAndSidePanel, SidePanelPresentation.sideBySide),
    };
    cases.forEach((width, expected) {
      // FR-001..FR-004, FR-008
      testWidgets(
        'macOS ${width.toInt()}px → ${expected.$1.name} + panel ${expected.$2.name}',
        (tester) async {
          final context = await _contextAtWidth(tester, width);
          expect(paneLayoutOf(context), expected.$1);
          expect(sidePanelPresentationOf(context), expected.$2);
          expect(sidePanelLivesInShell(context), isTrue);
        },
        variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      );
    });
  });

  group('Android/iOS — giữ nguyên luật cũ (FR-013)', () {
    final cases = <double, (bool, PaneLayout, SidePanelPresentation)>{
      400: (true, PaneLayout.mobile, SidePanelPresentation.fullscreenRoute),
      899: (true, PaneLayout.mobile, SidePanelPresentation.fullscreenRoute),
      900: (
        false,
        PaneLayout.listAndChat,
        SidePanelPresentation.fullscreenRoute,
      ),
      1023: (
        false,
        PaneLayout.listAndChat,
        SidePanelPresentation.fullscreenRoute,
      ),
      1024: (
        false,
        PaneLayout.listChatAndSidePanel,
        SidePanelPresentation.sideBySide,
      ),
    };
    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      cases.forEach((width, expected) {
        testWidgets(
          '$platform ${width.toInt()}px → mobileUi=${expected.$1}, ${expected.$2.name}',
          (tester) async {
            final context = await _contextAtWidth(tester, width);
            expect(usesMobileUi(context), expected.$1);
            expect(paneLayoutOf(context), expected.$2);
            expect(sidePanelPresentationOf(context), expected.$3);
          },
          variant: TargetPlatformVariant.only(platform),
        );
      });
    }
  });
}
