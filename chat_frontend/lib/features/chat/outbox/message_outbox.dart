import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/diag_log.dart';
import '../../../core/utils/focus_tracker.dart';
import '../../../data/api_client.dart';
import '../../../data/models/message.dart';
import '../../../data/outbox/outbox_entry.dart';
import '../../../data/outbox/outbox_store.dart';
import '../../../services/auth_storage.dart';
import '../../../services/device_network_status.dart';
import '../media/image_dimensions.dart';
import 'outbox_dispatcher.dart';
import 'outbox_retry_policy.dart';
import 'send_failure_classifier.dart';
import '../../../core/l10n/current_l10n.dart';

/// Tin người dùng vừa soạn, trước khi vào hàng đợi.
class OutboxDraft {
  final OutboxTarget target;
  final String chatId;
  final OutboxPayload payload;
  final PendingFileDraft? file;

  const OutboxDraft({
    required this.target,
    required this.chatId,
    required this.payload,
    this.file,
  });
}

/// Tệp chưa tải lên, kèm bytes — hàng đợi cất bytes vào kho blob.
class PendingFileDraft {
  final String name;
  final String mime;
  final Uint8List bytes;
  final int? width;
  final int? height;
  final int? durationMs;

  const PendingFileDraft({
    required this.name,
    required this.mime,
    required this.bytes,
    this.width,
    this.height,
    this.durationMs,
  });
}

/// Ảnh chụp hàng đợi cho UI.
class OutboxSnapshot {
  /// Theo `conversationKey`, đã sắp theo sequence. Không gồm mục đang chờ huỷ.
  final Map<String, List<OutboxEntry>> entriesByConversation;

  /// clientMessageId → tiến trình tải lên 0..1.
  final Map<String, double> uploadProgress;

  const OutboxSnapshot({
    this.entriesByConversation = const {},
    this.uploadProgress = const {},
  });

  List<OutboxEntry> entriesFor(OutboxTarget target) =>
      entriesByConversation[target.conversationKey] ?? const [];

  OutboxEntry? entryOf(String clientMessageId) {
    for (final entries in entriesByConversation.values) {
      for (final entry in entries) {
        if (entry.clientMessageId == clientMessageId) return entry;
      }
    }
    return null;
  }
}

/// Tin đã được server xác nhận — màn chat thay bản tạm bằng tin thật.
class OutboxDelivery {
  final String clientMessageId;
  final String chatId;
  final OutboxTarget target;
  final ChatMessage message;

  const OutboxDelivery({
    required this.clientMessageId,
    required this.chatId,
    required this.target,
    required this.message,
  });
}

/// Nhịp "có thể đã có mạng lại": mạng thiết bị đổi, hoặc một request bất kỳ
/// vừa tới được server sau khi hỏng. Tách provider để test bơm nhịp giả.
final outboxRetryTriggersProvider = Provider<Stream<void>>((ref) {
  final controller = StreamController<void>.broadcast();
  final networkSubscription = DeviceNetworkStatus().changes.listen(
    (_) => controller.add(null),
    onError: (_) {},
  );
  bool? lastReachable;
  void onReachability() {
    final reachable = serverReachabilitySignal.value?.reachable;
    if (reachable == true && lastReachable == false) controller.add(null);
    lastReachable = reachable;
  }

  serverReachabilitySignal.addListener(onReachability);
  ref.onDispose(() {
    networkSubscription.cancel();
    serverReachabilitySignal.removeListener(onReachability);
    controller.close();
  });
  return controller.stream;
});

final outboxRetryPolicyProvider = Provider<OutboxRetryPolicy>(
  (ref) => OutboxRetryPolicy(),
);

final outboxClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Ngưỡng báo tiến trình tải lên — tránh dựng lại khung chat mỗi chunk 64KB.
const _progressReportStep = 0.05;
const _legacyFailureCode = 'LEGACY_UNSENT';
const _clientIdRandomBound = 0x7fffffff;
String get _legacyFailureMessage => currentL10n().outboxLegacyFailure;

