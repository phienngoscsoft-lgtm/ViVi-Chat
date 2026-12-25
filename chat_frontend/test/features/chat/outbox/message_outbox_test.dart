import 'dart:async';
import 'dart:math';

import 'package:chat_frontend/data/api_client.dart';
import 'package:chat_frontend/data/models/attachment.dart';
import 'package:chat_frontend/data/models/location_ref.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/outbox/outbox_blob_store.dart';
import 'package:chat_frontend/data/outbox/outbox_entry.dart';
import 'package:chat_frontend/data/outbox/outbox_store.dart';
import 'package:chat_frontend/features/chat/outbox/message_outbox.dart';
import 'package:chat_frontend/features/chat/outbox/outbox_dispatcher.dart';
import 'package:chat_frontend/features/chat/outbox/outbox_message_mapper.dart';
import 'package:chat_frontend/features/chat/outbox/outbox_retry_policy.dart';
import 'package:chat_frontend/features/chat/outbox/send_failure_classifier.dart';
import 'package:chat_frontend/features/chat/state/message_timeline_order.dart';
import 'package:chat_frontend/services/auth_storage.dart';
import 'package:chat_frontend/services/local_cache_service.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _dmPeer = OutboxTarget(OutboxTargetKind.dm, 'u_peer');
const _room = OutboxTarget(OutboxTargetKind.room, 'r_team');
final _startTime = DateTime(2026, 9, 13, 8);

/// Kho giữ nguyên dữ liệu giữa các lần "mở app" (ProviderContainer mới).
class _PersistentStorage extends OutboxStorage {
  final Map<String, OutboxAccountStores> _byAccount = {};

  _PersistentStorage() : super(LocalCacheService(useFallback: true));

  @override
  Future<OutboxAccountStores> openForAccount(String accountId) async =>
      _byAccount.putIfAbsent(
        accountId,
        () => OutboxAccountStores(
          accountId: accountId,
          entries: InMemoryOutboxStore(),
          blobs: OutboxBlobStore.inMemory(),
        ),
      );
}

/// Dispatcher giả: mỗi lần gửi lấy kết quả kế tiếp từ kịch bản của hội thoại.
class _ScriptedDispatcher implements OutboxDispatcher {
  final List<String> sentTexts = [];
  final List<String> uploadedFiles = [];
  final Map<String, List<Object>> _failuresByText = {};
  final Map<String, Completer<void>> _gates = {};

  void failNext(String text, Object error) =>
      _failuresByText.putIfAbsent(text, () => []).add(error);

  /// Giữ lần gửi [text] treo tới khi test mở cổng.
  Completer<void> hold(String text) => _gates[text] = Completer<void>();

  @override
  Future<ChatMessage> send(
    OutboxEntry entry, {
    required OutboxBlobStore blobs,
    required Future<void> Function(Attachment uploaded) onAttachmentReady,
    required void Function(double progress) onUploadProgress,
  }) async {
    final text = entry.payload.text;
    final gate = _gates.remove(text);
    if (gate != null) await gate.future;
    var attachment = entry.payload.attachment;
    if (entry.payload.needsAttachmentPreparation) {
      final file = entry.payload.pendingFile!;
      if (await blobs.get(file.blobKey) == null) {
        throw const OutboxLocalFileMissingException();
      }
      uploadedFiles.add(file.name);
      onUploadProgress(1);
      attachment = Attachment(
        id: 'a_${file.name}',
        url: 'u',
        mime: file.mime,
        size: 1,
      );
      await onAttachmentReady(attachment);
    }
    final failures = _failuresByText[text];
    if (failures != null && failures.isNotEmpty) throw failures.removeAt(0);
    sentTexts.add(text);
    return ChatMessage(
      id: 'm_$text',
      from: 'u_me',
      to: entry.target.conversationId,
      text: text,
      ts: 1,
      clientMessageId: entry.clientMessageId,
      attachment: attachment,
    );
  }

  @override
  Future<void> afterDelivered(OutboxEntry entry, ChatMessage delivered) async {}
}

class _Harness {
  final FakeAsync async;
  final _PersistentStorage storage;
  final _ScriptedDispatcher dispatcher;
  final StreamController<void> triggers = StreamController<void>.broadcast();
  final StateProvider<String?> account = StateProvider<String?>((_) => 'u_me');
  late final ProviderContainer container;
  final List<OutboxDelivery> deliveries = [];

