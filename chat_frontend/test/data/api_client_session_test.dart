import 'dart:async';
import 'dart:convert';

import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/message_repository.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/local_cache_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Mỗi request phải gắn với phiên đăng nhập đã gửi nó. Phản hồi về muộn —
/// sau khi người dùng đăng xuất hay chuyển tài khoản — không được chạm vào
/// phiên mới, không được gửi lại dưới danh nghĩa tài khoản mới, và không được
/// đổ dữ liệu của tài khoản cũ vào cache dùng chung.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Đổi tài khoản trong lúc request còn đang bay', () {
    for (final refreshStatus in [200, 401]) {
      test(
        'Refresh của A về muộn (HTTP $refreshStatus) sau khi đã chuyển sang B '
        '→ phiên B giữ nguyên',
        () async {
          // given — A gặp 401, đang chờ refresh thì người dùng chuyển sang B
          final storage = _FakeAuthStorage.signedInAs('A');
          final refreshStarted = Completer<void>();
          final refreshResponse = Completer<http.Response>();
          final api = _apiWith(storage, (request) async {
            if (_isRefresh(request)) {
              refreshStarted.complete();
              return refreshResponse.future;
            }
            return _unauthorized();
          });
          final pending = _settle(api.get('/api/me'));
          await refreshStarted.future;
          await storage.switchTo('B');

          // when
          refreshResponse.complete(
            refreshStatus == 200
                ? _tokenPair('new-token-A', 'new-refresh-A')
                : _unauthorized(),
          );
          await pending;

          // then
          expect(
            storage.token,
            'token-B',
            reason: 'refresh của A không được ghi đè B',
          );
          expect(storage.userId, 'B');
          expect(storage.refreshToken, 'refresh-B');
        },
      );
    }

    test(
      'Đổi tài khoản trong lúc refresh → request của A kết thúc như phản hồi '
      'phiên cũ, không gửi lại',
      () async {
        // given
        final storage = _FakeAuthStorage.signedInAs('A');
        final refreshStarted = Completer<void>();
        final refreshResponse = Completer<http.Response>();
        var requestCalls = 0;
        final api = _apiWith(storage, (request) async {
          if (_isRefresh(request)) {
            refreshStarted.complete();
            return refreshResponse.future;
          }
          requestCalls++;
          return _unauthorized();
        });
        final pending = _settle(api.get('/api/me'));
        await refreshStarted.future;
        await storage.switchTo('B');

        // when
        refreshResponse.complete(_tokenPair('new-token-A', 'new-refresh-A'));

        // then — không báo "phiên hết hạn" cho người đang dùng tài khoản B
        expect(await pending, isA<StaleSessionException>());
        expect(requestCalls, 1);
      },
    );

    test(
      'Tin của A trả 401 sau khi đã chuyển sang B → không gửi lại bằng token B',
      () async {
        // given
        final storage = _FakeAuthStorage.signedInAs('A');
        final firstResponse = Completer<http.Response>();
        final sentAuthorizations = <String?>[];
        final api = _apiWith(storage, (request) async {
          if (_isRefresh(request)) {
            return _tokenPair('new-token-B', 'new-refresh-B');
          }
          sentAuthorizations.add(request.headers['Authorization']);
          if (sentAuthorizations.length == 1) return firstResponse.future;
          return http.Response('{}', 200);
        });
        final pending = _settle(
          api.post(
            '/api/chat/dm/peer/messages',
            body: {'text': 'nháp riêng của A'},
          ),
        );
        await Future<void>.delayed(Duration.zero);
        await storage.switchTo('B');

        // when
        firstResponse.complete(_unauthorized());
        final outcome = await pending;

        // then
        expect(
          sentAuthorizations,
          ['Bearer token-A'],
          reason: 'nội dung của A không được gửi lại dưới danh nghĩa B',
        );
        expect(outcome, isA<StaleSessionException>());
      },
    );

    test(
      'Phản hồi thành công của A về sau khi đăng xuất → không trả dữ liệu',
      () async {
        final storage = _FakeAuthStorage.signedInAs('A');
        final response = Completer<http.Response>();
        final api = _apiWith(storage, (_) => response.future);
        final pending = _settle(api.get('/api/conversations'));
        await Future<void>.delayed(Duration.zero);

        await storage.clear();
        response.complete(http.Response('[{"id":"c_cua_A"}]', 200));

        expect(await pending, isA<StaleSessionException>());
      },
    );

    test(
      'Lịch sử chat của A về muộn sau khi chuyển sang B → không đổ vào cache dùng chung',
      () async {
        // given
        final storage = _FakeAuthStorage.signedInAs('A');
        final cache = LocalCacheService(useFallback: true);
        final response = Completer<http.Response>();
        final api = _apiWith(storage, (_) => response.future);
        final repository = MessageRepository(api, cache);
        final pending = _settle(repository.historyDm('peer-chung'));
        await Future<void>.delayed(Duration.zero);
        await cache.clearAll();
        await storage.switchTo('B');

        // when
        response.complete(
          _json({
            'items': [
              {
                'id': 'm_A',
                'from': 'A',
                'to': 'peer-chung',
                'text': 'lịch sử riêng của A',
                'ts': 1000,
              },
            ],
            'hasMore': false,
          }, 200),
        );
        final outcome = await pending;

        // then
        expect(outcome, isA<StaleSessionException>());
        expect(
          await cache.getMessages('peer-chung'),
          isEmpty,
          reason: 'B mở cùng hội thoại sẽ thấy ngay tin của A từ cache',
        );
      },
    );

    test(
      'Lời gọi không đính token (đăng nhập) không bị coi là của phiên cũ',
      () async {
        final storage = _FakeAuthStorage.signedInAs('A');
        final response = Completer<http.Response>();
        final api = _apiWith(storage, (_) => response.future);
        final pending = _settle(
          api.post('/api/auth/login', auth: false, body: {'username': 'b'}),
        );
        await Future<void>.delayed(Duration.zero);

        await storage.switchTo('B');
        response.complete(http.Response('{"token":"token-B"}', 200));

        expect(await pending, {'token': 'token-B'});
      },
    );
  });

  group('Làm mới token khi gặp 401', () {
    test('Refresh thành công → gửi lại đúng một lần bằng token mới', () async {
      final storage = _FakeAuthStorage.signedInAs('A');
      final sentAuthorizations = <String?>[];
      final api = _apiWith(storage, (request) async {
        if (_isRefresh(request)) {
          return _tokenPair('new-token-A', 'new-refresh-A');
        }
        sentAuthorizations.add(request.headers['Authorization']);
        return sentAuthorizations.length == 1
            ? _unauthorized()
            : http.Response('{"ok":true}', 200);
      });

      final result = await api.get('/api/me');

      expect(result, {'ok': true});
      expect(sentAuthorizations, ['Bearer token-A', 'Bearer new-token-A']);
      expect(storage.token, 'new-token-A');
      expect(storage.userId, 'A');
    });

    test('Gửi lại vẫn 401 → dừng, không refresh vòng lặp', () async {
      final storage = _FakeAuthStorage.signedInAs('A');
      var refreshCalls = 0;
      var requestCalls = 0;
      final api = _apiWith(storage, (request) async {
        if (_isRefresh(request)) {
          refreshCalls++;
          return _tokenPair(
            'new-token-$refreshCalls',
            'new-refresh-$refreshCalls',
          );
        }
        requestCalls++;
        return _unauthorized();
      });

      final outcome = await _settle(api.get('/api/me'));

      expect(
        outcome,
        isA<ApiException>().having((e) => e.status, 'status', 401),
      );
      expect(refreshCalls, 1);
      expect(requestCalls, 2);
    });

    test('Hai request cùng gặp 401 → chỉ refresh một lần', () async {
      final storage = _FakeAuthStorage.signedInAs('A');
      final refreshResponse = Completer<http.Response>();
      var refreshCalls = 0;
      final api = _apiWith(storage, (request) async {
        if (_isRefresh(request)) {
          refreshCalls++;
          return refreshResponse.future;
        }
        return request.headers['Authorization'] == 'Bearer token-A'
            ? _unauthorized()
            : http.Response('{}', 200);
      });

      final first = api.get('/api/a');
      final second = api.get('/api/b');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      refreshResponse.complete(_tokenPair('new-token-A', 'new-refresh-A'));

      await Future.wait([first, second]);
      expect(refreshCalls, 1);
    });

    test('Refresh mất mạng → giữ phiên để thử lại khi có mạng', () async {
      final storage = _FakeAuthStorage.signedInAs('A');
      final api = _apiWith(storage, (request) async {
        if (_isRefresh(request)) throw http.ClientException('mất mạng');
        return _unauthorized();
      });

      await _settle(api.get('/api/me'));

      expect(storage.token, 'token-A');
      expect(storage.refreshToken, 'refresh-A');
    });

    test(
      'Mất phản hồi refresh rồi mở lại app → gửi lại đúng token đang giữ, máy '
      'chủ (luật V83) cấp lại phiên, không bị đăng xuất',
      () async {
        // given — máy chủ giả làm đúng luật V83: nhớ token liền trước của phiên.
        // Lượt refresh đầu đã xoay vòng trên máy chủ nhưng phản hồi thất lạc.
        final storage = _FakeAuthStorage.signedInAs('A');
        var serverCurrent = 'refresh-A';
        String? serverPrevious;
        var loseNextResponse = true;
        final presentedTokens = <String>[];
        final api = _apiWith(storage, (request) async {
          if (_isRefresh(request)) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            final presented = body['refreshToken'] as String;
            presentedTokens.add(presented);
            final issued = 'refresh-${presentedTokens.length}';
            if (presented == serverCurrent) {
              serverPrevious = serverCurrent;
              serverCurrent = issued;
            } else if (presented == serverPrevious) {
              serverCurrent = issued;
            } else {
              return _unauthorized();
            }
            if (loseNextResponse) {
              loseNextResponse = false;
              throw http.ClientException('mất kết nối khi đang nhận phản hồi');
            }
            return _tokenPair('token-$issued', issued);
          }
          return request.headers['Authorization'] == 'Bearer token-A'
              ? _unauthorized()
              : http.Response('{"ok":true}', 200);
        });

        // when — lần mở đầu mất phản hồi, lần sau mở lại app
        await _settle(api.get('/api/me'));
        final result = await api.get('/api/me');

        // then
        expect(result, {'ok': true});
        expect(presentedTokens, [
          'refresh-A',
          'refresh-A',
        ], reason: 'máy gửi lại đúng token nó còn giữ');
        expect(storage.userId, 'A', reason: 'không bị đăng xuất');
        expect(storage.refreshToken, serverCurrent);
      },
    );

    test('Refresh gặp 503 → giữ phiên', () async {
      final storage = _FakeAuthStorage.signedInAs('A');
      final api = _apiWith(storage, (request) async {
        if (_isRefresh(request)) return _json({'error': 'UNAVAILABLE'}, 503);
        return _unauthorized();
      });

      await _settle(api.get('/api/me'));

      expect(storage.token, 'token-A');
    });

    test('Máy chủ từ chối refresh token (401) → xoá phiên như trước', () async {
      final storage = _FakeAuthStorage.signedInAs('A');
      final api = _apiWith(storage, (_) async => _unauthorized());

      await _settle(api.get('/api/me'));

      expect(storage.token, isNull);
      expect(storage.userId, isNull);
    });
  });

  group('Phiên bị máy chủ thu hồi (403 SESSION_REVOKED)', () {
    setUp(() => sessionEndedNotice.value = null);
    tearDown(() => sessionEndedNotice.value = null);

    test('Mật khẩu bị đổi trên máy khác → báo phiên kết thúc kèm lý do và thời '
        'điểm, không gửi lại', () async {
      final storage = _FakeAuthStorage.signedInAs('A');
      var requestCalls = 0;
      final api = _apiWith(storage, (_) async {
        requestCalls++;
        return _sessionRevoked();
      });

      await _settle(api.get('/api/conversations'));

      final notice = sessionEndedNotice.value;
      expect(notice?.reason, SessionEndedReason.sessionRevoked);
      expect(notice?.revocationCause, SessionRevocationCause.passwordChanged);
      expect(notice?.revokedAt, DateTime.utc(2026, 9, 24, 7, 32));
      expect(requestCalls, 1);
    });

    test(
      'Bị máy khác đẩy ra vì vượt giới hạn thiết bị → báo phiên kết thúc với '
      'lý do deviceLimitReached',
      () async {
        final storage = _FakeAuthStorage.signedInAs('A');
        final api = _apiWith(
          storage,
          (_) async => _json({
            'error': sessionRevokedErrorCode,
            'message':
                'Tài khoản của bạn vừa đăng nhập trên một thiết bị khác.',
            'revocationReason': 'DEVICE_LIMIT_REACHED',
            'revokedAt': '2026-09-28T02:15:00Z',
          }, 403),
        );

        await _settle(api.get('/api/conversations'));

        final notice = sessionEndedNotice.value;
        expect(notice?.reason, SessionEndedReason.sessionRevoked);
        expect(
          notice?.revocationCause,
          SessionRevocationCause.deviceLimitReached,
        );
      },
    );

    test('Chính máy này đang đổi mật khẩu → request mang token cũ chờ đổi xong '
        'rồi gửi lại bằng token mới, không tự đăng xuất', () async {
      // given — lời gọi đổi mật khẩu đang bay; request khác mang token cũ bị 403
      final storage = _FakeAuthStorage.signedInAs('A');
      final changePasswordReturned = Completer<void>();
      final sentAuthorizations = <String?>[];
      final api = _apiWith(storage, (request) async {
        sentAuthorizations.add(request.headers['Authorization']);
        return request.headers['Authorization'] == 'Bearer token-A'
            ? _sessionRevoked()
            : http.Response('{}', 200);
      });
      final rotation = api.rotateCredentials(() async {
        await changePasswordReturned.future;
        await storage.save(
          token: 'token-A2',
          userId: 'A',
          username: 'name-A',
          refreshToken: 'refresh-A2',
        );
      });
      final pending = _settle(api.get('/api/conversations'));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(
        sentAuthorizations,
        ['Bearer token-A'],
        reason: 'chưa có token mới thì phải chờ, không gửi lại ngay',
      );

      // when — phản hồi đổi mật khẩu về, máy lưu phiên mới
      changePasswordReturned.complete();
      await rotation;

      // then
      expect(await pending, isA<Map<String, dynamic>>());
      expect(sentAuthorizations, ['Bearer token-A', 'Bearer token-A2']);
      expect(sessionEndedNotice.value, isNull);
    });

    test(
      'Phản hồi 403 của token cũ về sau khi đổi mật khẩu xong → gửi lại bằng '
      'token mới',
      () async {
        // given — request gửi bằng token cũ, phản hồi của nó về muộn
        final storage = _FakeAuthStorage.signedInAs('A');
        final lateResponse = Completer<http.Response>();
        final sentAuthorizations = <String?>[];
        final api = _apiWith(storage, (request) async {
          sentAuthorizations.add(request.headers['Authorization']);
          return sentAuthorizations.length == 1
              ? lateResponse.future
              : http.Response('{}', 200);
        });
        final pending = _settle(api.get('/api/conversations'));
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await api.rotateCredentials(
          () => storage.save(
            token: 'token-A2',
            userId: 'A',
            username: 'name-A',
            refreshToken: 'refresh-A2',
          ),
        );

        // when
        lateResponse.complete(_sessionRevoked());

        // then
        expect(await pending, isA<Map<String, dynamic>>());
        expect(sentAuthorizations.last, 'Bearer token-A2');
        expect(sessionEndedNotice.value, isNull);
      },
    );

    test('Token mới cũng đã bị thu hồi → báo phiên kết thúc sau đúng một lần '
        'gửi lại', () async {
      // given — máy này đang đổi mật khẩu, nhưng admin cũng vừa đặt lại nên
      // cả token cũ lẫn token mới đều đã chết
      final storage = _FakeAuthStorage.signedInAs('A');
      final changePasswordReturned = Completer<void>();
      var requestCalls = 0;
      final api = _apiWith(storage, (_) async {
        requestCalls++;
        return _sessionRevoked();
      });
      final rotation = api.rotateCredentials(() async {
        await changePasswordReturned.future;
        await storage.save(
          token: 'token-A2',
          userId: 'A',
          username: 'name-A',
          refreshToken: 'refresh-A2',
        );
      });
      final pending = _settle(api.get('/api/conversations'));
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // when
      changePasswordReturned.complete();
      await rotation;
      await pending;

      // then
      expect(requestCalls, 2, reason: 'gửi lại tối đa một lần');
      expect(
        sessionEndedNotice.value?.reason,
        SessionEndedReason.sessionRevoked,
      );
    });
  });
}

