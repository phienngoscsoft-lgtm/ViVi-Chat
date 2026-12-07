import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_frontend/features/chat/widgets/message_context_menu.dart';

/// Hình học menu ngữ cảnh tin nhắn bản desktop.
///
/// Hợp đồng: **đúng một góc của menu nằm tại điểm con trỏ vừa click**, còn là
/// góc nào thì tuỳ chỗ trống quanh điểm đó — giống menu chuột phải của trình
/// duyệt / Zalo PC.
void main() {
  const overlaySize = Size(1280, 720);
  const menuWidth = MessageMenuLayout.menuWidth;

  // Menu 8 mục + 3 kẻ chia nhóm — cấu hình thường gặp (tin của người khác,
  // chưa thu hồi).
  const typicalMenuHeight = 390.0;

  group('Mở xuống dưới', () {
    test('Con trỏ ở nửa trên màn → mép trên menu nằm đúng tại con trỏ', () {
      // given — click giữa màn, còn thừa nhiều chỗ phía dưới
      const cursor = Offset(400, 160);

      // when
      final layout = MessageMenuLayout.resolve(
        overlaySize: overlaySize,
        anchorPoint: cursor,
        menuHeight: typicalMenuHeight,
        isMe: false,
      );

      // then — góc trên-trái menu trùng con trỏ
      expect(layout.opensDownward, isTrue);
      expect(layout.top, cursor.dy);
      expect(layout.left, cursor.dx);
      expect(layout.bottom, isNull);
    });
  });

  group('Lật lên trên', () {
    // Click sát đáy màn → không đủ chỗ phía dưới, buộc phải lật lên.
    const cursorNearBottom = Offset(400, 660);

    test('Mép dưới menu nằm đúng tại con trỏ', () {
      final layout = MessageMenuLayout.resolve(
        overlaySize: overlaySize,
        anchorPoint: cursorNearBottom,
        menuHeight: typicalMenuHeight,
        isMe: false,
      );

      expect(layout.opensDownward, isFalse);
      expect(layout.top, isNull);
      // `bottom` là khoảng cách từ đáy viewport → đáy menu. Quy về toạ độ y:
      final menuBottomY = overlaySize.height - layout.bottom!;
      expect(
        menuBottomY,
        cursorNearBottom.dy,
        reason: 'Góc dưới menu phải trùng đúng vị trí con trỏ',
      );
    });

    test('REGRESSION — vị trí menu không phụ thuộc chiều cao menu '
        '(chiều cao khác nhau vẫn dính đúng con trỏ)', () {
      // given — hai menu cao chênh nhau 64px
      final shortMenu = MessageMenuLayout.resolve(
        overlaySize: overlaySize,
        anchorPoint: cursorNearBottom,
        menuHeight: typicalMenuHeight,
        isMe: false,
      );
      final tallMenu = MessageMenuLayout.resolve(
        overlaySize: overlaySize,
        anchorPoint: cursorNearBottom,
        menuHeight: typicalMenuHeight + 64,
        isMe: false,
      );

      // then — cùng một mép dưới, không menu nào bị đẩy xa con trỏ
      expect(shortMenu.opensDownward, isFalse);
      expect(tallMenu.opensDownward, isFalse);
      expect(tallMenu.bottom, shortMenu.bottom);
    });
  });

  group('Chật chỗ', () {
    test(
      'Không đủ chỗ cả hai phía → chọn phía rộng hơn và giới hạn maxHeight',
      () {
        // given — viewport thấp, click ở giữa: trên 240px, dưới ~112px
        const shortOverlay = Size(1280, 360);
        const cursor = Offset(400, 248);

        final layout = MessageMenuLayout.resolve(
          overlaySize: shortOverlay,
          anchorPoint: cursor,
          menuHeight: typicalMenuHeight,
          isMe: false,
        );

        // then — lật lên (phía trên rộng hơn) và cuộn trong phần chỗ có được
        expect(layout.opensDownward, isFalse);
        expect(layout.maxHeight, lessThan(typicalMenuHeight));
        expect(
          layout.maxHeight,
          greaterThanOrEqualTo(MessageMenuLayout.minMenuHeight),
        );
      },
    );
  });

  group('Đo chiều cao menu', () {
    test('Kẻ chia nhóm có indent vẫn được tính là kẻ, không phải item', () {
      // given — 2 hành động + 1 kẻ chia nhóm (kẻ thụt hai bên như trong menu)
      final withDivider = measureMessageMenuHeight(const [
        SizedBox(),
        Divider(indent: 14, endIndent: 14),
        SizedBox(),
      ]);
      final withoutDivider = measureMessageMenuHeight(const [
        SizedBox(),
        SizedBox(),
      ]);

      // then — kẻ chỉ cộng thêm chiều cao của kẻ, thấp hơn hẳn một item
      final dividerCost = withDivider - withoutDivider;
      expect(
        dividerCost,
        lessThan(20),
        reason: 'Kẻ chia nhóm bị đếm nhầm thành item → menu lật sai vị trí',
      );
      expect(dividerCost, greaterThan(0));
    });
  });

  group('Hướng bung ngang', () {
    test('Tin của người khác → menu bung sang phải con trỏ', () {
      const cursor = Offset(300, 160);

      final layout = MessageMenuLayout.resolve(
        overlaySize: overlaySize,
        anchorPoint: cursor,
        menuHeight: typicalMenuHeight,
        isMe: false,
      );

      expect(layout.opensRightward, isTrue);
      expect(layout.left, cursor.dx);
    });

    test('Tin của mình → menu bung sang trái con trỏ', () {
      const cursor = Offset(1000, 160);

      final layout = MessageMenuLayout.resolve(
        overlaySize: overlaySize,
        anchorPoint: cursor,
        menuHeight: typicalMenuHeight,
        isMe: true,
      );

      expect(layout.opensRightward, isFalse);
      expect(
        layout.left + menuWidth,
        cursor.dx,
        reason: 'Góc phải menu phải trùng con trỏ',
      );
    });

    test('Tin của mình nhưng click sát mép trái → lật sang phải', () {
      // given — bên trái con trỏ chỉ còn 40px, không chứa nổi menu
      const cursor = Offset(40, 160);

      final layout = MessageMenuLayout.resolve(
        overlaySize: overlaySize,
        anchorPoint: cursor,
        menuHeight: typicalMenuHeight,
        isMe: true,
      );

      expect(layout.opensRightward, isTrue);
      expect(layout.left, cursor.dx);
    });

    test('Click sát mép phải → menu clamp trong viewport', () {
      const cursor = Offset(1270, 160);

      final layout = MessageMenuLayout.resolve(
        overlaySize: overlaySize,
        anchorPoint: cursor,
        menuHeight: typicalMenuHeight,
        isMe: false,
      );

      expect(
        layout.left + menuWidth,
        lessThanOrEqualTo(overlaySize.width - MessageMenuLayout.edgePadding),
      );
    });
  });
}
