import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../core/call/call_interaction_constants.dart';
import '../core/utils/diag_log.dart';
import 'call_data_channel.dart';

/// Xem [_traceCall] ở `features/call/call_controller.dart` — chỉ `debugPrint`
/// mới hiện trong logcat, mà lỗi cuộc gọi chỉ tái hiện trên thiết bị thật.
void _traceMedia(String message) => DiagLog.log('[CALL-MEDIA] $message');

final callMediaServiceProvider = Provider<CallMediaService>((ref) {
  final service = CallMediaService();
  ref.onDispose(service.dispose);
  return service;
});

/// Trạng thái kết nối media, đã dịch từ enum của LiveKit — UI chỉ phụ thuộc
/// enum này, không phụ thuộc SDK (FR-012: hiển thị "đang kết nối lại").
enum CallMediaState { disconnected, connecting, connected, reconnecting }

/// Snapshot một ô trong cuộc gọi — dùng cho cả người khác lẫn chính mình, để
/// lưới video coi mọi người là ô bình đẳng (không còn PiP che nhau). Dữ liệu
/// thuần cho UI (FR-009: hiển thị trạng thái mute). `videoTrack` là handle mờ
/// cho VideoTrackRenderer, UI không thao tác gì khác trên nó.
class CallTileInfo {
  final String identity;
  final String name;
  final bool micMuted;
  final bool cameraOn;
  final lk.VideoTrack? videoTrack;

  /// URL avatar của người này, lấy từ `participant.metadata` (backend nhét vào
  /// LiveKit token). null khi user chưa có avatar → tile fallback chữ cái.
  final String? avatarUrl;

  /// true = ô của chính mình (nhãn "Bạn").
  final bool isLocal;

  /// true = lật gương khi hiển thị (self-view camera trước).
  final bool mirror;

  /// Feature 021 — true khi người này đang nói (từ ActiveSpeakersChangedEvent).
  /// Nhiều ô có thể cùng true. UI làm nổi bật ô bằng viền sáng (FR-013).
  final bool isSpeaking;

  /// Feature 023 — true khi ô này là luồng **chia sẻ màn hình** (không phải
  /// camera). Bố cục trình bày chọn ô này làm ô lớn; ParticipantTile không lật
  /// gương và không phủ badge giơ tay/reaction lên nó (FR-005).
  final bool isScreenShare;

  const CallTileInfo({
    required this.identity,
    required this.name,
    required this.micMuted,
    required this.cameraOn,
    this.videoTrack,
    this.avatarUrl,
    this.isLocal = false,
    this.mirror = false,
    this.isSpeaking = false,
    this.isScreenShare = false,
  });
}

/// Đọc `avatarUrl` từ metadata JSON của một participant (backend nhét qua token).
/// Trả null nếu metadata rỗng, không phải JSON, hoặc thiếu field — tile tự
/// fallback chữ cái, không bao giờ ném lỗi.
String? _avatarUrlFromMetadata(String metadata) {
  if (metadata.isEmpty) return null;
  try {
    final decoded = jsonDecode(metadata);
    if (decoded is Map<String, dynamic>) {
      final url = decoded['avatarUrl'];
      if (url is String && url.isNotEmpty) return url;
    }
  } catch (_) {
    // metadata không phải JSON hợp lệ → coi như không có avatar.
  }
  return null;
}

/// Feature 017 — Wrapper duy nhất quanh `livekit_client`: kết nối room, điều
/// khiển mic/camera/loa, phát trạng thái kết nối. Controller/state của
/// `features/call/` chỉ nói chuyện với service này; widget KHÔNG gọi thẳng SDK
/// (ngoại lệ: widget render video dùng `VideoTrackRenderer` của SDK).
class CallMediaService {
  static const _logName = 'call_media';