/// Feature 033 — Hàng đợi gửi tin tin cậy.
///
/// Mọi tin soạn trong khung chat vào đây, được lưu bền rồi gửi tuần tự theo
/// từng hội thoại; lỗi tạm thời tự thử lại có giãn cách, lỗi vĩnh viễn chờ
/// người dùng Gửi lại / Xoá. Sống ngoài màn chat nên đóng hội thoại vẫn gửi tiếp.
class MessageOutbox extends Notifier<OutboxSnapshot> {
  OutboxAccountStores? _stores;
  Future<void> _ready = Future.value();

  /// Tăng mỗi lần đổi tài khoản / dựng lại: vòng gửi của "đời" cũ tự dừng. Notifier
  /// bị Riverpod tái dùng khi rebuild nên không dựa vào cờ dispose được.
  int _generation = 0;

  final Map<String, OutboxEntry> _entries = {};
  final Map<String, double> _progress = {};
  final Set<String> _drainingConversations = {};
  final Set<String> _cancelRequested = {};
  final Map<String, Timer> _retryTimers = {};
  // `sync`: màn chat phải thay bản tạm bằng tin thật TRƯỚC khi mục rời hàng đợi,
  // nếu không bong bóng bị gỡ rồi mới hiện lại (nháy, nhảy vị trí cuộn).
  final StreamController<OutboxDelivery> _deliveries =
      StreamController<OutboxDelivery>.broadcast(sync: true);

  Stream<OutboxDelivery> get deliveries => _deliveries.stream;

  DateTime get _now => ref.read(outboxClockProvider)();

  int _lastComposedAtMs = 0;

  /// Mốc soạn cho tin vừa vào hàng, luôn lớn hơn mốc của tin trước.
  ///
  /// Khung chat xếp tin chờ gửi theo mốc này. Nhiều ảnh gửi một lượt hay rơi vào
  /// cùng một mili giây; trùng mốc thì thứ tự thành ngẫu nhiên và ảnh mang lời
  /// nhắn có thể nằm sau các ảnh khác.
  int _nextComposedAtMs() => _lastComposedAtMs = max(
    _now.millisecondsSinceEpoch,
    _lastComposedAtMs + 1,
  );
  OutboxRetryPolicy get _policy => ref.read(outboxRetryPolicyProvider);
  OutboxDispatcher get _dispatcher => ref.read(outboxDispatcherProvider);

  @override
  OutboxSnapshot build() {
    final accountId = ref.watch(currentAccountIdProvider);
    final generation = ++_generation;
    _resetForNewGeneration();

    ref.listen<AppLifecycleState>(focusTrackerProvider, (previous, next) {
      if (next == AppLifecycleState.resumed) retryNow();
    });
    final triggerSubscription = ref
        .watch(outboxRetryTriggersProvider)
        .listen((_) => retryNow());
    ref.onDispose(triggerSubscription.cancel);

    if (accountId != null) {
      _ready = _openAccount(accountId, generation);
    }
    return const OutboxSnapshot();
  }

  void _resetForNewGeneration() {
    for (final timer in _retryTimers.values) {
      timer.cancel();
    }
    _retryTimers.clear();
    _entries.clear();
    _progress.clear();
    _drainingConversations.clear();
    _cancelRequested.clear();
    final previousStores = _stores;
    _stores = null;
    _ready = Future.value();
    if (previousStores != null) {
      // Đăng xuất đã xoá box khỏi đĩa trước đó — đóng lại box đã xoá thì bỏ qua.
      unawaited(previousStores.close().catchError((Object _) {}));
    }
  }