  _Harness(
    this.async, {
    _PersistentStorage? storage,
    _ScriptedDispatcher? dispatcher,
  }) : storage = storage ?? _PersistentStorage(),
       dispatcher = dispatcher ?? _ScriptedDispatcher() {
    container = ProviderContainer(
      overrides: [
        currentAccountIdProvider.overrideWith((ref) => ref.watch(account)),
        outboxStorageProvider.overrideWithValue(this.storage),
        outboxDispatcherProvider.overrideWithValue(this.dispatcher),
        outboxRetryTriggersProvider.overrideWithValue(triggers.stream),
        outboxRetryPolicyProvider.overrideWithValue(
          OutboxRetryPolicy(random: Random(1)),
        ),
        outboxClockProvider.overrideWithValue(
          () => _startTime.add(async.elapsed),
        ),
      ],
    );
    outbox.deliveries.listen(deliveries.add);
    settle();
  }

  MessageOutbox get outbox => container.read(messageOutboxProvider.notifier);
  OutboxSnapshot get snapshot => container.read(messageOutboxProvider);

  void settle() => async.flushMicrotasks();

  OutboxEntry enqueueText(
    String text, {
    OutboxTarget target = _dmPeer,
    OutboxPayload? payload,
    PendingFileDraft? file,
  }) {
    late OutboxEntry entry;
    outbox
        .enqueue(
          OutboxDraft(
            target: target,
            chatId: target.conversationId,
            payload: payload ?? OutboxPayload(text: text),
            file: file,
          ),
        )
        .then((value) => entry = value);
    settle();
    return entry;
  }

  List<OutboxEntry> entries([OutboxTarget target = _dmPeer]) =>
      snapshot.entriesFor(target);

  void dispose() {
    container.dispose();
    triggers.close();
  }
}

void _run(void Function(_Harness harness) body) {
  fakeAsync((async) {
    final harness = _Harness(async);
    body(harness);
    harness.dispose();
  });
}

