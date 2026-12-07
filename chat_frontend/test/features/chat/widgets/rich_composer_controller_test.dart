import 'package:chat_frontend/data/models/message_text_format.dart';
import 'package:chat_frontend/features/chat/text/rich_composer/composer_format_state.dart';
import 'package:chat_frontend/features/chat/text/rich_composer/composer_undo_history.dart';
import 'package:chat_frontend/features/chat/widgets/rich_composer_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

RichComposerController newController() =>
    RichComposerController(getRoomMembers: () => const []);

/// Gõ [typed] tại con trỏ như bàn phím thật: chữ + con trỏ đổi cùng lúc.
void type(RichComposerController controller, String typed) {
  final offset = controller.selection.baseOffset;
  final text = controller.text.replaceRange(
    offset,
    controller.selection.extentOffset,
    typed,
  );
  controller.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: offset + typed.length),
  );
}

void backspace(RichComposerController controller) {
  final offset = controller.selection.baseOffset;
  controller.value = TextEditingValue(
    text: controller.text.replaceRange(offset - 1, offset, ''),
    selection: TextSelection.collapsed(offset: offset - 1),
  );
}

void main() {
  group('Kiểu chữ khi gõ', () {
    test('bấm B rồi gõ → chữ mới đậm, gõ tiếp vẫn đậm', () {
      // FR-005, US1 #2
      final controller = newController()
        ..value = const TextEditingValue(
          text: '',
          selection: TextSelection.collapsed(offset: 0),
        );

      controller.toggleFlag(InlineFlag.bold);
      type(controller, 'A');
      type(controller, 'B');

      expect(controller.format.spans, const [
        TextSpanFormat(0, 2, InlineStyle(bold: true)),
      ]);
      expect(controller.activeStyle.bold, isTrue);
    });

    test('bộ gõ tiếng Việt thay "a" thành "â" → giữ kiểu của chữ bị thay', () {
      final controller = newController();
      controller.value = const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
      controller.toggleFlag(InlineFlag.bold);
      type(controller, 'a');

      // IME: giữ con trỏ, thay ký tự cuối.
      controller.value = const TextEditingValue(
        text: 'â',
        selection: TextSelection.collapsed(offset: 1),
      );

      expect(controller.format.spans, const [
        TextSpanFormat(0, 1, InlineStyle(bold: true)),
      ]);
    });

    test('bôi đen rồi bấm B → chỉ vùng chọn đậm, bấm lại thì bỏ', () {
      // US1 #3
      final controller = newController()
        ..value = const TextEditingValue(
          text: 'xin chào',
          selection: TextSelection(baseOffset: 4, extentOffset: 8),
        );

      controller.toggleFlag(InlineFlag.bold);
      expect(controller.format.spans, const [
        TextSpanFormat(4, 8, InlineStyle(bold: true)),
      ]);

      controller.toggleFlag(InlineFlag.bold);
      expect(controller.format.spans, isEmpty);
    });

    test('gõ tay *abc* → tự đậm; hoàn tác ngay → trả dấu thô (FR-007)', () {
      final controller = newController()
        ..value = const TextEditingValue(
          text: '*abc',
          selection: TextSelection.collapsed(offset: 4),
        );

      type(controller, '*');
      expect(controller.text, 'abc');
      expect(controller.format.spans.single.style.bold, isTrue);

      controller.undo();
      expect(controller.text, '*abc*');
      expect(controller.format.spans, isEmpty);
    });
  });

  group('Danh sách trong ô soạn', () {
    test('xuống dòng trong mục có chữ → tự thêm mục mới', () {
      final controller = newController()
        ..value = const TextEditingValue(
          text: 'A',
          selection: TextSelection.collapsed(offset: 1),
        );
      controller.toggleList(ListType.ordered);
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length,
      );

      type(controller, '\n');

      expect(controller.text, '1. A\n2. ');
      expect(controller.isInListItem, isTrue);
    });

    test('Backspace ngay sau ký hiệu → bỏ trọn ký hiệu', () {
      final controller = newController()
        ..value = const TextEditingValue(
          text: 'A',
          selection: TextSelection.collapsed(offset: 1),
        );
      controller.toggleList(ListType.bullet);
      controller.selection = const TextSelection.collapsed(offset: 2);

      backspace(controller);

      expect(controller.text, 'A');
      expect(controller.format.lists, isEmpty);
    });
  });

  group('Hoàn tác / làm lại (FR-013)', () {
    test('hoàn tác áp kiểu → lấy lại chữ thường; làm lại → đậm lại', () {
      final controller = newController()
        ..value = const TextEditingValue(
          text: 'abc',
          selection: TextSelection(baseOffset: 0, extentOffset: 3),
        );

      controller.toggleFlag(InlineFlag.bold);
      controller.undo();
      expect(controller.format.spans, isEmpty);

      controller.redo();
      expect(controller.format.spans.single.style.bold, isTrue);
    });

    test('resetHistory sau khi gửi → hoàn tác không mang tin cũ quay lại', () {
      final controller = newController();
      type(
        controller..selection = const TextSelection.collapsed(offset: 0),
        'x',
      );
      controller
        ..clear()
        ..resetHistory();

      controller.undo();

      expect(controller.text, isEmpty);
      expect(controller.canUndo, isFalse);
    });
  });

  test('buildOutgoing gửi kèm format theo chữ đã cắt khoảng trắng', () {
    final controller = newController()
      ..value = const TextEditingValue(
        text: ' abc ',
        selection: TextSelection(baseOffset: 1, extentOffset: 4),
      );
    controller.toggleFlag(InlineFlag.bold);

    final outgoing = controller.buildOutgoing(
      members: const [],
      transformPlainText: (text) => text,
    );

    expect(outgoing.text, 'abc');
    expect(outgoing.format!.spans, const [
      TextSpanFormat(0, 3, InlineStyle(bold: true)),
    ]);
  });

  test('ComposerSnapshot giữ được cả chữ và định dạng', () {
    const snapshot = ComposerSnapshot(
      TextEditingValue(text: 'a'),
      ComposerFormatState.empty,
    );
    expect(snapshot.value.text, 'a');
  });
}