  Future<void> _openAccount(String accountId, int generation) async {
    final stores = await ref
        .read(outboxStorageProvider)
        .openForAccount(accountId);
    if (generation != _generation) {
      await stores.close();
      return;
    }
    _stores = stores;
    for (final entry in await stores.entries.loadAll()) {
      _entries[entry.clientMessageId] = await _expireIfNeeded(entry);
    }
    _log('nạp ${_entries.length} mục');
    _publish();
    _kickAllConversations();
  }

  // ---------------------------------------------------------------------------
  // API cho màn chat
  // ---------------------------------------------------------------------------

  /// Đưa tin vào hàng đợi; trả về ngay khi đã lưu bền, không chờ server.
  Future<OutboxEntry> enqueue(OutboxDraft draft) async {
    await _ready;
    final stores = _requireStores();
    final clientMessageId = _newClientMessageId();
    final composedAt = _nextComposedAtMs();
    var payload = draft.payload;
    final file = draft.file;
    if (file != null) {
      await stores.blobs.put(clientMessageId, file.bytes);
      payload = _withPendingFile(payload, file, clientMessageId);
    }
    final entry = OutboxEntry(
      clientMessageId: clientMessageId,
      accountId: stores.accountId,
      target: draft.target,
      chatId: draft.chatId,
      sequence: await stores.entries.nextSequence(),
      createdAt: composedAt,
      windowStartedAt: composedAt,
      payload: payload,
    );
    await _save(entry);
    _log('vào hàng', entry);
    _kick(entry.target.conversationKey);
    return entry;
  }

  /// FR-016 — đưa tin lỗi về cuối hàng với hạn 24 giờ mới.
  Future<void> retry(String clientMessageId) async {
    await _ready;
    final stores = _stores;
    final entry = _entries[clientMessageId];
    if (stores == null || entry == null || !entry.isFailed) return;
    final requeued = entry.copyWith(
      sequence: await stores.entries.nextSequence(),
      windowStartedAt: _nextComposedAtMs(),
      state: OutboxEntryState.queued,
      attempts: 0,
      nextAttemptAt: () => null,
      failureCode: () => null,
      failureMessage: () => null,
    );
    await _save(requeued);
    _log('gửi lại bằng tay', requeued);
    _kick(requeued.target.conversationKey);
  }

  /// FR-017 — huỷ tin chưa được server xác nhận.
  ///
  /// Tin đang gửi dở: ẩn ngay khỏi UI, chờ kết quả — server đã nhận thì tin coi
  /// như đã gửi (phát [deliveries]), chưa nhận thì bỏ hẳn.
  Future<void> discard(String clientMessageId) async {
    await _ready;
    final entry = _entries[clientMessageId];
    if (entry == null) return;
    if (entry.state == OutboxEntryState.sending) {
      _cancelRequested.add(clientMessageId);
      _publish();
      return;
    }
    await _remove(entry);
    _log('xoá', entry);
  }

  /// Thử ngay mọi tin đang đợi giãn cách (mạng có lại, app về tiền cảnh).
  void retryNow() {
    for (final entry in _entries.values.toList()) {
      if (entry.state == OutboxEntryState.waiting) {
        _entries[entry.clientMessageId] = entry.copyWith(
          nextAttemptAt: () => null,
        );
      }
    }
    _kickAllConversations();
  }

  /// Nhận tin `sending`/`failed` còn sót trong cache từ bản cũ vào hàng đợi, ở
  /// trạng thái lỗi. `false` khi tin không tự đủ nội dung để gửi lại.
  Future<bool> adoptLegacyUnsent(
    OutboxTarget target,
    String chatId,
    ChatMessage message,
  ) async {
    await _ready;
    final stores = _stores;
    if (stores == null) return false;
    final clientMessageId = message.clientMessageId ?? message.id;
    if (_entries.containsKey(clientMessageId)) return true;
    final payload = _legacyPayloadOf(message);
    if (payload == null) return false;
    final entry = OutboxEntry(
      clientMessageId: clientMessageId,
      accountId: stores.accountId,
      target: target,
      chatId: chatId,
      sequence: await stores.entries.nextSequence(),
      createdAt: message.ts,
      windowStartedAt: message.ts,
      state: OutboxEntryState.failed,
      failureCode: _legacyFailureCode,
      failureMessage: _legacyFailureMessage,
      payload: payload,
    );
    await _save(entry);
    return true;
  }