  /// Trần chờ cho từng bước thương lượng với LiveKit. Mặc định của SDK là 10s
  /// cho mọi bước — quá sát trên thiết bị yếu / mạng chập chờn: log máy thật
  /// (Vsmart Live, Android 10, vào phòng ngay sau khi app cold-start từ màn
  /// khoá) cho thấy riêng round-trip publish micro mất 6,3s ở lần thành công và
  /// vượt 10s ở lần hỏng. Nới rộng để một round-trip chậm không giết cuộc gọi.
  static const _slowNetworkTimeouts = lk.Timeouts(
    connection: Duration(seconds: 20),
    debounce: Duration(milliseconds: 20),
    publish: Duration(seconds: 20),
    subscribe: Duration(seconds: 20),
    peerConnection: Duration(seconds: 20),
    iceRestart: Duration(seconds: 15),
  );

  /// Số lần thử publish micro. Hai lần là đủ vượt qua một round-trip xui xẻo;
  /// nhiều hơn chỉ kéo dài thời gian người dùng nói mà không ai nghe.
  static const _microphonePublishAttempts = 2;

  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;

  final _stateController = StreamController<CallMediaState>.broadcast();

  /// Bắn mỗi khi có thay đổi participant/track — UI rebuild lưới người gọi.
  final _roomChangedController = StreamController<void>.broadcast();

  /// Feature 021 — sự kiện tức thời (reaction/giơ tay) đã giải mã từ data
  /// channel. Controller lắng nghe để cập nhật state UI.
  final _callDataController = StreamController<CallDataEvent>.broadcast();

  /// Identity những người đang nói, theo thứ tự nổi trội giảm dần (phần tử đầu
  /// = người nói to nhất). Cập nhật từ ActiveSpeakersChangedEvent.
  List<String> _speakerOrder = const [];

  /// Ai đang được coi là "đang nói" cho mục đích hiển thị — gồm cả người vừa
  /// dứt lời trong [_speakingHold]. Tách khỏi [_speakerOrder] vì SDK bật/tắt
  /// theo từng khoảng ngắn, bám sát sẽ làm viền sáng nhấp nháy (FR-013).
  final Set<String> _speakingNow = <String>{};
  final Map<String, Timer> _speakingHoldTimers = <String, Timer>{};

  /// Người nói nổi trội gần nhất — giữ lại khi cả phòng im lặng để ô lớn ở chế
  /// độ người nói không nhảy về người đầu danh sách.
  String? _lastDominantSpeaker;

  /// Thời gian giữ trạng thái "đang nói" sau khi SDK báo im lặng.
  static const Duration _speakingHold = Duration(milliseconds: 600);

  Stream<CallMediaState> get stateStream => _stateController.stream;
  Stream<void> get roomChangedStream => _roomChangedController.stream;
  Stream<CallDataEvent> get callDataStream => _callDataController.stream;

  /// Identity của chính mình trong room hiện tại (null khi chưa vào).
  String? get localIdentity => _room?.localParticipant?.identity;

  /// Người đang nói nổi trội nhất (cho ô lớn ở chế độ người nói). Khi cả phòng
  /// im lặng thì giữ người vừa nói thay vì trả null — ô lớn đứng yên.
  String? get dominantSpeaker =>
      _speakerOrder.isNotEmpty ? _speakerOrder.first : _lastDominantSpeaker;

  /// Cập nhật tập "đang nói" có giữ trễ: ai vừa nói thì bật ngay, ai vừa dứt
  /// lời thì chờ [_speakingHold] mới tắt (và báo UI vẽ lại lúc tắt).
  void _updateSpeakingSet(Set<String> speakingNow) {
    for (final identity in speakingNow) {
      _speakingHoldTimers.remove(identity)?.cancel();
      _speakingNow.add(identity);
    }
    for (final identity in _speakingNow.toList(growable: false)) {
      if (speakingNow.contains(identity) ||
          _speakingHoldTimers.containsKey(identity)) {
        continue;
      }
      _speakingHoldTimers[identity] = Timer(_speakingHold, () {
        _speakingHoldTimers.remove(identity);
        _speakingNow.remove(identity);
        _notifyRoomChanged();
      });
    }
  }

