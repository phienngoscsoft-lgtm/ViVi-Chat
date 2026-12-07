import 'package:chat_frontend/core/theme/app_colors.dart';
import 'package:chat_frontend/core/theme/formatted_text_palette.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/features/chat/text/formatted_text_spans.dart';
import 'package:chat_frontend/features/chat/widgets/formatted_message_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _base = TextStyle(fontSize: 14, color: Color(0xFF000000));

/// (chữ, style) của từng TextSpan lá trong một dòng.
List<(String, TextStyle?)> leaves(List<InlineSpan> spans) => [
  for (final span in spans)
    if (span is TextSpan && span.text != null) (span.text!, span.style),
];

String plainOf(List<InlineSpan> spans) =>
    leaves(spans).map((leaf) => leaf.$1).join();

void main() {
  group('buildFormattedLines — kiểu chữ theo vị trí', () {
    test('đậm + gạch chân + màu + cỡ áp đúng đoạn, phần còn lại giữ nền', () {
      const format = MessageTextFormat(
        spans: [
          TextSpanFormat(
            0,
            4,
            InlineStyle(
              bold: true,
              underline: true,
              color: TextColorToken.red,
              size: TextSizeLevel.large,
            ),
          ),
        ],
      );

      final line = buildFormattedLines('Họp gấp', format, base: _base).single;
      final parts = leaves(line.spans);

      expect(parts.map((part) => part.$1), ['Họp ', 'gấp']);
      final styled = parts.first.$2!;
      expect(styled.fontWeight, FontWeight.bold);
      expect(styled.decoration, TextDecoration.underline);
      expect(styled.color, FormattedTextPalette.colorOf(TextColorToken.red));
      expect(styled.fontSize, closeTo(14 * 1.24, 0.001));
      expect(parts.last.$2, _base);
    });

    test('tin có format KHÔNG áp luật cặp dấu: *abc* giữ nguyên dấu', () {
      // FR-022
      final line = buildFormattedLines(
        'Gõ *abc* nhé',
        const MessageTextFormat(),
        base: _base,
      ).single;

      expect(plainOf(line.spans), 'Gõ *abc* nhé');
      expect(
        leaves(line.spans).every((leaf) => leaf.$2?.fontWeight == null),
        isTrue,
      );
    });

    test('ranh giới đoạn cắt giữa mention được nới ra trọn mention', () {
      final members = [
        RoomMember(
          userId: 'u1',
          username: 'lan',
          displayName: 'Lan',
          avatar: null,
          role: 'member',
          joinedAt: DateTime(2026),
        ),
      ];
      // "<@u1>" ở vị trí 3..8; đoạn đậm kết thúc ở giữa (6).
      const format = MessageTextFormat(
        spans: [TextSpanFormat(0, 6, InlineStyle(bold: true))],
      );

      final line = buildFormattedLines(
        'Gọi <@u1> nhé',
        format,
        base: _base,
        roomMembers: members,
      ).single;
      final parts = leaves(line.spans);

      expect(parts.map((part) => part.$1), ['Gọi ', '@Lan', ' nhé']);
      expect(
        parts[1].$2!.color,
        AppColors.brandBlue,
        reason: 'mention ưu tiên',
      );
      expect(parts[1].$2!.fontWeight, FontWeight.w600);
    });

    test('vị trí vượt độ dài chữ được kẹp, không ném lỗi', () {
      const format = MessageTextFormat(
        spans: [TextSpanFormat(2, 999, InlineStyle(italic: true))],
      );

      final line = buildFormattedLines('abcd', format, base: _base).single;

      expect(plainOf(line.spans), 'abcd');
    });
  });

  group('buildFormattedLines — danh sách', () {
    test('bóc tiền tố, giữ ký hiệu như người gửi thấy', () {
      const format = MessageTextFormat(
        lists: [
          ListLineFormat(1, ListType.ordered, 1),
          ListLineFormat(2, ListType.bullet, 2),
        ],
      );

      final lines = buildFormattedLines(
        'Việc:\n1. Báo cáo\n    ◦ Số liệu',
        format,
        base: _base,
      );

      expect(lines[0].isListItem, isFalse);
      expect(lines[1].marker, '1.');
      expect(plainOf(lines[1].spans), 'Báo cáo');
      expect(lines[2].listLine!.level, 2);
      expect(plainOf(lines[2].spans), 'Số liệu');
    });

    test('dòng đánh dấu danh sách nhưng tiền tố lệch → vẽ như chữ thường', () {
      const format = MessageTextFormat(
        lists: [ListLineFormat(0, ListType.bullet, 1)],
      );

      final line = buildFormattedLines(
        'Không có ký hiệu',
        format,
        base: _base,
      ).single;

      expect(line.isListItem, isFalse);
      expect(plainOf(line.spans), 'Không có ký hiệu');
    });

    test('đoạn kiểu trải qua nhiều dòng áp đúng cho từng dòng', () {
      const format = MessageTextFormat(
        // '• abc\n• def': 'a' ở 2, 'd' ở 8, 'f' ở 10.
        spans: [TextSpanFormat(2, 10, InlineStyle(bold: true))],
        lists: [
          ListLineFormat(0, ListType.bullet, 1),
          ListLineFormat(1, ListType.bullet, 1),
        ],
      );

      final lines = buildFormattedLines('• abc\n• def', format, base: _base);

      expect(leaves(lines[0].spans).single.$2!.fontWeight, FontWeight.bold);
      expect(leaves(lines[1].spans).first.$1, 'de');
      expect(leaves(lines[1].spans).first.$2!.fontWeight, FontWeight.bold);
    });
  });

  group('FormattedMessageText', () {
    testWidgets('không có format → vẽ theo luật cặp dấu cũ (FR-024)', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FormattedMessageText(
            text: '*Họp* lúc _9h_',
            format: null,
            base: _base,
          ),
        ),
      );

      expect(find.textContaining('Họp lúc 9h', findRichText: true), findsOne);
    });

    testWidgets('danh sách vẽ ký hiệu riêng và nội dung không còn tiền tố', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FormattedMessageText(
              text: '• Một\n• Hai',
              format: MessageTextFormat(
                lists: [
                  ListLineFormat(0, ListType.bullet, 1),
                  ListLineFormat(1, ListType.bullet, 1),
                ],
              ),
              base: _base,
            ),
          ),
        ),
      );

      expect(find.text('•'), findsNWidgets(2));
      expect(find.text('Một', findRichText: true), findsOne);
      expect(tester.takeException(), isNull);
    });
  });
}