  /// Bytes ảnh xem trước của tin có tệp chưa tải lên.
  Future<Uint8List?> previewBytesOf(String clientMessageId) async {
    await _ready;
    final file = _entries[clientMessageId]?.payload.pendingFile;
    if (file == null) return null;
    return _stores?.blobs.get(file.blobKey);
  }

  // ---------------------------------------------------------------------------
  // Vòng gửi
  // ---------------------------------------------------------------------------

  void _kickAllConversations() {
    final keys = _entries.values
        .where((entry) => !entry.isFailed)
        .map((entry) => entry.target.conversationKey)
        .toSet();
    keys.forEach(_kick);
  }

  void _kick(String conversationKey) {
    if (_stores == null) return;
    if (!_drainingConversations.add(conversationKey)) return;
    _retryTimers.remove(conversationKey)?.cancel();
    unawaited(_drain(conversationKey, _generation));
  }

  /// Gửi lần lượt các tin của một hội thoại. Tin đang đợi giãn cách chặn các tin
  /// sau nó (giữ thứ tự — FR-011); tin lỗi thì không (FR-012).
  Future<void> _drain(String conversationKey, int generation) async {
    try {
      while (generation == _generation) {
        final next = _headOf(conversationKey);
        if (next == null) return;
        final waitUntil = next.nextAttemptAt;
        if (waitUntil != null && waitUntil > _now.millisecondsSinceEpoch) {
          _scheduleRetry(conversationKey, waitUntil);
          return;
        }
        if (_policy.isExpired(next, _now)) {
          await _markFailed(next, expiredCode, _expiredMessage);
          continue;
        }
        await _attempt(next, generation);
      }
    } finally {
      if (generation == _generation) {
        _drainingConversations.remove(conversationKey);
      }
    }
  }

  OutboxEntry? _headOf(String conversationKey) {
    OutboxEntry? head;
    for (final entry in _entries.values) {
      if (entry.isFailed || entry.target.conversationKey != conversationKey) {
        continue;
      }
      if (head == null || entry.sequence < head.sequence) head = entry;
    }
    return head;
  }

  void _scheduleRetry(String conversationKey, int atMs) {
    final delay = Duration(
      milliseconds: max(0, atMs - _now.millisecondsSinceEpoch),
    );
    _retryTimers[conversationKey]?.cancel();
    _retryTimers[conversationKey] = Timer(delay, () {
      _retryTimers.remove(conversationKey);
      _kick(conversationKey);
    });
  }

  Future<void> _attempt(OutboxEntry entry, int generation) async {
    final stores = _stores!;
    final sending = entry.copyWith(state: OutboxEntryState.sending);
    _entries[entry.clientMessageId] = sending;
    _publish();
    final ChatMessage delivered;
    try {
      delivered = await _dispatcher.send(
        sending,
        blobs: stores.blobs,
        onAttachmentReady: (uploaded) =>
            _rememberAttachment(entry.clientMessageId, uploaded, generation),
        onUploadProgress: (progress) =>
            _reportProgress(entry.clientMessageId, progress, generation),
      );
    } catch (error) {
      if (generation != _generation) return;
      await _onAttemptFailed(_entries[entry.clientMessageId] ?? sending, error);
      return;
    }
    if (generation != _generation) return;
    await _onDelivered(_entries[entry.clientMessageId] ?? sending, delivered);
  }