  void _clearSpeakingState() {
    for (final timer in _speakingHoldTimers.values) {
      timer.cancel();
    }
    _speakingHoldTimers.clear();
    _speakingNow.clear();
    _speakerOrder = const [];
    _lastDominantSpeaker = null;
  }

  /// Feature 021 — Chỗ cắm selective subscription: khi phân trang ở quy mô lớn,
  /// ngừng nhận luồng video của ô NGOÀI trang để tiết kiệm băng thông.
  /// CHƯA KÍCH HOẠT đợt này (giữ maxParticipants=8 — A7). Bật khi nâng giới hạn:
  /// duyệt remoteParticipants, gọi `pub.setSubscribed(visibleIdentities.contains(id))`.
  void setVisibleIdentities(Set<String> visibleIdentities) {
    // TODO(scale): bật setSubscribed(false) cho tile ngoài trang khi nâng maxParticipants.
  }

  /// Identity mọi người đang trong room (gồm cả mình) — dùng lọc sự kiện đến từ
  /// người đã rời và dọn danh sách giơ tay (FR-005/011).
  List<String> participantIdentities() {
    final room = _room;
    if (room == null) return const [];
    return [
      ...room.remoteParticipants.values.map((p) => p.identity),
      if (room.localParticipant != null) room.localParticipant!.identity,
    ];
  }

  /// Room hiện tại (null khi chưa/không còn trong cuộc gọi). UI đọc để render
  /// participant + track; không tự gọi connect/disconnect trên object này.
  lk.Room? get room => _room;

  /// Có ai khác đã vào phòng media chưa. Đây là bằng chứng CHẮC CHẮN rằng bên
  /// kia đã nghe máy — không phụ thuộc sự kiện `call.status` qua Centrifugo (có
  /// thể tới trễ hoặc mất khi mạng di động chập chờn / app bị OS đóng băng).
  bool get hasRemoteParticipants =>
      _room?.remoteParticipants.isNotEmpty ?? false;

  bool get isConnected =>
      _room?.connectionState == lk.ConnectionState.connected;

  /// Snapshot những người khác trong room (rebuild theo [roomChangedStream]).
  List<CallTileInfo> remoteParticipants() {
    final room = _room;
    if (room == null) return const [];
    return room.remoteParticipants.values
        .map((p) {
          lk.VideoTrack? videoTrack;
          var cameraOn = false;
          for (final pub in p.videoTrackPublications) {
            // Bỏ qua luồng chia sẻ màn hình — nó là một ô riêng
            // (screenShareTiles), không thay thế camera của người này (FR-008).
            if (pub.isScreenShare) continue;
            if (pub.track != null && !pub.muted) {
              videoTrack = pub.track;
              cameraOn = true;
              break;
            }
          }
          final micMuted =
              p.audioTrackPublications.isEmpty ||
              p.audioTrackPublications.every((pub) => pub.muted);
          return CallTileInfo(
            identity: p.identity,
            name: p.name.isNotEmpty ? p.name : p.identity,
            micMuted: micMuted,
            cameraOn: cameraOn,
            videoTrack: videoTrack,
            avatarUrl: _avatarUrlFromMetadata(p.metadata ?? ''),
            isSpeaking: _speakingNow.contains(p.identity),
          );
        })
        .toList(growable: false);
  }

  /// Feature 023 — Các ô luồng chia sẻ màn hình đang hoạt động (remote trước,
  /// rồi tới của chính mình). Thường 0 hoặc 1 phần tử — bố cục trình bày lấy
  /// phần tử đầu làm ô lớn (SC-006). Mỗi ô có identity gắn hậu tố
  /// [kScreenShareIdentitySuffix] để không trùng ô camera của cùng người.
  List<CallTileInfo> screenShareTiles() {
    final room = _room;
    if (room == null) return const [];
    final tiles = <CallTileInfo>[];
    for (final p in room.remoteParticipants.values) {
      final tile = _screenShareTileOf(
        p.identity,
        p.name.isNotEmpty ? p.name : p.identity,
        p.videoTrackPublications,
      );
      if (tile != null) tiles.add(tile);
    }
    final me = room.localParticipant;
    if (me != null) {
      final tile = _screenShareTileOf(
        me.identity,
        me.name.isNotEmpty ? me.name : me.identity,
        me.videoTrackPublications,
        isLocal: true,
      );
      if (tile != null) tiles.add(tile);
    }
    return tiles;
  }

