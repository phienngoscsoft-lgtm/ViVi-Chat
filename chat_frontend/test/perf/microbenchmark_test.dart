// Microbenchmark các điểm nóng CPU phía client — chạy bằng `flutter test test/perf/`.
//
// LƯU Ý: chạy trong VM debug (JIT, assert bật) nên số tuyệt đối chỉ mang tính
// tham chiếu; giá trị chính là SO SÁNH TƯƠNG ĐỐI giữa các cách làm và phát hiện
// chi phí O(N) lặp lại trên hot path. Kết quả in ra stdout dạng bảng.
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/user_summary.dart';
import 'package:chat_frontend/features/chat/text/inline_markdown_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Đo thời gian trung bình mỗi lần gọi (micro-giây), có warm-up cho JIT.
double _benchMicros(
  void Function() operation, {
  int iterations = 2000,
  int warmup = 200,
}) {
  for (var i = 0; i < warmup; i++) {
    operation();
  }
  final stopwatch = Stopwatch()..start();
  for (var i = 0; i < iterations; i++) {
    operation();
  }
  stopwatch.stop();
  return stopwatch.elapsedMicroseconds / iterations;
}

String _row(String name, double microsPerCall, {String note = ''}) {
  final value = microsPerCall >= 1000
      ? '${(microsPerCall / 1000).toStringAsFixed(2)} ms'
      : '${microsPerCall.toStringAsFixed(1)} µs';
  return '${name.padRight(52)} ${value.padLeft(10)}  $note';
}

void main() {
  group('Microbenchmark hot path client', () {
    test('parseInlineMarkdown — chi phí parse mỗi lần build bubble', () {
      const base = TextStyle(fontSize: 15);
      final shortText = 'Ok anh, em gửi file ngay nhé 👍';
      final mediumText =
          'Anh xem *báo cáo tháng* ở đây https://example.com/report/2026-07 '
          'nhé, phần _doanh thu_ em đã sửa theo góp ý, còn `config.yaml` thì '
          'em giữ nguyên ~như cũ~ vì bên vận hành chưa xác nhận.';
      final longText = List.generate(
        10,
        (i) =>
            'Đoạn $i: *quan trọng* — chi tiết xem https://example.com/doc/$i '
            'và ghi chú _nội bộ_ kèm `snippet_$i` nhé.',
      ).join('\n');
      // Room 50 thành viên → mentionNames dài (chat_screen truyền
      // _roomMembers.values.map(...).toList() cho MỖI bubble).
      final fiftyMentionNames = List.generate(
        50,
        (i) => 'Nguyễn Thành Viên $i',
      );

      final results = [
        _row(
          'DM — tin ngắn (30 ký tự)',
          _benchMicros(() => parseInlineMarkdown(shortText, base: base)),
        ),
        _row(
          'DM — tin trung bình (200 ký tự, có markdown+link)',
          _benchMicros(() => parseInlineMarkdown(mediumText, base: base)),
        ),
        _row(
          'DM — tin dài (~1.000 ký tự, 10 dòng)',
          _benchMicros(() => parseInlineMarkdown(longText, base: base)),
        ),
        _row(
          'Room 50 thành viên — tin trung bình',
          _benchMicros(
            () => parseInlineMarkdown(
              mediumText,
              base: base,
              mentionNames: fiftyMentionNames,
            ),
          ),
          note: '× mỗi bubble hiển thị × mỗi rebuild',
        ),
      ];
      debugPrint('\n== parseInlineMarkdown (mỗi lần gọi) ==');
      results.forEach(debugPrint);
    });

    test('RegExp emoji-only — compile mỗi build vs precompile static', () {
      final sampleTexts = [
        'Tin nhắn bình thường có chữ và số 123',
        '😀😀😀',
        'Ok 👍',
      ];
      final staticRegex = RegExp(r'\p{L}|\p{N}', unicode: true);

      final perBuildCompile = _benchMicros(() {
        for (final text in sampleTexts) {
          // Đúng như message_bubble.dart:534 — tạo RegExp mới mỗi lần.
          RegExp(r'\p{L}|\p{N}', unicode: true).hasMatch(text);
        }
      }, iterations: 5000);
      final precompiled = _benchMicros(() {
        for (final text in sampleTexts) {
          staticRegex.hasMatch(text);
        }
      }, iterations: 5000);

      debugPrint('\n== RegExp emoji-only (3 chuỗi mẫu / lần gọi) ==');
      debugPrint(_row('Compile mới mỗi build (hiện tại)', perBuildCompile));
      debugPrint(_row('Precompile static final (đề xuất)', precompiled));
      debugPrint(
        '   → chênh lệch ${(perBuildCompile / precompiled).toStringAsFixed(1)}×',
      );
      // KHÔNG assert thứ tự: Dart VM tự cache RegExp compile nên hai cách gần
      // như bằng nhau (đã đo ~1.0–1.1×) — nhiễu timing có thể lật dấu so sánh.
      // Đây là phép đo tham khảo; kết luận: không cần tối ưu chỗ này.
    });

    test('saveConversations — serialize TOÀN BỘ list mỗi tin nhắn đến', () {
      List<ConversationSummary> makeConversations(int count) => List.generate(
        count,
        (i) => ConversationSummary(
          conversationId: 'c_$i',
          peer: UserSummary(
            id: 'u_$i',
            username: 'user$i',
            displayName: 'Người dùng số $i',
          ),
          lastMessage: LastMessagePreview(
            id: 'm_$i',
            text: 'Tin nhắn cuối cùng của hội thoại $i, dài vừa phải như thật',
            ts: 1751932800000 + i,
            senderIsMe: i.isEven,
          ),
          unreadCount: i % 5,
          isPinned: i % 7 == 0,
        ),
      );

      debugPrint('\n== conversations.map(toJson) — chạy MỖI tin nhắn đến ==');
      for (final count in [50, 200, 500]) {
        final conversations = makeConversations(count);
        final micros = _benchMicros(
          () => conversations.map((c) => c.toJson()).toList(),
          iterations: 500,
        );
        debugPrint(
          _row(
            '$count hội thoại',
            micros,
            note: 'chưa gồm chi phí Hive box.put (ghi đĩa)',
          ),
        );
      }
      debugPrint(
        '   → burst 20 tin/giây = 20 lần serialize + 20 lần ghi đĩa toàn list/giây',
      );
    });
  });
}
