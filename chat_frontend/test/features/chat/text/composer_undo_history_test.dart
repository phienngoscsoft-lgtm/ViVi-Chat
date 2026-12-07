import 'package:chat_frontend/features/chat/text/rich_composer/composer_format_state.dart';
import 'package:chat_frontend/features/chat/text/rich_composer/composer_undo_history.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ComposerSnapshot snap(String text) =>
    ComposerSnapshot(TextEditingValue(text: text), ComposerFormatState.empty);

void main() {
  late DateTime now;
  late ComposerUndoHistory history;

  setUp(() {
    now = DateTime(2026, 12, 4, 9);
    history = ComposerUndoHistory(clock: () => now);
  });

  test('gõ liên tiếp trong 1 giây gộp thành một bước', () {
    history.record(snap(''), isTyping: true);
    now = now.add(const Duration(milliseconds: 300));
    history.record(snap('a'), isTyping: true);

    expect(history.undo(snap('ab'))!.value.text, '');
    expect(history.canUndo, isFalse);
  });

  test('gõ cách nhau quá 1 giây → hai bước', () {
    history.record(snap(''), isTyping: true);
    now = now.add(const Duration(seconds: 2));
    history.record(snap('a'), isTyping: true);

    expect(history.undo(snap('ab'))!.value.text, 'a');
  });

  test('thao tác định dạng luôn là bước riêng, kể cả ngay sau khi gõ', () {
    history.record(snap(''), isTyping: true);
    history.record(snap('a'), isTyping: false);

    expect(history.undo(snap('a*'))!.value.text, 'a');
  });

  test('lùi được ít nhất 50 bước, giữ tối đa 100 (FR-013)', () {
    for (var step = 0; step < 150; step++) {
      history.record(snap('$step'), isTyping: false);
    }
    var undone = 0;
    while (history.undo(snap('x')) != null) {
      undone++;
    }

    expect(undone, ComposerUndoHistory.maxSteps);
    expect(undone, greaterThanOrEqualTo(50));
  });

  test('ghi bước mới sau khi hoàn tác → xoá nhánh làm lại', () {
    history.record(snap(''), isTyping: false);
    history.undo(snap('a'));
    expect(history.canRedo, isTrue);

    history.record(snap(''), isTyping: false);

    expect(history.canRedo, isFalse);
  });
}