  /// Có ai đó (ngoài mình) đang chia sẻ màn hình không — dùng để chặn/nhắc thay
  /// thế khi mình muốn chia sẻ (FR-010).
  bool get hasRemoteScreenShare {
    final room = _room;
    if (room == null) return false;
    return room.remoteParticipants.values.any(
      (p) => p.videoTrackPublications.any(
        (pub) => pub.isScreenShare && pub.track != null && !pub.muted,
      ),
    );
  }

  /// Mình có đang chia sẻ màn hình không (đổi nhãn nút + chỉ báo, FR-012).
  bool get isLocalScreenSharing {
    final me = _room?.localParticipant;
    if (me == null) return false;
    return me.videoTrackPublications.any(
      (pub) => pub.isScreenShare && pub.track != null && !pub.muted,
    );
  }

  CallTileInfo? _screenShareTileOf(
    String identity,
    String name,
    List<lk.TrackPublication> videoPublications, {
    bool isLocal = false,
  }) {
    for (final pub in videoPublications) {
      if (pub.isScreenShare && pub.track != null && !pub.muted) {
        return CallTileInfo(
          identity: '$identity$kScreenShareIdentitySuffix',
          name: name,
          micMuted: true,
          cameraOn: true,
          videoTrack: pub.track as lk.VideoTrack,
          isLocal: isLocal,
          isScreenShare: true,
        );
      }
    }
    return null;
  }

  /// Ô của chính mình để hiển thị bình đẳng trong lưới (không còn PiP). null khi
  /// chưa vào room. `cameraOn=false` → tile hiện avatar; camera trước → lật gương.
  CallTileInfo? localTile() {
    final me = _room?.localParticipant;
    if (me == null) return null;
    final videoTrack = localVideoTrack();
    final micMuted =
        me.audioTrackPublications.isEmpty ||
        me.audioTrackPublications.every((pub) => pub.muted);
    return CallTileInfo(
      identity: me.identity,
      name: me.name.isNotEmpty ? me.name : me.identity,
      micMuted: micMuted,
      cameraOn: videoTrack != null,
      videoTrack: videoTrack,
      avatarUrl: _avatarUrlFromMetadata(me.metadata ?? ''),
      isLocal: true,
      mirror: _isLocalCameraFront(),
      isSpeaking: _speakingNow.contains(me.identity),
    );
  }

  /// Video track cục bộ của chính mình — null khi camera tắt.
  lk.VideoTrack? localVideoTrack() {
    final track = _localVideoTrack();
    return (track != null && !track.muted) ? track : null;
  }

  /// Camera đang dùng có phải camera trước không (để lật gương self-view).
  /// Mặc định true — web/desktop coi như camera trước.
  bool _isLocalCameraFront() {
    final track = _localVideoTrack();
    final options = track?.currentOptions;
    if (options is lk.CameraCaptureOptions) {
      return options.cameraPosition == lk.CameraPosition.front;
    }
    return true;
  }

