import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/features/chat/message_cluster.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cụm quyết định tin nào mang tên + ảnh đại diện người gửi (tin đầu cụm) và
/// tin nào mang giờ (tin cuối cụm). Tính sai một nhịp là một người trong nhóm
/// bỗng nhiên "vô danh".
void main() {
  const gap = Duration(minutes: 5);

  ChatMessage message({
    required String from,
    required DateTime at,
    String contentType = 'text',
  }) => ChatMessage(
    id: 'm_${at.millisecondsSinceEpoch}_$from',
    from: from,
    to: 'room_1',
    text: 'noi dung',
    ts: at.millisecondsSinceEpoch,
    contentType: contentType,
  );

  group('Tin hệ thống cắt cụm', () {
    test(
      'Tin của trưởng nhóm ngay sau "Nhóm đã được tạo" → mở cụm mới (còn tên + ảnh đại diện)',
      () {
        // given — backend đặt sender_id của tin hệ thống bằng chính người tạo nhóm
        final groupCreated = message(
          from: 'u_toan',
          at: DateTime(2026, 9, 19, 22, 8),
          contentType: 'system',
        );
        final firstChat = message(
          from: 'u_toan',
          at: DateTime(2026, 9, 19, 22, 9),
        );

        // when / then — cùng người gửi, cách nhau 1 phút, nhưng KHÔNG cùng cụm
        expect(belongsToSameCluster(groupCreated, firstChat, gap), isFalse);
      },
    );

    test('Tin ngay TRƯỚC một tin hệ thống → đóng cụm (vẫn hiện giờ)', () {
      final chat = message(from: 'u_toan', at: DateTime(2026, 9, 19, 22, 9));
      final memberAdded = message(
        from: 'u_toan',
        at: DateTime(2026, 9, 19, 22, 12),
        contentType: 'system',
      );

      expect(belongsToSameCluster(chat, memberAdded, gap), isFalse);
    });

    test('breaksCluster chỉ đúng với tin hệ thống', () {
      final at = DateTime(2026, 9, 19, 22, 9);

      expect(
        breaksCluster(message(from: 'u_toan', at: at, contentType: 'system')),
        isTrue,
      );
      expect(breaksCluster(message(from: 'u_toan', at: at)), isFalse);
      expect(
        breaksCluster(message(from: 'u_toan', at: at, contentType: 'call')),
        isFalse,
      );
    });
  });

  group('Quy tắc cụm thông thường', () {
    test('Cùng người, cách nhau dưới khoảng lặng → cùng cụm', () {
      expect(
        belongsToSameCluster(
          message(from: 'u_toan', at: DateTime(2026, 9, 19, 22, 9)),
          message(from: 'u_toan', at: DateTime(2026, 9, 19, 22, 11)),
          gap,
        ),
        isTrue,
      );
    });

    test('Khác người gửi → khác cụm', () {
      expect(
        belongsToSameCluster(
          message(from: 'u_toan', at: DateTime(2026, 9, 19, 22, 9)),
          message(from: 'u_dat', at: DateTime(2026, 9, 19, 22, 10)),
          gap,
        ),
        isFalse,
      );
    });

    test('Cùng người nhưng lặng lâu hơn khoảng lặng → khác cụm', () {
      expect(
        belongsToSameCluster(
          message(from: 'u_toan', at: DateTime(2026, 9, 19, 22, 9)),
          message(from: 'u_toan', at: DateTime(2026, 9, 19, 22, 15)),
          gap,
        ),
        isFalse,
      );
    });

    test('Cùng người, sát giờ nhưng khác ngày → khác cụm', () {
      expect(
        belongsToSameCluster(
          message(from: 'u_toan', at: DateTime(2026, 9, 19, 23, 59)),
          message(from: 'u_toan', at: DateTime(2026, 9, 20, 0, 1)),
          gap,
        ),
        isFalse,
      );
    });
  });
}