ApiClient _apiWith(
  AuthStorage storage,
  Future<http.Response> Function(http.Request request) handler,
) {
  final client = MockClient(handler);
  addTearDown(client.close);
  return http.runWithClient(() => ApiClient(storage), () => client);
}

/// Chờ một lời gọi xong, trả kết quả hoặc lỗi — để test so sánh cả hai.
Future<Object?> _settle(Future<Object?> call) =>
    call.then<Object?>((value) => value, onError: (Object error) => error);

bool _isRefresh(http.Request request) =>
    request.url.path == '/api/auth/refresh';

http.Response _sessionRevoked() => _json({
  'error': sessionRevokedErrorCode,
  'message':
      'Mật khẩu tài khoản vừa được đổi nên thiết bị này đã bị đăng xuất.',
  'revocationReason': 'PASSWORD_CHANGED',
  'revokedAt': '2026-09-24T07:32:00Z',
}, 403);

http.Response _unauthorized() =>
    _json({'error': 'UNAUTHENTICATED', 'message': 'hết hạn'}, 401);

/// `http.Response(String)` mã hoá Latin-1 nên không chứa được tiếng Việt.
http.Response _json(Object body, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

http.Response _tokenPair(String token, String refreshToken) => http.Response(
  jsonEncode({'token': token, 'refreshToken': refreshToken}),
  200,
);

class _FakeAuthStorage extends AuthStorage {
  _FakeAuthStorage.signedInAs(String account)
    : token = 'token-$account',
      refreshToken = 'refresh-$account',
      userId = account,
      username = 'name-$account';

  String? token;
  String? refreshToken;
  String? userId;
  String? username;

  @override
  Future<String?> readToken() async => token;
  @override
  Future<String?> readRefreshToken() async => refreshToken;
  @override
  Future<String?> readUserId() async => userId;
  @override
  Future<String?> readUsername() async => username;

  @override
  Future<void> save({
    required String token,
    required String userId,
    required String username,
    String? refreshToken,
  }) async {
    this.token = token;
    this.refreshToken = refreshToken;
    this.userId = userId;
    this.username = username;
  }

  @override
  Future<void> clear() async {
    token = refreshToken = userId = username = null;
  }

  Future<void> switchTo(String account) async {
    await clear();
    await save(
      token: 'token-$account',
      userId: account,
      username: 'name-$account',
      refreshToken: 'refresh-$account',
    );
  }
}
