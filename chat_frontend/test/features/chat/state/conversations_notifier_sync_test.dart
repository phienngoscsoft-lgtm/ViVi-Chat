import 'dart:async';

import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/conversation_repository.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/features/chat/state/conversations_notifier.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockConversationRepository extends Mock
    implements ConversationRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockConversationRepository repository;
  late List<Completer<List<ConversationSummary>>> requests;

  setUp(() {
    repository = _MockConversationRepository();
    requests = [];
    when(() => repository.getCachedConversationsSync()).thenReturn(const []);
    when(() => repository.syncConversationsDirect()).thenAnswer((_) {
      final request = Completer<List<ConversationSummary>>();
      requests.add(request);
      return request.future;
    });
  });

  void withNotifier(void Function(FakeAsync time, ProviderContainer app) body) {
    fakeAsync((time) {
      final app = ProviderContainer(
        overrides: [
          conversationRepositoryProvider.overrideWithValue(repository),
          currentAccountIdProvider.overrideWithValue('u_me'),
        ],
      );
      app.listen(conversationsProvider, (_, _) {}, onError: (_, _) {});
      time.flushMicrotasks();
      body(time, app);
      app.dispose();
      time.flushMicrotasks();
    });
  }

  test(
    '60 yêu cầu đồng bộ dồn dập → chỉ một lượt đang tải và một lượt chờ',
    () {
      withNotifier((time, app) {
        requests.single.complete(const []);
        time.flushMicrotasks();
        requests.clear();

        final notifier = app.read(conversationsProvider.notifier);
        var finished = 0;
        for (var i = 0; i < 60; i++) {
          notifier.triggerBackgroundSync().then((_) => finished++);
        }
        time.flushMicrotasks();
        expect(requests, hasLength(1));

        requests[0].complete(const []);
        time.flushMicrotasks();
        expect(requests, hasLength(2));
        expect(finished, 1, reason: '59 lời gọi sau phải chờ dữ liệu mới hơn');

        requests[1].complete(const []);
        time.flushMicrotasks();
        expect(requests, hasLength(2));
        expect(finished, 60);

        notifier.triggerBackgroundSync();
        expect(requests, hasLength(3), reason: 'đợt sau vẫn tải bình thường');
      });
    },
  );

  test('Lần tải đầu quá hạn → tự thử lại, giãn dần, tới khi được', () {
    withNotifier((time, app) {
      requests[0].completeError(TimeoutException('mạng yếu'));
      time.flushMicrotasks();
      expect(app.read(conversationsProvider).hasError, isTrue);

      time.elapse(const Duration(seconds: 3));
      expect(requests, hasLength(2));
      requests[1].completeError(TimeoutException('mạng yếu'));
      time.elapse(const Duration(seconds: 5));
      expect(requests, hasLength(2));
      time.elapse(const Duration(seconds: 1));
      expect(requests, hasLength(3));

      requests[2].complete(const []);
      time.flushMicrotasks();
      final list = app.read(conversationsProvider);
      expect(list.hasError, isFalse);
      expect(list.hasValue, isTrue);
      time.elapse(const Duration(minutes: 5));
      expect(requests, hasLength(3));
    });
  });

  test('Máy chủ từ chối dứt khoát (403) → không tự thử lại', () {
    withNotifier((time, app) {
      requests[0].completeError(ApiException(403, 'FORBIDDEN', ''));
      time.elapse(const Duration(minutes: 5));
      expect(requests, hasLength(1));
    });
  });

  test('Đồng bộ ngầm về trước, lần tải đầu lỗi sau → giữ danh sách', () {
    withNotifier((time, app) {
      app.read(conversationsProvider.notifier).triggerBackgroundSync();
      requests[1].complete(const []);
      time.flushMicrotasks();
      requests[0].completeError(TimeoutException('mạng yếu'));
      time.flushMicrotasks();
      expect(app.read(conversationsProvider).hasError, isFalse);
    });
  });

  test('Một lượt tải treo → lượt chờ vẫn chạy sau khi hết hạn', () {
    withNotifier((time, app) {
      requests[0].complete(const []);
      time.flushMicrotasks();
      final notifier = app.read(conversationsProvider.notifier);
      notifier.triggerBackgroundSync();
      notifier.triggerBackgroundSync();
      expect(requests, hasLength(2));
      time.elapse(const Duration(seconds: 45));
      expect(requests, hasLength(3));
    });
  });
}