  /// Vào phòng cuộc gọi. CHỈ nối phòng — không publish track nào: mọi thứ có
  /// thể chậm/hỏng riêng lẻ (micro, camera) đều được bật SAU, ngoài đường
  /// "sống–chết" của cuộc gọi. Xem [enableMicrophoneWithRetry].
  Future<void> connect({required String url, required String token}) async {
    developer.log(
      'connect() gọi — roomCũ=${_room != null ? "CÓ (sẽ disconnect trước)" : "không"}',
      name: _logName,
    );
    // Cuộc gọi trước chưa dọn xong (accept cuộc mới ngay sau khi rời) → dọn.
    await disconnect();

    final room = lk.Room(
      roomOptions: const lk.RoomOptions(
        adaptiveStream: true,
        dynacast: true,
        defaultCameraCaptureOptions: lk.CameraCaptureOptions(
          cameraPosition: lk.CameraPosition.front,
        ),
      ),
    );
    _room = room;
    _listener = room.createListener();
    _wireEvents(room);

    _stateController.add(CallMediaState.connecting);
    try {
      await room.connect(
        url,
        token,
        connectOptions: const lk.ConnectOptions(timeouts: _slowNetworkTimeouts),
      );
      _stateController.add(CallMediaState.connected);
    } catch (e) {
      _traceMedia('vào phòng THẤT BẠI: $e');
      developer.log('connect thất bại: $e', name: _logName);
      await disconnect();
      rethrow;
    }
  }

  /// Bật micro và publish lên phòng, có thử lại — **không bao giờ ném**. Trả về
  /// true khi micro đã lên sóng.
  ///
  /// Publish một track là một round-trip signaling tới LiveKit, và nó có thể
  /// rất chậm: log trên máy thật (Vsmart Live, Android 10) đo được 6,3s ở lần
  /// thành công và quá hạn ở lần hỏng. Trước đây bước này nằm trong [connect]
  /// nên một round-trip xui xẻo làm CÚP luôn cuộc gọi vừa bấm nghe. Giờ hỏng
  /// thì cuộc gọi vẫn sống (vẫn nghe được người kia), chỉ mất đường tiếng ra —
  /// người gọi bật lại bằng nút micro.
  Future<bool> enableMicrophoneWithRetry() async {
    if (_room?.localParticipant == null) return false;
    for (var attempt = 1; attempt <= _microphonePublishAttempts; attempt++) {
      final startedAt = DateTime.now();
      try {
        await _room?.localParticipant?.setMicrophoneEnabled(true);
        _traceMedia('publish micro OK lần $attempt (${_msSince(startedAt)}ms)');
        return true;
      } catch (e) {
        _traceMedia(
          'publish micro THẤT BẠI lần $attempt (${_msSince(startedAt)}ms): $e',
        );
        // Dọn track dở dang trước khi thử lại, nếu không SDK báo
        // "track already exists" và lần thử sau hỏng ngay.
        try {
          await _room?.localParticipant?.setMicrophoneEnabled(false);
        } catch (_) {
          // không dọn được thì vẫn thử publish lại
        }
      }
    }
    return false;
  }

  static int _msSince(DateTime startedAt) =>
      DateTime.now().difference(startedAt).inMilliseconds;

