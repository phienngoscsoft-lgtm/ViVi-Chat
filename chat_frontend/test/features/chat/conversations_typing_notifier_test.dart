import 'dart:async';

import 'package:chat_frontend/features/chat/state/conversations_typing_notifier.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ConversationsTypingNotifier — basic', () {
    test('onTyping thêm entry dmKey→userId vào map', () {
      final n = ConversationsTypingNotifier();
      expect(n.state.typingByDm, isEmpty);

      n.onTyping(dmKey: 'a_b', userId: 'u_a');

      expect(n.state.typingByDm, equals({'a_b': 'u_a'}));
      expect(n.state.userTypingIn('a_b'), equals('u_a'));
      expect(n.state.userTypingIn('x_y'), isNull);
      n.dispose();
    });

    test(
      'Hai event cùng dmKey + cùng userId → entry không nhân đôi, không bump version oan',
      () {
        final n = ConversationsTypingNotifier();
        n.onTyping(dmKey: 'a_b', userId: 'u_a');
        final v1 = n.state.version;

        n.onTyping(dmKey: 'a_b', userId: 'u_a');

        expect(n.state.typingByDm, equals({'a_b': 'u_a'}));
        expect(n.state.version, equals(v1));
        n.dispose();
      },
    );

    test('Sau 3s timer fire → entry tự bị xoá', () {
      fakeAsync((async) {
        final n = ConversationsTypingNotifier();
        n.onTyping(dmKey: 'a_b', userId: 'u_a');
        expect(n.state.typingByDm, isNotEmpty);

        async.elapse(const Duration(seconds: 3, milliseconds: 100));

        expect(n.state.typingByDm, isEmpty);
        n.dispose();
      });
    });

    test('Reset timer khi nhận event mới cho cùng dmKey', () {
      fakeAsync((async) {
        final n = ConversationsTypingNotifier();
        n.onTyping(dmKey: 'a_b', userId: 'u_a');

        async.elapse(const Duration(seconds: 2));
        n.onTyping(dmKey: 'a_b', userId: 'u_a'); // reset

        async.elapse(const Duration(seconds: 2));
        expect(
          n.state.userTypingIn('a_b'),
          equals('u_a'),
          reason: 'Tổng 4s nhưng reset 2s trước → vẫn còn',
        );

        async.elapse(const Duration(seconds: 2));
        expect(n.state.typingByDm, isEmpty);
        n.dispose();
      });
    });

    test('Hai dmKey khác → 2 entry độc lập, mỗi timer riêng (FR-010)', () {
      fakeAsync((async) {
        final n = ConversationsTypingNotifier();
        n.onTyping(dmKey: 'a_b', userId: 'u_a');
        async.elapse(const Duration(seconds: 2));
        n.onTyping(dmKey: 'a_c', userId: 'u_c');

        // 1.5s sau (alice 3.5s, carol 1.5s) — alice ẩn, carol còn
        async.elapse(const Duration(seconds: 1, milliseconds: 500));

        expect(n.state.typingByDm, equals({'a_c': 'u_c'}));
        n.dispose();
      });
    });
  });

  group('ConversationsTypingNotifier — message + state stream', () {
    test('onMessageReceived xoá entry ngay (FR-004)', () {
      fakeAsync((async) {
        final n = ConversationsTypingNotifier();
        n.onTyping(dmKey: 'a_b', userId: 'u_a');
        expect(n.state.typingByDm, isNotEmpty);

        n.onMessageReceived(dmKey: 'a_b');

        expect(n.state.typingByDm, isEmpty);

        // Timer cũ phải bị cancel — không khôi phục sau 5s
        async.elapse(const Duration(seconds: 5));
        expect(n.state.typingByDm, isEmpty);
        n.dispose();
      });
    });

    test('Centrifugo state != connected → clearAll (FR-009)', () {
      fakeAsync((async) {
        final ctrl = StreamController<CentrifugoState>.broadcast();
        final n = ConversationsTypingNotifier(
          centrifugoStateStream: ctrl.stream,
        );
        n.onTyping(dmKey: 'a_b', userId: 'u_a');
        n.onTyping(dmKey: 'a_c', userId: 'u_c');
        async.flushMicrotasks();
        expect(n.state.typingByDm, hasLength(2));

        ctrl.add(CentrifugoState.disconnected);
        async.flushMicrotasks();

        expect(n.state.typingByDm, isEmpty);
        n.dispose();
        ctrl.close();
      });
    });
  });
}