  Future<void> _onDelivered(OutboxEntry entry, ChatMessage message) async {
    final delivered = message.copyWith(status: MessageStatus.sent);
    try {
      await _dispatcher.afterDelivered(entry, delivered);
    } catch (e) {
      // Tin đã nằm trên server; cache lệch sẽ được lịch sử server sửa lại.
      _log('ghi cache sau khi gửi lỗi: ${e.runtimeType}', entry);
    }
    _deliveries.add(
      OutboxDelivery(
        clientMessageId: entry.clientMessageId,
        chatId: entry.chatId,
        target: entry.target,
        message: delivered,
      ),
    );
    await _remove(entry);
    _log('đã gửi sau ${entry.attempts + 1} lần', entry);
  }

  Future<void> _onAttemptFailed(OutboxEntry entry, Object error) async {
    final failure = classifySendFailure(error);
    if (_cancelRequested.contains(entry.clientMessageId)) {
      await _remove(entry);
      _log('huỷ sau lần gửi lỗi', entry);
      return;
    }
    if (!failure.isTransient) {
      await _markFailed(entry, failure.code, failure.userMessage);
      return;
    }
    final attempts = entry.attempts + 1;
    final waitUntil = _now.add(_policy.delayForAttempt(attempts));
    _progress.remove(entry.clientMessageId);
    await _save(
      entry.copyWith(
        state: OutboxEntryState.waiting,
        attempts: attempts,
        nextAttemptAt: () => waitUntil.millisecondsSinceEpoch,
        failureCode: () => failure.code,
      ),
    );
    _log('lỗi tạm thời ${failure.code}, thử lại lần $attempts', entry);
  }

  Future<void> _markFailed(
    OutboxEntry entry,
    String code,
    String message,
  ) async {
    _progress.remove(entry.clientMessageId);
    await _save(
      entry.copyWith(
        state: OutboxEntryState.failed,
        nextAttemptAt: () => null,
        failureCode: () => code,
        failureMessage: () => message,
      ),
    );
    _log('lỗi vĩnh viễn $code', entry);
  }

  Future<void> _rememberAttachment(
    String clientMessageId,
    Attachment uploaded,
    int generation,
  ) async {
    final entry = _entries[clientMessageId];
    if (entry == null || generation != _generation) return;
    // Blob giữ lại tới khi tin gửi xong: bong bóng vẫn cần nó làm ảnh xem trước.
    await _save(
      entry.copyWith(payload: entry.payload.withAttachment(uploaded)),
    );
  }

  void _reportProgress(
    String clientMessageId,
    double progress,
    int generation,
  ) {
    if (generation != _generation) return;
    final previous = _progress[clientMessageId] ?? 0;
    final isComplete = progress >= 1;
    if (!isComplete && progress - previous < _progressReportStep) return;
    _progress[clientMessageId] = progress.clamp(0, 1).toDouble();
    _publish();
  }

  // ---------------------------------------------------------------------------
  // Lưu trữ + công bố
  // ---------------------------------------------------------------------------

  /// Mục đọc lên sau thời gian dài tắt app: quá hạn thì thành lỗi luôn (FR-004).
  Future<OutboxEntry> _expireIfNeeded(OutboxEntry entry) async {
    if (entry.isFailed || !_policy.isExpired(entry, _now)) return entry;
    final expired = entry.copyWith(
      state: OutboxEntryState.failed,
      failureCode: () => expiredCode,
      failureMessage: () => _expiredMessage,
    );
    await _stores!.entries.put(expired);
    return expired;
  }

  Future<void> _save(OutboxEntry entry) async {
    final stores = _stores;
    if (stores == null) return;
    _entries[entry.clientMessageId] = entry;
    _publish();
    // Trạng thái `sending` chỉ sống trong RAM; lưu `queued` để mở lại app vẫn gửi.
    await stores.entries.put(entry);
  }

  Future<void> _remove(OutboxEntry entry) async {
    final id = entry.clientMessageId;
    _entries.remove(id);
    _progress.remove(id);
    _cancelRequested.remove(id);
    _publish();
    final stores = _stores;
    if (stores == null) return;
    await stores.entries.delete(id);
    final blobKey = entry.payload.pendingFile?.blobKey;
    if (blobKey != null) await stores.blobs.delete(blobKey);
  }

