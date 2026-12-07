// Vòng đời subscription dùng chung theo kênh của CentrifugoService.
//
// Mỗi kênh có một subscription, nhiều listener cùng thuê (danh sách hội thoại,
// khung chat đang mở…). Các ca dưới đây là những lối từng làm một listener nghe
// trên subscription đã chết: có tin ở danh sách mà khung chat không thấy gì.

import 'dart:async';
import 'dart:convert';

import 'package:centrifuge/centrifuge.dart' as cent;
import 'package:chat_frontend/data/centrifugo_repository.dart';
import 'package:chat_frontend/services/centrifugo_service.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = 'chat:dm:u_a_u_b';

class _FakeCentrifugoRepository implements CentrifugoRepository {
  bool failConnectToken = false;
  int connectTokenCalls = 0;

  @override
  Future<Map<String, dynamic>> connectToken() async {
    connectTokenCalls++;
    if (failConnectToken) throw Exception('mạng lỗi');
    return {'wsUrl': 'ws://centrifugo.test', 'token': 'connect-token'};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} chưa được stub');
}

class _FakePublication implements cent.PublicationEvent {
  _FakePublication(Map<String, dynamic> json)
    : data = utf8.encode(jsonEncode(json));

  @override
  final List<int> data;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSubscription implements cent.Subscription {
  _FakeSubscription(this.channel);

  @override
  final String channel;

  @override
  cent.SubscriptionState state = cent.SubscriptionState.unsubscribed;

  /// Lần subscribe kế tiếp bị server từ chối vĩnh viễn.
  bool rejectNextSubscribe = false;
  int subscribeCalls = 0;
  bool closed = false;

  final _publications = StreamController<cent.PublicationEvent>.broadcast();
  final _errors = StreamController<cent.SubscriptionErrorEvent>.broadcast();

  void deliver(Map<String, dynamic> json) =>
      _publications.add(_FakePublication(json));

  /// Thư viện báo lỗi qua stream `error` rồi tự quyết thử lại hay bỏ hẳn.
  void emitError(Object error) =>
      _errors.add(cent.SubscriptionErrorEvent(error));

  @override
  Stream<cent.PublicationEvent> get publication => _publications.stream;
  @override
  Stream<cent.JoinEvent> get join => const Stream.empty();
  @override
  Stream<cent.LeaveEvent> get leave => const Stream.empty();
  @override
  Stream<cent.SubscriptionErrorEvent> get error => _errors.stream;
  @override
  Stream<cent.SubscribedEvent> get subscribed => const Stream.empty();

  @override
  Future<void> subscribe() async {
    subscribeCalls++;
    if (rejectNextSubscribe) {
      rejectNextSubscribe = false;
      state = cent.SubscriptionState.unsubscribed;
      throw Exception('permission denied');
    }
    state = cent.SubscriptionState.subscribed;
  }

  @override
  Future<void> unsubscribe() async {
    state = cent.SubscriptionState.unsubscribed;
  }

  void close() {
    closed = true;
    _publications.close();
    _errors.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeClient implements cent.Client {
  final Map<String, _FakeSubscription> _registry = {};
  final List<_FakeSubscription> created = [];

  /// Giữ việc huỷ subscription dở dang cho tới khi test cho phép.
  Completer<void>? removalGate;

  /// Subscription tạo ra kế tiếp sẽ bị từ chối ở lần subscribe đầu tiên.
  bool rejectFirstSubscribe = false;

  @override
  Stream<cent.ConnectingEvent> get connecting => const Stream.empty();
  @override
  Stream<cent.ConnectedEvent> get connected => const Stream.empty();
  @override
  Stream<cent.DisconnectedEvent> get disconnected => const Stream.empty();
  @override
  Stream<cent.ErrorEvent> get error => const Stream.empty();

  @override
  Future<void> connect() async {}
  @override
  Future<void> disconnect() async {}

  @override
  cent.Subscription? getSubscription(String channel) => _registry[channel];

  @override
  cent.Subscription newSubscription(
    String channel, [
    cent.SubscriptionConfig? config,
  ]) {
    final sub = _FakeSubscription(channel)
      ..rejectNextSubscribe = rejectFirstSubscribe;
    _registry[channel] = sub;
    created.add(sub);
    return sub;
  }

  @override
  Future<void> removeSubscription(cent.Subscription subscription) async {
    final sub = subscription as _FakeSubscription;
    await sub.unsubscribe();
    await removalGate?.future;
    sub.close();
    _registry.remove(sub.channel);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _messageJson(String id) => {
  'id': id,
  'from': 'u_b',
  'to': 'u_a',
  'text': 'xin chào',
  'ts': 1,
};

void main() {
  late _FakeCentrifugoRepository repo;
  late _FakeClient client;
  late CentrifugoService service;

  setUp(() {
    repo = _FakeCentrifugoRepository();
    client = _FakeClient();
    service = CentrifugoService(repo, createClient: (_, _) => client);
  });

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  group('subscribeDm', () {
    test(
      'Mở lại kênh đúng lúc listener cũ đang huỷ nó → tạo subscription mới và vẫn nhận tin',
      () async {
        // given — khung chat là người thuê duy nhất, rồi đóng lại; việc huỷ
        // subscription phía client đang dở dang
        final firstListener = service.subscribeDm(_channel).listen((_) {});
        await flush();
        client.removalGate = Completer<void>();
        final cancelling = firstListener.cancel();
        await flush();

        // when — mở lại đúng hội thoại đó trước khi huỷ xong
        final received = <ChatEvent>[];
        final secondListener = service
            .subscribeDm(_channel)
            .listen(received.add);
        await flush();
        client.removalGate!.complete();
        await cancelling;
        await flush();
        client.created.last.deliver(_messageJson('m_1'));
        await flush();

        // then
        expect(
          client.created,
          hasLength(2),
          reason: 'listener mới không được dùng lại subscription đang bị huỷ',
        );
        expect(client.created.last.state, cent.SubscriptionState.subscribed);
        expect(received.whereType<ChatMessageEvent>(), hasLength(1));
        await secondListener.cancel();
      },
    );

    test(
      'Subscription từng bị server từ chối → người thuê sau subscribe lại',
      () async {
        // given — lần subscribe đầu bị từ chối, subscription nằm lại ở
        // unsubscribed trong khi listener đầu vẫn còn giữ chỗ
        client.rejectFirstSubscribe = true;
        final firstListener = service
            .subscribeDm(_channel)
            .listen((_) {}, onError: (_) {});
        await flush();
        expect(
          client.created.single.state,
          cent.SubscriptionState.unsubscribed,
        );

        // when
        final secondListener = service.subscribeDm(_channel).listen((_) {});
        await flush();

        // then
        expect(client.created, hasLength(1));
        expect(client.created.single.subscribeCalls, 2);
        expect(client.created.single.state, cent.SubscriptionState.subscribed);
        await firstListener.cancel();
        await secondListener.cancel();
      },
    );

    test('Một người thuê rời đi → người còn lại vẫn nhận tin', () async {
      // given — danh sách hội thoại và khung chat cùng nghe một kênh
      final listReceived = <ChatEvent>[];
      final listListener = service
          .subscribeDm(_channel)
          .listen(listReceived.add);
      final chatListener = service.subscribeDm(_channel).listen((_) {});
      await flush();

      // when — đóng khung chat
      await chatListener.cancel();
      client.created.single.deliver(_messageJson('m_1'));
      await flush();

      // then
      expect(client.created.single.closed, isFalse);
      expect(listReceived.whereType<ChatMessageEvent>(), hasLength(1));
      await listListener.cancel();
    });

    test('Huỷ listener trong lúc chưa kết nối được → thôi thử kết nối lại', () {
      fakeAsync((async) {
        // given — mất mạng nên chưa lấy được token kết nối
        repo.failConnectToken = true;
        final listener = service
            .subscribeDm(_channel)
            .listen((_) {}, onError: (_) {});
        async.flushMicrotasks();
        expect(repo.connectTokenCalls, 1);

        // when — màn hình đóng trong lúc đang chờ thử lại
        unawaited(listener.cancel());
        async.elapse(const Duration(minutes: 1));

        // then
        expect(
          repo.connectTokenCalls,
          lessThanOrEqualTo(2),
          reason: 'listener đã huỷ không được giữ vòng thử kết nối chạy mãi',
        );
        expect(client.created, isEmpty);
      });
    });
  });

  // Khung chat hiện toast "Realtime lỗi" cho mọi lỗi tới listener, nên chỉ lỗi
  // làm subscription chết hẳn mới được đi qua — lỗi thư viện tự khắc phục thì
  // người dùng thấy toast mà tin nhắn vẫn chạy bình thường.
  group('Báo lỗi subscription cho listener', () {
    Future<List<Object>> errorsAfter(Object libraryError) async {
      final errors = <Object>[];
      final listener = service
          .subscribeDm(_channel)
          .listen((_) {}, onError: errors.add);
      await flush();
      client.created.single.emitError(libraryError);
      await flush();
      await listener.cancel();
      return errors;
    }

    test(
      'Mở lại app sau khi token kênh hết hạn (109) → không báo lỗi',
      () async {
        final tokenExpired = cent.SubscriptionSubscribeError(
          cent.Error.custom(109, 'token expired', false),
        );

        expect(await errorsAfter(tokenExpired), isEmpty);
      },
    );

    test(
      'Lấy token kênh hỏng vì mạng chưa kịp thông → không báo lỗi',
      () async {
        final tokenFetchFailed = cent.SubscriptionSubscribeError(
          TimeoutException('lấy token kênh quá lâu'),
        );

        expect(await errorsAfter(tokenFetchFailed), isEmpty);
      },
    );

    test('Làm mới token kênh hỏng tạm thời → không báo lỗi', () async {
      final refreshFailed = cent.SubscriptionRefreshError(
        cent.Error.custom(100, 'internal server error', true),
      );

      expect(await errorsAfter(refreshFailed), isEmpty);
    });

    test('Server từ chối hẳn (103 không có quyền) → báo lỗi', () async {
      final permissionDenied = cent.SubscriptionSubscribeError(
        cent.Error.custom(103, 'permission denied', false),
      );

      expect(await errorsAfter(permissionDenied), [same(permissionDenied)]);
    });
  });
}