  void _wireEvents(lk.Room room) {
    final listener = _listener;
    if (listener == null) return;
    listener
      ..on<lk.RoomReconnectingEvent>((_) {
        _stateController.add(CallMediaState.reconnecting);
      })
      ..on<lk.RoomReconnectedEvent>((_) {
        _stateController.add(CallMediaState.connected);
      })
      ..on<lk.RoomDisconnectedEvent>((event) {
        // reason cho biết AI cắt: CLIENT_INITIATED = chính máy này gọi
        // disconnect; các reason khác (DUPLICATE_IDENTITY, ROOM_DELETED,
        // SERVER_SHUTDOWN, JOIN_FAILURE…) là do server/mạng.
        _traceMedia('RoomDisconnected reason=${event.reason}');
        developer.log(
          'LiveKit RoomDisconnected: reason=${event.reason}',
          name: _logName,
        );
        _stateController.add(CallMediaState.disconnected);
      })
      ..on<lk.ParticipantConnectedEvent>((event) {
        _traceMedia('participant vào phòng: ${event.participant.identity}');
      })
      ..on<lk.ParticipantDisconnectedEvent>((event) {
        _traceMedia('participant rời phòng: ${event.participant.identity}');
      })
      // Feature 021 — sự kiện tức thời trong phòng (reaction/giơ tay). Gói không
      // hợp lệ bị codec trả null → bỏ qua im lặng (FR-004).
      ..on<lk.DataReceivedEvent>((event) {
        final decoded = CallDataCodec.decode(event.data);
        if (decoded != null && !_callDataController.isClosed) {
          _callDataController.add(decoded);
        }
      })
      // Feature 021 — người đang nói. Lưu theo thứ tự nổi trội của SDK để chọn
      // ô lớn; báo UI rebuild để cập nhật viền sáng (FR-013).
      ..on<lk.ActiveSpeakersChangedEvent>((event) {
        _speakerOrder = event.speakers
            .map((p) => p.identity)
            .toList(growable: false);
        if (_speakerOrder.isNotEmpty) {
          _lastDominantSpeaker = _speakerOrder.first;
        }
        _updateSpeakingSet(_speakerOrder.toSet());
        _notifyRoomChanged();
      })
      // Feature 023 — luồng chia sẻ màn hình của mình được publish/huỷ. Huỷ có
      // thể do người dùng bấm "Dừng" trên thanh điều khiển của trình duyệt (Web)
      // → báo UI rebuild để controller đồng bộ lại cờ đang-chia-sẻ (FR-007).
      ..on<lk.LocalTrackPublishedEvent>((_) => _notifyRoomChanged())
      ..on<lk.LocalTrackUnpublishedEvent>((_) => _notifyRoomChanged());
    room.addListener(_notifyRoomChanged);
  }

  /// Feature 021 — Phát một sự kiện tức thời tới mọi người trong phòng. [reliable]
  /// true cho giơ tay (không được mất), false cho reaction (được phép mất).
  /// No-op nếu chưa vào room.
  Future<void> publishCallData(
    CallDataType type,
    Map<String, dynamic> payload, {
    required bool reliable,
  }) async {
    final me = _room?.localParticipant;
    if (me == null) return;
    final bytes = CallDataCodec.encode(
      type: type,
      from: me.identity,
      payload: payload,
    );
    await me.publishData(bytes, reliable: reliable);
  }

  void _notifyRoomChanged() {
    if (!_roomChangedController.isClosed) {
      _roomChangedController.add(null);
    }
  }

