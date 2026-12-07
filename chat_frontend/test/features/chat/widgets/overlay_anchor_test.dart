import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/chat/widgets/overlay_anchor.dart';

/// `finiteGlobalRectOf` là chốt chặn cuối trước khi toạ độ đo được đi vào
/// `Positioned` của overlay hover. Một cạnh NaN lọt qua đây sẽ thành offset NaN
/// trong cây render → paint ném, rồi hit test ném assert `box.dart` và làm chết
/// chuột ở bản debug.
void main() {
  const anchorKey = Key('anchor');

  testWidgets('Widget đã layout bình thường → trả rect toàn cục đúng vị trí', (
    tester,
  ) async {
    // given — ô 40×20 đặt cách góc trái-trên màn hình 30px theo cả hai chiều
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            Positioned(
              left: 30,
              top: 30,
              child: SizedBox(key: anchorKey, width: 40, height: 20),
            ),
          ],
        ),
      ),
    );

    // when
    final rect = finiteGlobalRectOf(tester.renderObject(find.byKey(anchorKey)));

    // then
    expect(rect, const Rect.fromLTWH(30, 30, 40, 20));
  });

  testWidgets('Tổ tiên có transform suy biến (NaN) → trả null', (tester) async {
    // given — Matrix4.zero() có w = 0 nên localToGlobal chia 0/0 → NaN
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Transform(
          transform: Matrix4.zero(),
          child: const SizedBox(key: anchorKey, width: 40, height: 20),
        ),
      ),
    );

    // when
    final rect = finiteGlobalRectOf(tester.renderObject(find.byKey(anchorKey)));

    // then — thà mất một frame overlay còn hơn đẩy NaN vào cây render
    expect(rect, isNull);
  });

  test('RenderObject null (widget đã rời cây) → trả null', () {
    expect(finiteGlobalRectOf(null), isNull);
  });

  group('HitTestSafeOverlayRoot', () {
    // Entry chèn vào Overlay thỉnh thoảng không được theater layout; khi đó hit
    // test của MouseTracker gặp box không có size → bản debug ném assert NGAY
    // trong pha device-update (chết chuột), bản release nổ null-check `_size!`.
    testWidgets('Gốc lớp phủ chưa layout → hit test trả false, KHÔNG ném', (
      tester,
    ) async {
      // given — một render object của lớp bọc, chưa hề đi qua layout
      late BuildContext context;
      await tester.pumpWidget(
        Builder(
          builder: (ctx) {
            context = ctx;
            return const SizedBox.shrink();
          },
        ),
      );
      final root =
          const HitTestSafeOverlayRoot(
                child: SizedBox.shrink(),
              ).createRenderObject(context)
              as RenderBox;

      // when / then
      expect(root.hasSize, isFalse, reason: 'chưa layout thì chưa có size');
      expect(
        root.hitTest(BoxHitTestResult(), position: Offset.zero),
        isFalse,
        reason: 'phải coi như không trúng thay vì ném assert',
      );
    });
  });
}
