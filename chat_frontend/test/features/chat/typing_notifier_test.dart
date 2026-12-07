import 'dart:async';

import 'package:chat_frontend/features/chat/state/typing_notifier.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TypingNotifier — US2: chỉ báo tự ẩn đúng lúc', () {
    test('onMessageReceived xoá user khỏi set ngay, cancel timer', () {
      fakeAsync((async) {
        final n = TypingNotifier();
        n.onTypingEvent('u_alice');
        async.elapse(const Duration(seconds: 1));
        expect(n.state.userIds, contains('u_alice'));

        n.onMessageReceived('u_alice');

        expect(n.state.userIds, isEmpty, reason: 'FR-004: ẩn ngay khi tin về');

        // Tiếp tục chạy 5s → timer cũ đã bị cancel, không khôi phục.
        async.elapse(const Duration(seconds: 5));
        expect(n.state.userIds, isEmpty);
        n.dispose();
      });
    });

    test('onMessageReceived với userId không trong set → no-op', () {
      final n = TypingNotifier();
      n.onMessageReceived('u_nobody');
      expect(n.state.userIds, isEmpty);
      n.dispose();
    });

    test('Centrifugo state != connected → clearAll cho mọi user', () {
      fakeAsync((async) {
        final ctrl = StreamController<CentrifugoState>.broadcast();
        final n = TypingNotifier(centrifugoStateStream: ctrl.stream);
        n.onTypingEvent('u_alice');
        n.onTypingEvent('u_bob');
        async.flushMicrotasks();
        expect(n.state.userIds, hasLength(2));

        ctrl.add(CentrifugoState.disconnected);
        async.flushMicrotasks();

        expect(n.state.userIds, isEmpty);

        // Reconnect → KHÔNG tự restore (research.md R6).
        ctrl.add(CentrifugoState.connected);
        async.flushMicrotasks();
        expect(n.state.userIds, isEmpty);

        n.dispose();
        ctrl.close();
      });
    });

    test('Centrifugo state = failed cũng triggers clearAll', () {
      fakeAsync((async) {
        final ctrl = StreamController<CentrifugoState>.broadcast();
        final n = TypingNotifier(centrifugoStateStream: ctrl.stream);
        n.onTypingEvent('u_alice');
        async.flushMicrotasks();

        ctrl.add(CentrifugoState.failed);
        async.flushMicrotasks();

        expect(n.state.userIds, isEmpty);
        n.dispose();
        ctrl.close();
      });
    });
  });

  group('TypingNotifier — US3: tách biệt theo cuộc trò chuyện (FR-010)', () {
    test('Hai notifier khác channel có state độc lập', () {
      // Mỗi notifier đại diện 1 channel; FR-010 yêu cầu state của
      // cuộc này không ảnh hưởng cuộc khác.
      final nAlice = TypingNotifier(); // ví dụ kênh typing:dm:bob_alice
      final nCarol = TypingNotifier(); // ví dụ kênh typing:dm:bob_carol

      nAlice.onTypingEvent('u_alice');

      expect(nAlice.state.userIds, equals({'u_alice'}));
      expect(nCarol.state.userIds, isEmpty);

      nAlice.dispose();
      nCarol.dispose();
    });

    test('Dispose notifier cũ → mọi timer bị cancel, không leak', () {
      fakeAsync((async) {
        final n = TypingNotifier();
        n.onTypingEvent('u_alice');
        n.onTypingEvent('u_bob');

        n.dispose();

        // Chạy quá timeout 3s — vì notifier đã dispose, không có exception
        // "Cannot use \"state\" after notifier disposed" được throw.
        async.elapse(const Duration(seconds: 5));
      });
    });
  });

  group('TypingNotifier — US1: nhìn thấy đối phương đang soạn tin', () {
    test('onTypingEvent thêm userId vào set, version tăng', () {
      final n = TypingNotifier();
      expect(n.state.userIds, isEmpty);

      n.onTypingEvent('u_alice');

      expect(n.state.userIds, equals({'u_alice'}));
      expect(n.state.version, greaterThan(0));
      n.dispose();
    });

    test('Hai event cùng userId → set vẫn chỉ chứa 1 entry', () {
      final n = TypingNotifier();
      n.onTypingEvent('u_alice');
      final v1 = n.state.version;

      n.onTypingEvent('u_alice');

      expect(n.state.userIds, equals({'u_alice'}));
      // Version không tăng nếu set không đổi (vì onTypingEvent kiểm tra
      // `if (!state.userIds.contains)`)
      expect(n.state.version, equals(v1));
      n.dispose();
    });

    test('Sau 3s timer fire → userId tự bị xoá khỏi set', () {
      fakeAsync((async) {
        final n = TypingNotifier();
        n.onTypingEvent('u_alice');
        expect(n.state.userIds, contains('u_alice'));

        async.elapse(const Duration(seconds: 3, milliseconds: 100));

        expect(n.state.userIds, isEmpty);
        n.dispose();
      });
    });

    test('Reset timer khi nhận event mới cho cùng userId', () {
      // Gửi event ở 0s + 2s; ở 3s vẫn còn vì timer đã reset; ở 5.1s mới biến mất.
      fakeAsync((async) {
        final n = TypingNotifier();
        n.onTypingEvent('u_alice');

        async.elapse(const Duration(seconds: 2));
        n.onTypingEvent('u_alice'); // reset timer

        async.elapse(const Duration(seconds: 1)); // tổng 3s, mới reset 1s
        expect(
          n.state.userIds,
          contains('u_alice'),
          reason: 'Timer reset 1s trước, chưa hết 3s',
        );

        async.elapse(const Duration(seconds: 2, milliseconds: 100));
        expect(n.state.userIds, isEmpty, reason: 'Sau 3.1s từ event cuối → ẩn');
        n.dispose();
      });
    });

    test('Hai user khác nhau → hai entry, mỗi timer độc lập', () {
      fakeAsync((async) {
        final n = TypingNotifier();
        n.onTypingEvent('u_alice');
        async.elapse(const Duration(seconds: 2));
        n.onTypingEvent('u_bob');

        // 1.5s sau (tổng 3.5s từ alice, 1.5s từ bob): alice đã ẩn, bob còn
        async.elapse(const Duration(seconds: 1, milliseconds: 500));

        expect(n.state.userIds, equals({'u_bob'}));

        async.elapse(const Duration(seconds: 2));
        expect(n.state.userIds, isEmpty);
        n.dispose();
      });
    });
  });
}