final _networkDown = ApiException(0, 'NETWORK', 'offline');
final _forbidden = ApiException(
  403,
  'FORBIDDEN',
  'Bạn không còn là thành viên nhóm',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('US1 — tự gửi, giữ thứ tự', () {
    test('Gửi 3 tin theo đúng thứ tự bấm (FR-011)', () {
      _run((h) {
        h.enqueueText('A');
        h.enqueueText('B');
        h.enqueueText('C');

        h.settle();

        expect(h.dispatcher.sentTexts, ['A', 'B', 'C']);
        expect(h.entries(), isEmpty);
        expect(h.deliveries.map((d) => d.message.text), ['A', 'B', 'C']);
      });
    });

    test(
      'Nhiều tin vào hàng cùng một mili giây → vẫn hiện đúng thứ tự bấm',
      () {
        _run((h) {
          // given — tin đầu lỗi mạng nên cả lượt còn nằm chờ; đồng hồ đứng yên
          h.dispatcher.failNext('0', _networkDown);
          final texts = [for (var i = 0; i < 10; i++) '$i'];
          texts.forEach(h.enqueueText);

          // when
          final shown = [
            for (final entry in h.entries())
              toPendingChatMessage(entry, 'u_me'),
          ]..sort(compareTimelineOrder);

          // then
          expect(shown.map((message) => message.text), texts);
        });
      },
    );

    test('Tin đầu lỗi mạng thì tin sau KHÔNG vượt lên trước (FR-011)', () {
      _run((h) {
        h.dispatcher.failNext('A', _networkDown);
        h.enqueueText('A');
        h.enqueueText('B');

        expect(h.dispatcher.sentTexts, isEmpty);
        expect(h.entries().first.state, OutboxEntryState.waiting);

        h.async.elapse(const Duration(seconds: 3));

        expect(h.dispatcher.sentTexts, ['A', 'B']);
      });
    });

    test('Có mạng lại thì gửi ngay, không đợi hết giãn cách (FR-007)', () {
      _run((h) {
        h.dispatcher.failNext('A', _networkDown);
        h.dispatcher.failNext('A', _networkDown);
        h.enqueueText('A');
        h.async.elapse(const Duration(seconds: 3)); // lần 2 lỗi → đợi ~4s

        h.triggers.add(null);
        h.settle();

        expect(h.dispatcher.sentTexts, ['A']);
      });
    });

    test(
      'Server từ chối → gửi lỗi kèm lý do, tin sau vẫn đi (FR-008, FR-012)',
      () {
        _run((h) {
          h.dispatcher.failNext('A', _forbidden);
          h.enqueueText('A');
          h.enqueueText('B');

          final failed = h.entries().single;
          expect(h.dispatcher.sentTexts, ['B']);
          expect(failed.payload.text, 'A');
          expect(failed.state, OutboxEntryState.failed);
          expect(failed.failureMessage, 'Bạn không còn là thành viên nhóm');
        });
      },
    );

    test('Không gửi được trong 24 giờ → gửi lỗi EXPIRED (FR-009)', () {
      _run((h) {
        for (var i = 0; i < 2000; i++) {
          h.dispatcher.failNext('A', _networkDown);
        }
        h.enqueueText('A');

        h.async.elapse(const Duration(hours: 24, minutes: 2));

        final entry = h.entries().single;
        expect(entry.state, OutboxEntryState.failed);
        expect(entry.failureCode, expiredCode);
      });
    });

    test('Mở lại app: tin chưa gửi xong được gửi tiếp (FR-002, FR-004)', () {
      fakeAsync((async) {
        final storage = _PersistentStorage();
        final firstRun = _Harness(async, storage: storage);
        firstRun.dispatcher.hold('A');
        firstRun.enqueueText('A');
        firstRun.dispose(); // app bị đóng giữa lúc gửi

        final secondRun = _Harness(async, storage: storage);
        secondRun.settle();

        expect(secondRun.dispatcher.sentTexts, ['A']);
        secondRun.dispose();
      });
    });

    test('Hai hội thoại không chặn nhau (FR-013)', () {
      _run((h) {
        h.dispatcher.failNext('dm', _networkDown);
        h.enqueueText('dm');
        h.enqueueText('room', target: _room);

        expect(h.dispatcher.sentTexts, ['room']);
      });
    });

    test('Chưa có tài khoản thì không gửi gì (FR-005)', () {
      _run((h) {
        h.container.read(h.account.notifier).state = null;
        h.settle();

        Object? error;
        h.outbox
            .enqueue(
              const OutboxDraft(
                target: _dmPeer,
                chatId: 'u_peer',
                payload: OutboxPayload(text: 'x'),
              ),
            )
            .then<void>((_) {}, onError: (Object e) => error = e);
        h.settle();

        expect(error, isA<StateError>());
        expect(h.dispatcher.sentTexts, isEmpty);
      });
    });
  });

  group('US2 — Gửi lại / Xoá', () {
    test(
      'Gửi lại giữ đủ vị trí, nhắc tên, trích dẫn và xếp cuối hàng (FR-015, FR-016)',
      () {
        _run((h) {
          h.dispatcher.failNext('A', _forbidden);
          const payload = OutboxPayload(
            text: 'A',
            replyToMessageId: 'm_parent',
            location: LocationRef(latitude: 1, longitude: 2),
            mentionedUserIds: ['u_2'],
            mentionsAll: true,
          );
          final original = h.enqueueText('A', target: _room, payload: payload);
          h.async.elapse(const Duration(minutes: 5));

          h.outbox.retry(original.clientMessageId);
          h.settle();

          expect(h.dispatcher.sentTexts, ['A']);
          expect(h.entries(_room), isEmpty);
          expect(h.deliveries.single.clientMessageId, original.clientMessageId);
        });
      },
    );

    test('Gửi lại đặt lại số lần thử và mốc 24 giờ', () {
      _run((h) {
        h.dispatcher.failNext('A', _forbidden);
        h.dispatcher.failNext('A', _networkDown);
        final original = h.enqueueText('A');
        h.async.elapse(const Duration(hours: 1));

        h.outbox.retry(original.clientMessageId);
        h.settle();

        final requeued = h.entries().single;
        expect(requeued.state, OutboxEntryState.waiting);
        expect(requeued.attempts, 1);
        expect(requeued.sequence, greaterThan(original.sequence));
        expect(
          requeued.windowStartedAt,
          _startTime.add(const Duration(hours: 1)).millisecondsSinceEpoch,
        );
      });
    });

    test('Xoá tin lỗi thì không bao giờ gửi đi nữa (FR-017)', () {
      _run((h) {
        h.dispatcher.failNext('A', _forbidden);
        final entry = h.enqueueText('A');

        h.outbox.discard(entry.clientMessageId);
        h.settle();
        h.outbox.retry(entry.clientMessageId);
        h.async.elapse(const Duration(minutes: 1));

        expect(h.entries(), isEmpty);
        expect(h.dispatcher.sentTexts, isEmpty);
      });
    });

    test('Xoá tin đang chờ mạng thì huỷ gửi (FR-017)', () {
      _run((h) {
        h.dispatcher.failNext('A', _networkDown);
        final entry = h.enqueueText('A');

        h.outbox.discard(entry.clientMessageId);
        h.async.elapse(const Duration(minutes: 1));

        expect(h.dispatcher.sentTexts, isEmpty);
      });
    });

    test('Xoá đúng lúc đang gửi mà server đã nhận → tin coi như đã gửi', () {
      _run((h) {
        final gate = h.dispatcher.hold('A');
        final entry = h.enqueueText('A');

        h.outbox.discard(entry.clientMessageId);
        h.settle();
        expect(h.entries(), isEmpty, reason: 'ẩn ngay khỏi khung chat');

        gate.complete();
        h.settle();

        expect(h.deliveries.single.clientMessageId, entry.clientMessageId);
      });
    });

    test('Nhận tin kẹt từ cache bản cũ ở trạng thái lỗi', () {
      _run((h) {
        final legacy = ChatMessage(
          id: 'temp_1',
          from: 'u_me',
          to: 'u_peer',
          text: 'tin cũ',
          ts: 5,
          clientMessageId: 'temp_1',
          status: MessageStatus.sending,
        );
        late bool adopted;
        h.outbox
            .adoptLegacyUnsent(_dmPeer, 'u_peer', legacy)
            .then((v) => adopted = v);
        h.settle();

        expect(adopted, isTrue);
        expect(h.entries().single.state, OutboxEntryState.failed);
        expect(h.dispatcher.sentTexts, isEmpty);
      });
    });

    test('Tin cũ có tệp chưa từng tải lên thì không nhận được', () {
      _run((h) {
        const legacy = ChatMessage(
          id: 'temp_2',
          from: 'u_me',
          to: 'u_peer',
          text: '',
          ts: 5,
          attachment: Attachment(url: '', mime: 'image/png', size: 1),
          status: MessageStatus.failed,
        );
        late bool adopted;
        h.outbox
            .adoptLegacyUnsent(_dmPeer, 'u_peer', legacy)
            .then((v) => adopted = v);
        h.settle();

        expect(adopted, isFalse);
      });
    });
  });

  group('US3 — ảnh, tệp', () {
    PendingFileDraft photo(String name) => PendingFileDraft(
      name: name,
      mime: 'image/jpeg',
      bytes: Uint8List.fromList([1, 2, 3]),
    );

    test(
      'Tệp tải lên xong nhưng gửi tin lỗi thì lần sau không tải lại (FR-022)',
      () {
        _run((h) {
          h.dispatcher.failNext('caption', _networkDown);
          h.enqueueText('caption', file: photo('a.jpg'));

          h.async.elapse(const Duration(seconds: 3));

          expect(h.dispatcher.uploadedFiles, ['a.jpg']);
          expect(h.dispatcher.sentTexts, ['caption']);
        });
      },
    );

    test('Ảnh xem trước đọc được từ kho tệp trong lúc chờ', () {
      _run((h) {
        h.dispatcher.failNext('p', _networkDown);
        final entry = h.enqueueText('p', file: photo('p.jpg'));

        Uint8List? preview;
        h.outbox.previewBytesOf(entry.clientMessageId).then((b) => preview = b);
        h.settle();

        expect(preview, [1, 2, 3]);
      });
    });

    test('Gửi xong thì bản tệp giữ trên máy bị dọn (FR-019)', () {
      fakeAsync((async) {
        final storage = _PersistentStorage();
        final h = _Harness(async, storage: storage);
        final entry = h.enqueueText('p', file: photo('p.jpg'));
        h.settle();

        Uint8List? leftover = Uint8List(0);
        storage._byAccount['u_me']!.blobs
            .get(entry.payload.pendingFile!.blobKey)
            .then((b) => leftover = b);
        h.settle();

        expect(leftover, isNull);
        h.dispose();
      });
    });

    test('Mất bản tệp trên máy → gửi lỗi LOCAL_FILE_MISSING (FR-021)', () {
      fakeAsync((async) {
        final storage = _PersistentStorage();
        final h = _Harness(async, storage: storage);
        h.dispatcher.hold('p');
        final entry = h.enqueueText('p', file: photo('p.jpg'));
        storage._byAccount['u_me']!.blobs.delete(
          entry.payload.pendingFile!.blobKey,
        );
        h.settle();

        h.dispatcher._gates.clear();
        h.dispose();

        final reopened = _Harness(async, storage: storage);
        reopened.settle();

        final failed = reopened.entries().single;
        expect(failed.state, OutboxEntryState.failed);
        expect(failed.failureCode, localFileMissingCode);
        reopened.dispose();
      });
    });
  });
}