  void _publish() {
    final byConversation = <String, List<OutboxEntry>>{};
    for (final entry in _entries.values) {
      if (_cancelRequested.contains(entry.clientMessageId)) continue;
      byConversation
          .putIfAbsent(entry.target.conversationKey, () => [])
          .add(entry);
    }
    for (final entries in byConversation.values) {
      entries.sort((a, b) => a.sequence.compareTo(b.sequence));
    }
    state = OutboxSnapshot(
      entriesByConversation: byConversation,
      uploadProgress: Map.unmodifiable(_progress),
    );
  }

  OutboxAccountStores _requireStores() {
    final stores = _stores;
    if (stores == null) {
      throw StateError('Hàng đợi gửi chưa sẵn sàng: chưa có tài khoản');
    }
    return stores;
  }

  String _newClientMessageId() {
    // Trần 2^31-1: trên web số nguyên là số thực JS, `1 << 32` bằng 0.
    final randomPart = Random().nextInt(_clientIdRandomBound).toRadixString(36);
    return 'c_${_now.millisecondsSinceEpoch}_$randomPart';
  }

  void _log(String event, [OutboxEntry? entry]) {
    // FR-029: chỉ mã tin, hội thoại, số lần thử — không nội dung tin, tên tệp.
    final context = entry == null
        ? ''
        : ' id=${entry.clientMessageId} conv=${entry.target.conversationKey} '
              'attempts=${entry.attempts}';
    DiagLog.log('[OUTBOX] $event$context');
  }
}

String get _expiredMessage => currentL10n().outboxExpired;

OutboxPayload _withPendingFile(
  OutboxPayload payload,
  PendingFileDraft file,
  String blobKey,
) {
  // Cần dáng ảnh ngay từ lúc chờ gửi: lưới ảnh xếp theo tỉ lệ, thiếu nó thì cả
  // khối đổi hình khi từng ảnh gửi xong.
  final dimensions = file.width == null && file.mime.startsWith('image/')
      ? readImageDimensions(file.bytes)
      : null;
  return OutboxPayload(
    text: payload.text,
    replyToMessageId: payload.replyToMessageId,
    sticker: payload.sticker,
    contact: payload.contact,
    location: payload.location,
    mentionedUserIds: payload.mentionedUserIds,
    mentionsAll: payload.mentionsAll,
    format: payload.format,
    pendingFile: PendingFile(
      blobKey: blobKey,
      name: file.name,
      mime: file.mime,
      size: file.bytes.length,
      width: file.width ?? dimensions?.width,
      height: file.height ?? dimensions?.height,
      durationMs: file.durationMs,
    ),
  );
}

/// Nội dung của tin cũ đủ để gửi lại, hoặc `null` (tệp chưa từng tải lên, tin
/// bình chọn / nhắc hẹn / cuộc gọi không đi qua đường gửi tin).
OutboxPayload? _legacyPayloadOf(ChatMessage message) {
  final attachment = message.attachment;
  if (attachment != null && attachment.id == null) return null;
  if (message.poll != null ||
      message.appointment != null ||
      message.call != null) {
    return null;
  }
  final hasContent =
      message.text.isNotEmpty ||
      attachment != null ||
      message.sticker != null ||
      message.contact != null ||
      message.location != null;
  if (!hasContent) return null;
  return OutboxPayload(
    text: message.text,
    replyToMessageId: message.replyTo?.messageId,
    sticker: message.sticker,
    contact: message.contact,
    location: message.location,
    mentionedUserIds: message.mentionedUserIds,
    mentionsAll: message.mentionsAll,
    format: message.format,
    attachment: attachment,
  );
}

final messageOutboxProvider = NotifierProvider<MessageOutbox, OutboxSnapshot>(
  MessageOutbox.new,
);