  /// Bật/tắt micro của mình (FR-009). Trạng thái muted lan sang các client
  /// khác qua track mute event chuẩn của LiveKit — không cần signaling riêng.
  Future<void> setMicrophoneEnabled(bool enabled) async {
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(enabled);
      final me = _room?.localParticipant;
      // Windows/desktop mic không chạy: log để phân biệt "không có audio track"
      // (thiết bị/quyền hệ thống chặn) với "track có nhưng đang muted".
      developer.log(
        'setMicrophoneEnabled($enabled) OK — audioPubs=${me?.audioTrackPublications.length ?? 0}',
        name: _logName,
      );
    } catch (e, st) {
      developer.log(
        'setMicrophoneEnabled($enabled) THẤT BẠI: $e',
        name: _logName,
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  /// Bật/tắt camera giữa chừng (FR-010) — không gián đoạn audio.
  Future<void> setCameraEnabled(bool enabled) async {
    await _room?.localParticipant?.setCameraEnabled(enabled);
  }

  /// Khởi động lại camera track sau khi app quay lại foreground: OS thường dừng
  /// capturer khi app xuống nền → track chết, remote thấy khung đen. Tắt rồi bật
  /// lại buộc SDK publish track mới. No-op nếu camera đang tắt hoặc chưa vào room.
  Future<void> restartLocalVideo() async {
    final localParticipant = _room?.localParticipant;
    if (localParticipant == null || _localVideoTrack() == null) return;
    await localParticipant.setCameraEnabled(false);
    await localParticipant.setCameraEnabled(true);
  }

  /// Đổi camera trước/sau trên mobile (FR-010).
  Future<void> switchCamera() async {
    final track = _localVideoTrack();
    if (track == null) return;
    final current = track.currentOptions is lk.CameraCaptureOptions
        ? (track.currentOptions as lk.CameraCaptureOptions).cameraPosition
        : lk.CameraPosition.front;
    final next = current == lk.CameraPosition.front
        ? lk.CameraPosition.back
        : lk.CameraPosition.front;
    await track.setCameraPosition(next);
  }

  lk.LocalVideoTrack? _localVideoTrack() {
    final pubs = _room?.localParticipant?.videoTrackPublications;
    if (pubs == null || pubs.isEmpty) return null;
    // Bỏ qua luồng chia sẻ màn hình — self-view chỉ hiển thị camera (FR-008).
    for (final pub in pubs) {
      if (!pub.isScreenShare) return pub.track;
    }
    return null;
  }

  /// Feature 023 — Bắt đầu chia sẻ màn hình. [sourceId] chỉ dùng trên desktop
  /// (id nguồn từ desktopCapturer); trên Web bỏ trống để trình duyệt tự mở hộp
  /// thoại getDisplayMedia. No-op nếu chưa vào room (FR-001/002).
  Future<void> startScreenShare({String? sourceId}) async {
    final me = _room?.localParticipant;
    if (me == null) return;
    // Desktop (sourceId != null): truyền maxFrameRate tường minh để capturer
    // chạy vòng lặp lấy khung (nếu null → luồng đứng ở khung đầu). Web để null
    // → trình duyệt tự quản getDisplayMedia.
    final options = sourceId == null
        ? null
        : lk.ScreenShareCaptureOptions(
            sourceId: sourceId,
            maxFrameRate: kScreenShareFrameRate,
          );
    developer.log(
      'startScreenShare — sourceId=${sourceId ?? "(web/getDisplayMedia)"}',
      name: _logName,
    );
    try {
      await me.setScreenShareEnabled(true, screenShareCaptureOptions: options);
      // macOS chưa cấp quyền Ghi màn hình thường KHÔNG ném lỗi mà publish track
      // rỗng (khung đen). Log số video pub để đối chiếu: có track share mới là
      // capture thành công.
      developer.log(
        'startScreenShare OK — videoPubs=${me.videoTrackPublications.length}, '
        'isLocalScreenSharing=$isLocalScreenSharing',
        name: _logName,
      );
    } catch (e, st) {
      developer.log(
        'startScreenShare THẤT BẠI: $e',
        name: _logName,
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  /// Feature 023 — Dừng chia sẻ màn hình. No-op nếu chưa vào room / không chia sẻ.
  Future<void> stopScreenShare() async {
    final me = _room?.localParticipant;
    if (me == null) return;
    await me.setScreenShareEnabled(false);
  }

  /// Loa trong / loa ngoài trên mobile (FR-011); web/desktop bỏ qua an toàn.
  Future<void> setSpeakerphoneOn(bool on) async {
    try {
      await lk.Hardware.instance.setSpeakerphoneOn(on);
    } catch (e) {
      developer.log('setSpeakerphoneOn không hỗ trợ: $e', name: _logName);
    }
  }

  Future<void> disconnect() async {
    final room = _room;
    _room = null;
    _clearSpeakingState();
    if (room != null) {
      // Dấu vết quan trọng nhất khi soi "cuộc gọi tự kết thúc": chỉ khi thấy
      // dòng này thì mới là máy này chủ động rời (server chốt cuộc gọi 1-1
      // ngay khi một bên rời). Kèm stack để biết ai gọi.
      _traceMedia(
        'CLIENT gọi room.disconnect() ← ${StackTrace.current.toString().split('\n').take(4).join(' | ')}',
      );
      developer.log(
        'CLIENT gọi room.disconnect() — server sẽ nhận CLIENT_INITIATED leave',
        name: _logName,
      );
      room.removeListener(_notifyRoomChanged);
      await _listener?.dispose();
      _listener = null;
      await room.disconnect();
      await room.dispose();
      _stateController.add(CallMediaState.disconnected);
    }
  }

  void dispose() {
    disconnect();
    _stateController.close();
    _roomChangedController.close();
    _callDataController.close();
  }
}
