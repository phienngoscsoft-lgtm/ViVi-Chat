import 'dart:async';
import 'dart:developer' as developer;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../data/call_repository.dart';
import '../../data/call_interaction_repository.dart';
import '../../data/api_client.dart';
import '../../data/models/call.dart';
import '../../data/models/call_interaction.dart';
import '../../services/call_data_channel.dart';
import '../../services/call_foreground_service.dart';
import '../../services/call_media_service.dart';
import '../../services/call_lock_screen_service.dart';
import '../../services/call_proximity_service.dart';
import '../../services/call_push_service.dart';
import '../../services/centrifugo_service.dart';
import '../../core/call/call_interaction_constants.dart';
import '../../core/utils/diag_log.dart';
import '../chat/state/conversations_notifier.dart';
import 'call_state.dart';
import '../../core/l10n/current_l10n.dart';

/// Vết chẩn đoán vòng đời cuộc gọi. Đi qua [DiagLog] chứ không phải
/// `developer.log`: chỉ `debugPrint` mới hiện trong logcat (`adb logcat`), mà
/// lỗi cuộc gọi hầu như chỉ tái hiện được trên thiết bị thật. Chỉ ghi id/pha —
/// không ghi token hay nội dung.
void _traceCall(String message) => DiagLog.log('[CALL] $message');

final callControllerProvider = StateNotifierProvider<CallController, CallState>(
  (ref) {
    return CallController(
      ref.watch(callRepositoryProvider),
      ref.watch(callMediaServiceProvider),
      interactionRepo: ref.watch(callInteractionRepositoryProvider),
      foregroundService: ref.watch(callForegroundServiceProvider),
      proximityService: ref.watch(callProximityServiceProvider),
      lockScreenService: ref.watch(callLockScreenServiceProvider),
      pushService: ref.watch(callPushServiceProvider),
      // Danh sách hội thoại đã mang tên gợi nhớ do server áp sẵn — tra ở đây để
      // màn hình gọi ĐẾN gọi người ta bằng đúng cái tên người nhận tự đặt.
      preferredNameOf: (userId) {
        for (final conversation
            in ref.read(conversationsProvider).valueOrNull ?? const []) {
          final peer = conversation.peer;
          if (peer != null && peer.id == userId) {
            return peer.displayName.trim().isEmpty ? null : peer.displayName;
          }
        }
        return null;
      },
      // Cuộc gọi nhóm ĐẾN chỉ mang id hội thoại; tên nhóm tra từ chính danh
      // sách hội thoại để màn hình gọi nói rõ đang gọi trong nhóm nào.
      roomNameOf: (conversationId) {
        for (final conversation
            in ref.read(conversationsProvider).valueOrNull ?? const []) {
          if (conversation.conversationId != conversationId ||
              !conversation.isRoom) {
            continue;
          }
          final name = conversation.name?.trim();
          return name == null || name.isEmpty ? null : name;
        }
        return null;
      },
    );
  },
);

/// Ném khi user chưa cấp quyền micro — UI hiển thị hướng dẫn mở Settings (FR-019).
class CallPermissionDeniedException implements Exception {
  final bool permanentlyDenied;
  const CallPermissionDeniedException({required this.permanentlyDenied});
}

/// Chuông cuộc gọi đến — tách interface để unit test không đụng platform
/// channel của audioplayers.
abstract class CallRingtone {
  /// [outgoing] = true: phát ringback "tút tút" cho người GỌI đang chờ bắt máy;
  /// false: phát chuông cuộc gọi đến cho người NHẬN.
  ///
  /// [speakerOn] chỉ áp cho ringback: ra loa ngoài thay vì loa trong (Android).
  void start({bool outgoing = false, bool speakerOn = false});
  void stop();

  /// Web: "mở khóa" audio trong ngữ cảnh cử chỉ đầu tiên của user để lần phát
  /// chuông thật sau đó không bị chính sách autoplay của trình duyệt chặn.
  /// No-op trên nền tảng khác.
  void prime();
  void dispose();
}

class AudioPlayerCallRingtone implements CallRingtone {
  static const _incomingAsset = 'sounds/call_ringtone.wav';
  static const _ringbackAsset = 'sounds/call_ringback.wav';

  /// Chuông cuộc gọi ĐẾN (bên NHẬN — có thể chưa cấp quyền micro):
  /// - iOS: [AVAudioSessionCategory.playback] để chuông KHÔNG bị công tắc
  ///   Im lặng tắt và KHÔNG cần quyền micro (nếu dùng `playAndRecord`, bên nhận
  ///   chưa cấp micro sẽ không kích hoạt được session → câm chuông).
  /// - Android: usage [AndroidUsageType.notificationRingtone] — theo âm lượng
  ///   và chế độ chuông của máy như cuộc gọi điện thoại đến (âm lượng media = 0
  ///   không làm câm chuông).
  @visibleForTesting
  static final AudioContext incomingAudioContext = AudioContext(
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playback,
      options: const {AVAudioSessionOptions.mixWithOthers},
    ),
    android: const AudioContextAndroid(
      stayAwake: true,
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.notificationRingtone,
      audioFocus: AndroidAudioFocus.gainTransientMayDuck,
    ),
  );

  /// Ringback "tút tút" cho người GỌI đang chờ bắt máy. Đây là âm của cuộc gọi
  /// người dùng vừa tự bấm, không phải chuông báo — KHÔNG được câm theo chế độ
  /// rung/im lặng, và không được phụ thuộc âm lượng media:
  /// - Android: luồng cuộc gọi ([AndroidUsageType.voiceCommunication]) như
  ///   trình gọi điện của máy. Luồng chuông bị câm hẳn khi máy để rung/im
  ///   lặng/Không làm phiền; luồng media theo âm lượng media mà người dùng hay
  ///   để rất nhỏ (đo trên Oppo của khách: 2/16 → chuông phát mà không nghe
  ///   thấy). Âm lượng cuộc gọi thì không về 0 được và phím âm lượng trên màn
  ///   gọi chỉnh đúng nó. Ra loa trong hay loa ngoài theo [speakerOn] (nút
  ///   loa trên màn gọi). Máy vẫn ở MODE_NORMAL (đã đo: loa trong/loa ngoài
  ///   đổi đúng), không đụng chế độ đàm thoại của WebRTC.
  /// - iOS: như chuông đến; [AVAudioSessionOptions.mixWithOthers] để không cắt
  ///   ngang audio session của LiveKit (phòng đã vào sẵn lúc đổ chuông).
  @visibleForTesting
  static AudioContext ringbackAudioContext({required bool speakerOn}) =>
      AudioContext(
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.playback,
          options: const {AVAudioSessionOptions.mixWithOthers},
        ),
        android: AudioContextAndroid(
          isSpeakerphoneOn: speakerOn,
          stayAwake: true,
          contentType: AndroidContentType.speech,
          usageType: AndroidUsageType.voiceCommunication,
          audioFocus: AndroidAudioFocus.gainTransientMayDuck,
        ),
      );

  /// [createPlayer] chỉ để test thay player thật (platform channel).
  AudioPlayerCallRingtone({AudioPlayer Function()? createPlayer})
    : _createPlayer = createPlayer ?? AudioPlayer.new;

  final AudioPlayer Function() _createPlayer;
  AudioPlayer? _player;
  bool _primed = false;

  /// Tăng ở mỗi lệnh start/stop. Lượt phát phải chờ đặt audio session xong mới
  /// gọi `play`; nếu trong lúc chờ đã có lệnh khác (vd lớp phủ vừa nhường chuông
  /// cho CallKit) thì lượt đó lỗi thời — phát tiếp sẽ hồi sinh chuông vừa bị
  /// tắt và nó reo lặp mãi không ai dừng.
  int _requestSerial = 0;

  AudioPlayer _ensurePlayer() {
    var player = _player;
    if (player == null) {
      player = _createPlayer()..setReleaseMode(ReleaseMode.loop);
      _player = player;
    }
    return player;
  }

  @override
  void start({bool outgoing = false, bool speakerOn = false}) {
    final request = ++_requestSerial;
    final audioContext = outgoing
        ? ringbackAudioContext(speakerOn: speakerOn)
        : incomingAudioContext;
    unawaited(
      _play(outgoing: outgoing, audioContext: audioContext, request: request),
    );
  }

  Future<void> _play({
    required bool outgoing,
    required AudioContext audioContext,
    required int request,
  }) async {
    try {
      final player = _ensurePlayer();
      await _applyAudioSession(
        player,
        audioContext,
        rewriteSpeakerFlag: outgoing,
      );
      if (request != _requestSerial) return;
      final asset = outgoing ? _ringbackAsset : _incomingAsset;
      await player.play(AssetSource(asset), volume: 1);
    } catch (e) {
      developer.log('không phát được chuông: $e', name: 'call');
    }
  }

  /// Đặt lại audio session TRƯỚC MỖI lần phát, không chỉ một lần lúc tạo
  /// player: iOS chỉ có một session cho cả app, và nó bị đổi sau lưng chuông —
  /// LiveKit đặt `soloAmbient` (bị công tắc Im lặng tắt tiếng) mỗi khi cuộc gọi
  /// kết thúc, ghi âm tin thoại để lại `playAndRecord` (ra loa trong). Thiếu
  /// bước này thì từ cuộc gọi thứ hai, người gọi để máy im lặng không còn nghe
  /// ringback.
  ///
  /// Chỉ Android/iOS có audio session; web/desktop không cần.
  Future<void> _applyAudioSession(
    AudioPlayer player,
    AudioContext audioContext, {
    required bool rewriteSpeakerFlag,
  }) async {
    final hasAudioSession =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (!hasAudioSession) return;
    try {
      if (rewriteSpeakerFlag &&
          defaultTargetPlatform == TargetPlatform.android) {
        await player.setAudioContext(_withSpeakerFlagFlipped(audioContext));
      }
      await player.setAudioContext(audioContext);
    } catch (e) {
      // Vẫn phát với session đang có: có tiếng (dù sai luồng) còn hơn câm.
      developer.log('không đặt được audio context chuông: $e', name: 'call');
    }
  }

  /// Android: audioplayers bỏ qua context TRÙNG lần trước — kể cả cờ loa
  /// ngoài, trong khi cờ đó thuộc AudioManager của cả app và LiveKit xoá nó mỗi
  /// lần rời phòng (`clearCommunicationDevice`). Đặt context này trước để
  /// context thật luôn là "đổi" và cờ loa được ghi lại; thiếu bước này thì từ
  /// cuộc gọi thứ hai ringback rơi về loa trong (đo trên Oppo 09/11). Player
  /// đang dừng nên lần ghi thừa này không phát ra tiếng nào.
  static AudioContext _withSpeakerFlagFlipped(AudioContext audioContext) {
    final android = audioContext.android;
    return audioContext.copy(
      android: android.copy(isSpeakerphoneOn: !android.isSpeakerphoneOn),
    );
  }

  @override
  void stop() {
    _requestSerial++;
    _player?.stop().catchError((Object e) {
      developer.log('không dừng được chuông: $e', name: 'call');
    });
  }

  @override
  void prime() {
    // Chỉ cần trên web (autoplay policy) và chỉ chạy một lần. Phát ở âm lượng 0
    // rồi dừng ngay, ngay trong cử chỉ user, để trình duyệt cho phép phần tử
    // audio này phát chuông về sau — kể cả khi cuộc gọi đến lúc tab không có
    // tương tác mới.
    if (!kIsWeb || _primed) return;
    _primed = true;
    try {
      final player = _ensurePlayer();
      player.setVolume(0);
      player
          .play(AssetSource(_incomingAsset))
          .then((_) => player.stop())
          .whenComplete(() => player.setVolume(1))
          .catchError((Object e) {
            developer.log('không prime được chuông: $e', name: 'call');
          });
    } catch (e) {
      developer.log('không prime được chuông: $e', name: 'call');
    }
  }

  @override
  void dispose() {
    _player?.dispose();
  }
}

/// Feature 017 — Điều phối vòng đời cuộc gọi phía client: gọi REST qua
/// [CallRepository], media qua [CallMediaService], nhận sự kiện call.* từ
/// global listener. Không tự quyết outcome — backend là nguồn sự thật.
class CallController extends StateNotifier<CallState> {
  static const _logName = 'call';
  static const _localRingTimeout = Duration(seconds: 60);

  final CallRepository _repo;
  final CallMediaService _media;
  final CallForegroundService _foreground;

  /// Tắt màn hình khi kề tai lúc nghe qua loa trong — nếu không, má chạm trúng
  /// nút "Kết thúc" và cúp máy giữa cuộc gọi. Xem [_syncProximityLock].
  final CallProximityService _proximity;

  /// Hiện màn gọi đè màn khoá chỉ trong lúc có cuộc gọi. Xem
  /// [_syncShowOverLockScreen].
  final CallLockScreenService _lockScreen;

  /// Feature 022 — REST client cho poll/Q&A. Optional để unit test cũ (chỉ kiểm
  /// vòng đời gọi) khởi tạo controller không cần; các hành động poll/Q&A no-op
  /// khi null.
  final CallInteractionRepository? _interaction;

  /// Dọn UI cuộc gọi native khi kết thúc (null trong unit test — chỉ có ý nghĩa
  /// trên mobile). Xem [_clearNativeCallUi].
  final CallPushService? _push;

  Timer? _ringTimer;
  Timer? _endedResetTimer;
  StreamSubscription<CallMediaState>? _mediaSub;

  /// Feature 021 — nghe sự kiện tức thời (reaction/giơ tay) + thay đổi phòng
  /// (dọn danh sách giơ tay khi có người rời).
  StreamSubscription<CallDataEvent>? _callDataSub;
  StreamSubscription<void>? _roomChangedSub;

  /// Khoá cục bộ tăng dần cho mỗi reaction đang bay.
  int _reactionIdCounter = 0;

  final CallRingtone _ringtone;

  /// Tra tên gợi nhớ người dùng đã đặt cho một userId. Tiêm từ provider vì tầng
  /// này không giữ `Ref`; null khi caller không cấp (test, dùng lại ngoài app).
  final String? Function(String userId)? _preferredNameOf;

  /// Tra tên nhóm của một hội thoại. Cùng lý do tiêm như [_preferredNameOf].
  final String? Function(String conversationId)? _roomNameOf;
  final Future<void> Function({required bool video}) _ensurePermissions;

  CallController(
    this._repo,
    this._media, {
    CallInteractionRepository? interactionRepo,
    CallRingtone? ringtone,
    Future<void> Function({required bool video})? ensurePermissions,
    CallForegroundService? foregroundService,
    CallProximityService? proximityService,
    CallLockScreenService? lockScreenService,
    CallPushService? pushService,
    String? Function(String userId)? preferredNameOf,
    String? Function(String conversationId)? roomNameOf,
  }) : _preferredNameOf = preferredNameOf,
       _roomNameOf = roomNameOf,
       _interaction = interactionRepo,
       _ringtone = ringtone ?? AudioPlayerCallRingtone(),
       _ensurePermissions = ensurePermissions ?? _requestSystemPermissions,
       _foreground = foregroundService ?? CallForegroundService(),
       _proximity = proximityService ?? CallProximityService(),
       _lockScreen = lockScreenService ?? CallLockScreenService(),
       _push = pushService,
       super(CallState.initial) {
    _mediaSub = _media.stateStream.listen(_onMediaState);
    _callDataSub = _media.callDataStream.listen(_onCallData);
    _roomChangedSub = _media.roomChangedStream.listen((_) => _onRoomChanged());
    addListener(_syncShowOverLockScreen, fireImmediately: false);
  }

  bool _showingOverLockScreen = false;

  /// Chỉ báo native ở cạnh chuyển "có cuộc gọi" ↔ "không có cuộc gọi". Không
  /// gửi `false` lúc khởi động: mở lạnh bằng nút "Nghe" khi máy đang khoá, native
  /// đã tự bật cờ trước khi Flutter chạy — tắt sớm sẽ giấu màn gọi sau màn khoá.
  void _syncShowOverLockScreen(CallState next) {
    final hasCall =
        next.phase != CallPhase.idle && next.phase != CallPhase.ended;
    if (hasCall == _showingOverLockScreen) return;
    _showingOverLockScreen = hasCall;
    unawaited(_lockScreen.setShowOverLockScreen(hasCall));
  }

  /// Feature 023 — có luồng chia sẻ màn hình nào (mình hoặc người khác) ở lần
  /// cập nhật phòng trước không — để phát hiện cạnh "vừa bắt đầu chia sẻ" và tự
  /// chuyển sang bố cục trình bày (chế độ người nói).
  bool _screenSharePresent = false;

  /// Người gọi đã tự bấm nút loa trong lúc nghe ringback → khi bên kia nghe
  /// máy giữ đúng lựa chọn đó thay vì đặt lại loa theo loại cuộc gọi.
  bool _speakerChosenWhileRinging = false;

  /// Xoá sạch entry cuộc gọi native còn sót sau khi kết thúc — nếu không, guard
  /// bận của [CallPushService] chặn nhầm cuộc gọi đến kế tiếp khi app chạy nền.
  void _clearNativeCallUi() {
    unawaited(_push?.endAllNativeCalls() ?? Future<void>.value());
  }

  // ===== Hành động của user =====

  /// Bắt đầu cuộc gọi từ màn hình chat (FR-001). Trả về true nếu đã vào
  /// luồng gọi (UI push màn hình gọi).
  Future<bool> startCall({
    String? conversationId,
    String? peerId,
    bool video = false,
    String? peerName,
    String? peerAvatarUrl,
  }) async {
    if (state.isActive) return false;
    await _ensurePermissions(video: video);

    final joinInfo = await _repo.createCall(
      conversationId: conversationId,
      peerId: peerId,
      mediaType: video ? 'video' : 'audio',
    );
    final call = joinInfo.call;
    // Gọi theo hội thoại (thay vì theo peerId) = gọi trong nhóm — nơi gọi truyền
    // đúng một trong hai (xem ChatHeader._startCall).
    final isRoomCall = conversationId != null;
    state = CallState(
      phase: call.status == 'active'
          ? CallPhase.connecting
          : CallPhase.outgoingRinging,
      callId: call.id,
      conversationId: call.conversationId,
      initiatorId: call.initiatorId,
      isRoom: isRoomCall,
      mediaType: call.mediaType,
      peerName: peerName,
      peerAvatarUrl: peerAvatarUrl,
      roomName: isRoomCall
          ? (_roomNameOf?.call(conversationId) ?? peerName)
          : null,
      cameraEnabled: video,
      // Ringback luôn ra loa ngoài, cả gọi thoại: người gọi thường cầm máy nhìn
      // màn hình lúc chờ, ở loa trong thì phải áp tai mới nghe thấy (khách báo
      // "không có chuông"). Bên kia nghe máy thì gọi thoại mới về loa trong —
      // xem [_enterInCall]. Nút loa đổi được ngay lúc đổ chuông.
      speakerOn: true,
    );
    _speakerChosenWhileRinging = false;
    // Ringback cho người gọi trong lúc chờ bên kia nghe máy — dừng khi vào đàm
    // thoại (handleStatus) hoặc khi hủy/kết thúc (_toEnded/hangUp).
    final ringingOutgoing = state.phase == CallPhase.outgoingRinging;
    if (ringingOutgoing) {
      _startRinging(outgoing: true);
    }
    // Vào phòng sẵn để đàm thoại tức thì. Micro KHÔNG bật ở đây — nó chỉ bật ở
    // [_enterInCall]: khi còn đổ chuông mà bật micro thì audio session voice
    // của WebRTC làm CÂM ringback.
    await _connectMedia(joinInfo, video: video);
    return true;
  }

  /// Tham gia cuộc gọi nhóm đang diễn ra từ banner (FR-014) — không qua
  /// luồng đổ chuông. Trả về true nếu đã vào (UI push màn hình gọi).
  Future<bool> joinOngoing({
    required String callId,
    required String? conversationId,
    required String mediaType,
    String? peerName,
  }) async {
    if (state.isActive) return false;
    await _ensurePermissions(video: false);
    state = CallState(
      phase: CallPhase.connecting,
      callId: callId,
      conversationId: conversationId,
      isRoom: true,
      mediaType: mediaType,
      peerName: peerName,
      roomName: conversationId == null
          ? null
          : _roomNameOf?.call(conversationId),
    );
    try {
      final joinInfo = await _repo.accept(callId);
      state = state.copyWith(initiatorId: joinInfo.call.initiatorId);
      await _connectMedia(joinInfo, video: false);
      return true;
    } catch (e) {
      developer.log('joinOngoing thất bại: $e', name: _logName);
      state = CallState.initial;
      rethrow;
    }
  }

  /// Mời thêm người vào cuộc gọi hiện tại (mô hình Zalo). Khách được mời chỉ
  /// tham gia phiên gọi; backend gửi call.invite + push cho họ. No-op nếu không
  /// còn trong cuộc gọi hoặc danh sách rỗng.
  Future<void> inviteParticipants(List<String> userIds) async {
    final callId = state.callId;
    if (callId == null || !state.isActive || userIds.isEmpty) return;
    await _repo.invite(callId, userIds);
  }

  /// Feature 018 — Nghe từ UI cuộc gọi native (app có thể vừa mở lạnh từ nút
  /// Nghe trên màn khóa). Không có sẵn thông tin hội thoại — lấy từ response
  /// accept. Trả về true nếu đã vào luồng gọi (caller push màn hình gọi);
  /// ném ApiException 410 khi cuộc gọi vừa kết thúc (caller hiển thị toast).
  Future<bool> acceptFromPush(String callId) async {
    // Chuông có thể hiện ở CẢ HAI nơi: UI cuộc gọi native (push) và lớp phủ
    // trong app (sự kiện Centrifugo). Bấm "Nghe" ở native trong lúc lớp phủ
    // cũng đang đổ chuông vẫn phải vào cuộc gọi — trước đây guard `isActive`
    // chặn luôn, người dùng phải bấm thêm lần nữa trên lớp phủ. Các pha còn lại
    // (đang kết nối / đang đàm thoại) vẫn bị chặn để không connect hai lần.
    final isRingingForThisCall =
        state.phase == CallPhase.incomingRinging && state.callId == callId;
    if (state.isActive && !isRingingForThisCall) return false;
    // Đặt phase NGAY (đồng bộ, trước mọi `await`) để chặn double-accept.
    // `_handleAccept` có thể chạy 2 lần gần như đồng thời (attachSession đọc
    // activeCalls + actions stream cùng phát accept). Nếu đợi sau `await`, cả
    // hai vượt qua guard `isActive` → connect LiveKit HAI lần; lần connect thứ
    // hai `disconnect()` lần đầu → server nhận CLIENT_INITIATED leave → kết
    // thúc cuộc gọi 1-1 chỉ sau vài giây (bug "đang gọi lại tự kết thúc").
    // Lớp phủ đang đổ chuông cuộc này thì GIỮ thông tin đã có (tên, avatar,
    // loại cuộc gọi) và tắt chuông, thay vì dựng state trắng.
    if (isRingingForThisCall) {
      _stopRinging();
      state = state.copyWith(phase: CallPhase.connecting);
    } else {
      state = CallState(phase: CallPhase.connecting, callId: callId);
    }
    try {
      await _ensurePermissions(video: false);
      final joinInfo = await _repo.accept(callId);
      state = state.copyWith(
        conversationId: joinInfo.call.conversationId,
        initiatorId: joinInfo.call.initiatorId,
        mediaType: joinInfo.call.mediaType,
      );
      await _connectMedia(joinInfo, video: false);
      return true;
    } catch (e) {
      developer.log('acceptFromPush thất bại: $e', name: _logName);
      state = CallState.initial;
      rethrow;
    }
  }

  /// Nhận cuộc gọi đến (FR-003). Gọi từ overlay đổ chuông.
  Future<void> acceptIncoming() async {
    final callId = state.callId;
    if (callId == null || state.phase != CallPhase.incomingRinging) return;
    // Chuyển phase NGAY (đồng bộ) để double-tap "Trả lời" không connect 2 lần
    // (xem lý do CLIENT_INITIATED leave ở [acceptFromPush]).
    state = state.copyWith(phase: CallPhase.connecting);
    _stopRinging();
    try {
      await _ensurePermissions(video: false); // video vẫn nghe được chỉ với mic
      final joinInfo = await _repo.accept(callId);
      state = state.copyWith(initiatorId: joinInfo.call.initiatorId);
      await _connectMedia(joinInfo, video: false);
    } catch (e) {
      developer.log('accept thất bại: $e', name: _logName);
      _toEnded('Không tham gia được cuộc gọi');
      rethrow;
    }
  }

  /// Từ chối cuộc gọi đến (FR-003).
  Future<void> declineIncoming() async {
    final callId = state.callId;
    if (callId == null) return;
    _stopRinging();
    state = CallState.initial;
    // Lớp phủ trong app chỉ ẩn UI native chứ không xoá entry (xem
    // [CallPushService.hideNativeIncoming]); từ chối là lúc dọn hẳn, nếu không
    // entry còn lại sẽ bị coi là "đang đổ chuông" và chặn cuộc gọi kế tiếp.
    _clearNativeCallUi();
    try {
      await _repo.decline(callId);
    } catch (e) {
      developer.log('decline thất bại (bỏ qua): $e', name: _logName);
    }
  }

  /// Kết thúc/hủy/rời tùy pha hiện tại (FR-004, FR-006).
  Future<void> hangUp() async {
    final callId = state.callId;
    final phase = state.phase;
    _traceCall(
      'hangUp callId=$callId phase=$phase '
      '→ sẽ gọi ${phase == CallPhase.outgoingRinging ? "cancel" : "leave"}',
    );
    _stopRinging();
    // Rời màn gọi NGAY: đưa state về idle trước rồi mới ngắt media/foreground.
    // Khi app vừa từ nền/khoá lên, WebSocket signaling của LiveKit thường đã bị
    // OS đóng băng → `room.disconnect()` có thể treo; nếu đặt sau await, phase
    // không về idle, CallScreen không pop → kẹt màn (loading/đơ).
    state = CallState.initial;
    unawaited(_proximity.setActive(false));
    _clearNativeCallUi();

    // Báo server NGAY, song song với việc dọn media tại chỗ. Chỉ khi server chốt
    // cuộc gọi thì máy bên kia mới nhận `call.ring.stop` / push `call_cancel` để
    // tắt màn hình cuộc gọi đến. Đặt lời gọi này SAU `_media.disconnect()` và
    // `_foreground.stop()` — hai await có thể mất tới vài giây khi WebSocket của
    // LiveKit đã bị OS đóng băng (app nền / khoá màn) — thì máy nhận vẫn đổ
    // chuông suốt quãng đó dù người gọi đã cúp.
    final serverHangUp = callId == null
        ? null
        : _notifyServerHangUp(callId, phase);

    try {
      await _media.disconnect().timeout(const Duration(seconds: 3));
    } catch (e) {
      developer.log(
        'hangUp: ngắt media lỗi/timeout (bỏ qua): $e',
        name: _logName,
      );
    }
    await _foreground.stop();
    await serverHangUp;
  }

  /// Báo server người dùng đã cúp: hủy khi còn đổ chuông, rời khi đã nối.
  ///
  /// Nuốt mọi lỗi: 410 nghĩa là backend đã chốt trước (bên kia cúp / hết giờ đổ
  /// chuông), còn lỗi mạng thì webhook LiveKit và job ring timeout vẫn chốt hộ.
  /// Thời gian của lời gọi này là số đo quan trọng khi truy "vì sao máy bên kia
  /// còn đổ chuông sau khi mình đã cúp": chuông chỉ tắt sau khi server chốt
  /// cuộc gọi, nên mọi giây ở đây là một giây chuông kêu thừa.
  Future<void> _notifyServerHangUp(String callId, CallPhase phase) async {
    final action = phase == CallPhase.outgoingRinging ? 'cancel' : 'leave';
    final elapsed = Stopwatch()..start();
    try {
      if (phase == CallPhase.outgoingRinging) {
        await _repo.cancel(callId);
      } else {
        await _repo.leave(callId);
      }
      _traceCall('hangUp: $action xong sau ${elapsed.elapsedMilliseconds}ms');
    } on ApiException catch (e) {
      _traceCall(
        'hangUp: $action trả ${e.code} sau ${elapsed.elapsedMilliseconds}ms '
        '(bỏ qua)',
      );
    } catch (e) {
      _traceCall(
        'hangUp: $action thất bại sau ${elapsed.elapsedMilliseconds}ms '
        '(bỏ qua): $e',
      );
    }
  }

  Future<void> toggleMicrophone() => setMicrophoneEnabled(!state.micEnabled);

  /// Đặt micro về đúng trạng thái [enabled]. Dùng khi nguồn ra lệnh đã mang sẵn
  /// trạng thái đích (nút tắt tiếng trên màn hình cuộc gọi của hệ thống) —
  /// "đảo trạng thái" ở đó sẽ lệch ngay khi hai bên lỡ một nhịp.
  Future<void> setMicrophoneEnabled(bool enabled) async {
    if (!state.isActive || state.micEnabled == enabled) return;
    // Đang đổ chuông gọi đi: micro còn hoãn — chỉ ghi nhận lựa chọn, [_enterInCall]
    // đọc lại nó lúc bên kia nghe máy. Publish ngay sẽ làm câm ringback.
    if (!_isOutgoingRinging) {
      await _media.setMicrophoneEnabled(enabled);
    }
    state = state.copyWith(micEnabled: enabled);
  }

  Future<void> toggleSpeakerphone() async {
    final next = !state.speakerOn;
    await _media.setSpeakerphoneOn(next);
    state = state.copyWith(speakerOn: next);
    // Đang đổ chuông gọi đi: phát lại ringback với đường ra mới.
    // - Android: WebRTC chưa vào chế độ đàm thoại nên lệnh đổi loa ở trên chỉ
    //   được ghi nhớ; ringback tự chọn loa qua audio context của nó.
    // - iOS: đổi loa làm LiveKit đặt lại audio session theo số track âm thanh —
    //   lúc này chưa có track nào nên nó chọn `soloAmbient`, bị công tắc Im
    //   lặng tắt tiếng → câm ringback; phát lại để chuông đặt lại session.
    if (_isOutgoingRinging) {
      _speakerChosenWhileRinging = true;
      _startRinging(outgoing: true);
    }
    await _syncProximityLock();
  }

  /// Người gọi đang chờ bên kia bắt máy — pha duy nhất micro bị hoãn và ringback
  /// đang phát. Mọi thao tác chạm audio session của WebRTC (bật micro, đổi loa)
  /// trong pha này đều làm câm ringback.
  bool get _isOutgoingRinging => state.phase == CallPhase.outgoingRinging;

  Future<void> toggleCamera() async {
    final next = !state.cameraEnabled;
    if (next) {
      await _ensurePermissions(video: true);
    }
    await _media.setCameraEnabled(next);
    state = state.copyWith(cameraEnabled: next);
    await _syncProximityLock();
  }

  Future<void> switchCamera() => _media.switchCamera();

  // ===== Feature 021 — Tương tác trong cuộc gọi =====

  /// Thả một emoji reaction (FR-006). Hiển thị ngay trên ô của mình (lạc quan —
  /// FR-008) rồi phát lossy tới người khác.
  Future<void> sendReaction(String emoji) async {
    final me = _media.localIdentity;
    if (me != null) _addFlyingReaction(me, emoji);
    await _media.publishCallData(CallDataType.reaction, {
      'emoji': emoji,
    }, reliable: false);
  }

  /// Bật/tắt trạng thái giơ tay của mình (FR-009). Cập nhật lạc quan rồi phát
  /// reliable (không được mất).
  Future<void> toggleRaisedHand() async {
    final me = _media.localIdentity;
    if (me == null) return;
    final next = !state.isHandRaisedBy(me);
    _setHandRaised(me, next);
    await _media.publishCallData(CallDataType.hand, {
      'raised': next,
    }, reliable: true);
  }

  /// Đổi giữa chế độ lưới và người nói (FR-014). Đổi trang về đầu để tránh lệch.
  void toggleViewMode() {
    final next = state.viewMode == CallViewMode.grid
        ? CallViewMode.speaker
        : CallViewMode.grid;
    state = state.copyWith(
      viewMode: next,
      currentPage: 0,
      clearSpotlight: true,
    );
  }

  /// Chạm vào một ô để phóng to người đó; chạm lại đúng ô đang lớn → về lưới.
  /// Đây là cử chỉ thay cho nút đổi chế độ xem (đang ẩn) — người dùng luôn có
  /// đường ra khỏi chế độ người nói.
  void toggleSpotlight(String identity) {
    final alreadySpotlighted =
        state.viewMode == CallViewMode.speaker &&
        state.spotlightIdentity == identity;
    if (alreadySpotlighted) {
      state = state.copyWith(
        viewMode: CallViewMode.grid,
        currentPage: 0,
        clearSpotlight: true,
      );
      return;
    }
    state = state.copyWith(
      viewMode: CallViewMode.speaker,
      spotlightIdentity: identity,
    );
  }

  /// Chuyển tới trang lưới [page] (FR-017). Không kẹp biên ở đây — UI tự kẹp
  /// theo số trang thực tế.
  void setCallPage(int page) {
    if (page < 0 || page == state.currentPage) return;
    state = state.copyWith(currentPage: page);
  }

  void _onCallData(CallDataEvent event) {
    if (!state.isActive) return;
    // Bỏ qua sự kiện từ người không còn trong phòng (FR-005).
    if (!_media.participantIdentities().contains(event.from)) return;
    switch (event.type) {
      case CallDataType.reaction:
        final emoji = event.emoji;
        if (emoji != null) _addFlyingReaction(event.from, emoji);
      case CallDataType.hand:
        final raised = event.handRaised;
        if (raised != null) _setHandRaised(event.from, raised);
      case CallDataType.screenShareTakeover:
        // Người khác giành lượt trình bày → nếu MÌNH đang chia sẻ thì tự dừng
        // để chỉ còn một luồng (FR-010). Không chia sẻ thì bỏ qua.
        if (state.isSharingScreen) unawaited(stopShare());
    }
  }

  void _addFlyingReaction(String targetIdentity, String emoji) {
    final reactions = [...state.flyingReactions];
    // Chống spam: vượt trần mỗi ô thì bỏ emoji cũ nhất của ô đó (SC-007).
    final onThisTile = reactions
        .where((r) => r.targetIdentity == targetIdentity)
        .toList();
    if (onThisTile.length >= kMaxReactionsPerTile) {
      reactions.remove(onThisTile.first);
    }
    final id = _reactionIdCounter++;
    reactions.add(
      FlyingReaction(id: id, targetIdentity: targetIdentity, emoji: emoji),
    );
    state = state.copyWith(flyingReactions: reactions);
    // Tự gỡ sau khi hết hiệu ứng (FR-007).
    Timer(kReactionTtl, () => _removeFlyingReaction(id));
  }

  void _removeFlyingReaction(int id) {
    if (!state.flyingReactions.any((r) => r.id == id)) return;
    state = state.copyWith(
      flyingReactions: state.flyingReactions
          .where((r) => r.id != id)
          .toList(growable: false),
    );
  }

  void _setHandRaised(String identity, bool raised) {
    final hands = [...state.raisedHands];
    final index = hands.indexWhere((h) => h.identity == identity);
    if (raised) {
      if (index == -1) {
        hands.add(RaisedHand(identity: identity, raisedAt: DateTime.now()));
      }
    } else if (index != -1) {
      hands.removeAt(index);
    }
    state = state.copyWith(raisedHands: hands);
  }

  /// Dọn người đã rời khỏi danh sách giơ tay (FR-011).
  void _pruneRaisedHands() {
    if (state.raisedHands.isEmpty) return;
    final present = _media.participantIdentities().toSet();
    final pruned = state.raisedHands
        .where((h) => present.contains(h.identity))
        .toList(growable: false);
    if (pruned.length != state.raisedHands.length) {
      state = state.copyWith(raisedHands: pruned);
    }
  }

  // ===== Feature 023 — Chia sẻ màn hình =====

  /// Xử lý mỗi khi phòng thay đổi: thoát pha đổ chuông khi bên kia đã vào phòng,
  /// dọn danh sách giơ tay + đồng bộ trạng thái chia sẻ màn hình với track thật
  /// của LiveKit.
  void _onRoomChanged() {
    if (!state.isActive) return;
    _enterInCallIfPeerJoined();
    _pruneRaisedHands();
    _reconcileScreenShare();
  }

  /// Đồng bộ UI với luồng chia sẻ thật:
  /// - Người dùng có thể dừng chia sẻ qua thanh điều khiển của trình duyệt (Web)
  ///   → track bị huỷ nhưng cờ `isSharingScreen` chưa tắt → reset (FR-007).
  /// - Khi vừa có người bắt đầu chia sẻ (mình hoặc người khác) → tự chuyển sang
  ///   bố cục trình bày (chế độ người nói), nhưng vẫn cho người xem đổi lại
  ///   lưới/người-nói tuỳ ý (FR-005a).
  void _reconcileScreenShare() {
    if (state.isSharingScreen && !_media.isLocalScreenSharing) {
      state = state.copyWith(isSharingScreen: false);
    }
    final presentNow = _media.screenShareTiles().isNotEmpty;
    if (presentNow && !_screenSharePresent) {
      // Cạnh lên: vừa xuất hiện chia sẻ → đưa ô lớn lên (chế độ người nói).
      if (state.viewMode == CallViewMode.grid) {
        state = state.copyWith(viewMode: CallViewMode.speaker);
      }
    } else if (!presentNow && _screenSharePresent) {
      // Cạnh xuống: hết chia sẻ → trả về lưới. Bắt buộc phải tự trả về vì nút
      // đổi chế độ xem đang ẩn (kShowCallViewModeButton) — nếu không, cuộc gọi
      // kẹt vĩnh viễn ở bố cục người nói sau lần chia sẻ đầu tiên.
      if (state.viewMode == CallViewMode.speaker) {
        state = state.copyWith(
          viewMode: CallViewMode.grid,
          currentPage: 0,
          clearSpotlight: true,
        );
      }
    }
    _screenSharePresent = presentNow;
  }

  /// Bắt đầu chia sẻ màn hình (FR-001/002). [sourceId] chỉ dùng trên desktop
  /// (id nguồn người dùng chọn từ picker); Web bỏ trống để trình duyệt tự hỏi
  /// nguồn. Nếu đang có người khác chia sẻ, người gọi PHẢI xác nhận thay thế
  /// trước khi gọi (một người trình bày tại một thời điểm — FR-010); khi đó
  /// [notifyTakeover] = true để phát tín hiệu cho người kia tự dừng.
  Future<void> startShare({
    String? sourceId,
    bool notifyTakeover = false,
  }) async {
    if (!state.isActive) return;
    if (notifyTakeover) {
      await _media.publishCallData(
        CallDataType.screenShareTakeover,
        const {},
        reliable: true,
      );
    }
    await _media.startScreenShare(sourceId: sourceId);
    state = state.copyWith(isSharingScreen: true);
  }

  /// Dừng chia sẻ màn hình của mình (FR-007).
  Future<void> stopShare() async {
    await _media.stopScreenShare();
    state = state.copyWith(isSharingScreen: false);
  }

  /// Có người khác đang chia sẻ không — UI dùng để hỏi xác nhận thay thế (FR-010).
  bool get someoneElseSharing => _media.hasRemoteScreenShare;

  /// Chính mình có đang chia sẻ màn hình không — UI đọc lúc bấm nút để quyết
  /// định bắt đầu hay dừng.
  bool get isSharingScreen => state.isSharingScreen;

  // ===== Feature 022 — Bình chọn & Hỏi–Đáp =====
  //
  // Hành động (tạo/vote/đóng/đặt câu hỏi/upvote/đánh dấu) đi qua REST và LẤY
  // response làm nguồn sự thật tức thời cho người vừa thao tác (số phiếu, myVote,
  // upvotedByMe). Người khác cập nhật qua sự kiện realtime bên dưới. Controller
  // KHÔNG tự cộng trừ voteCount/upvoteCount — chỉ hiển thị dữ liệu server trả.

  /// Nạp snapshot bình chọn khi mở sheet lần đầu / join giữa chừng (FR-015/016).
  Future<void> loadPollSnapshot() async {
    final callId = state.callId;
    final interaction = _interaction;
    if (callId == null || interaction == null) return;
    try {
      final snapshot = await interaction.getPolls(callId);
      state = state.copyWith(
        activePoll: snapshot.activePoll ?? state.activePoll,
        pollHistory: snapshot.history,
      );
    } catch (e) {
      developer.log('loadPollSnapshot thất bại: $e', name: _logName);
    }
  }

  /// Nạp snapshot câu hỏi khi mở sheet lần đầu / join giữa chừng (FR-015/016).
  Future<void> loadQuestionSnapshot() async {
    final callId = state.callId;
    final interaction = _interaction;
    if (callId == null || interaction == null) return;
    try {
      final questions = await interaction.getQuestions(callId);
      state = state.copyWith(questions: sortQuestions(questions));
    } catch (e) {
      developer.log('loadQuestionSnapshot thất bại: $e', name: _logName);
    }
  }

  /// Tạo bình chọn [host] (FR-001). Response là poll vừa mở → hiển thị ngay.
  Future<void> createPoll({
    required String question,
    required String type,
    required List<String> options,
  }) async {
    final callId = state.callId;
    final interaction = _interaction;
    if (callId == null || interaction == null) return;
    final poll = await interaction.createPoll(
      callId,
      question: question,
      type: type,
      options: options,
    );
    state = state.copyWith(activePoll: poll);
  }

  /// Bỏ phiếu [participant] (FR-003). Response có `myVote` → khoá phiếu tại chỗ.
  Future<void> submitVote(String pollId, List<String> optionIds) async {
    final callId = state.callId;
    final interaction = _interaction;
    if (callId == null || interaction == null) return;
    final poll = await interaction.vote(callId, pollId, optionIds);
    _replacePoll(poll);
  }

  /// Đóng bình chọn [host] (FR-006).
  Future<void> closePoll(String pollId) async {
    final callId = state.callId;
    final interaction = _interaction;
    if (callId == null || interaction == null) return;
    final poll = await interaction.closePoll(callId, pollId);
    _replacePoll(poll);
  }

  /// Đặt câu hỏi Q&A [participant] (FR-009). Response được gộp vào danh sách.
  Future<void> askQuestion(String text) async {
    final callId = state.callId;
    final interaction = _interaction;
    if (callId == null || interaction == null) return;
    final question = await interaction.askQuestion(callId, text);
    _upsertQuestion(question);
  }

  /// Upvote / rút lại [participant] (FR-013a). Response mang `upvotedByMe` chuẩn.
  Future<void> upvoteQuestion(String questionId, {required bool up}) async {
    final callId = state.callId;
    final interaction = _interaction;
    if (callId == null || interaction == null) return;
    final question = await interaction.upvoteQuestion(
      callId,
      questionId,
      up: up,
    );
    _upsertQuestion(question);
  }

  /// Đánh dấu đã/chưa trả lời [host] (FR-012).
  Future<void> answerQuestion(
    String questionId, {
    required bool answered,
  }) async {
    final callId = state.callId;
    final interaction = _interaction;
    if (callId == null || interaction == null) return;
    final question = await interaction.answerQuestion(
      callId,
      questionId,
      answered: answered,
    );
    _upsertQuestion(question);
  }

  /// `call.poll.*` — cập nhật bình chọn từ người khác (SC-001/002). Khử trùng
  /// theo `poll.id`; `results`/`closed` chỉ mang kết quả nên gộp vào poll đang
  /// hiển thị thay vì thay mới (giữ câu hỏi/kiểu/myVote — R-realtime).
  void handlePollEvent(CallPollEvent event) {
    if (state.callId != event.callId) return;
    final incoming = event.poll;
    if (event.isOpened) {
      // Poll mới (hoặc replay của chính poll đang mở) → thay bằng snapshot đầy đủ,
      // giữ myVote nếu là cùng poll mình đã bỏ phiếu.
      final keepMyVote = state.activePoll?.id == incoming.id
          ? state.activePoll?.myVote
          : null;
      state = state.copyWith(
        activePoll: keepMyVote == null
            ? incoming
            : incoming.withMyVote(keepMyVote),
      );
      return;
    }
    final current = state.activePoll;
    if (current == null || current.id != incoming.id) return;
    state = state.copyWith(
      activePoll: current.applyResults(
        closed: incoming.closed,
        options: incoming.options,
      ),
    );
  }

  /// `call.qa.*` — cập nhật Q&A từ người khác (SC-006). `created` chèn câu hỏi
  /// mới (khử trùng theo id); `updated` gộp answered/upvoteCount vào câu đang có.
  void handleQuestionEvent(CallQaEvent event) {
    if (state.callId != event.callId) return;
    if (event.isCreated) {
      final created = event.created;
      if (created != null) _upsertQuestion(created);
      return;
    }
    final index = state.questions.indexWhere((q) => q.id == event.questionId);
    if (index == -1) return;
    final updated = state.questions[index].applyUpdate(
      answered: event.answered,
      upvoteCount: event.upvoteCount,
    );
    final next = [...state.questions]..[index] = updated;
    state = state.copyWith(questions: sortQuestions(next));
  }

  /// Thay poll đang hiển thị bằng kết quả vote/đóng của chính mình (nguồn sự
  /// thật từ response REST — có myVote/closed mới nhất).
  void _replacePoll(PollView poll) {
    state = state.copyWith(activePoll: poll);
  }

  /// Chèn mới hoặc thay câu hỏi theo id, rồi xếp lại ưu tiên theo upvote.
  void _upsertQuestion(QuestionView question) {
    final next = [...state.questions];
    final index = next.indexWhere((q) => q.id == question.id);
    if (index == -1) {
      next.add(question);
    } else {
      next[index] = question;
    }
    state = state.copyWith(questions: sortQuestions(next));
  }

  // ===== Sự kiện realtime (từ global_chat_listener) =====

  /// `call.invite` — đổ chuông (FR-002). Đang bận thì bỏ qua (backend cũng
  /// không mời người bận; đây là guard đua nhau phía client).
  void handleInvite(CallInviteEvent event) {
    if (state.isActive) return;
    state = CallState(
      phase: CallPhase.incomingRinging,
      callId: event.callId,
      conversationId: event.conversationId,
      initiatorId: event.initiatorId,
      isRoom: event.isRoom,
      mediaType: event.mediaType,
      // Sự kiện mang tên hiển thị toàn cục của người gọi; nếu người nhận đã đặt
      // tên gợi nhớ cho họ thì màn hình gọi đến phải gọi đúng cái tên đó — nếu
      // không, gọi ĐI hiện "Bố" mà gọi ĐẾN lại hiện tên thật.
      peerName:
          _preferredNameOf?.call(event.initiatorId) ?? event.initiatorName,
      peerAvatarUrl: event.initiatorAvatarUrl,
      // Tiêu đề là tên NGƯỜI gọi, nên tên nhóm là thứ duy nhất cho người nhận
      // biết cuộc gọi đến từ nhóm nào. Ưu tiên tên trong danh sách hội thoại
      // (đã áp tên gợi nhớ của người nhận), lùi về tên server gửi kèm khi không
      // tra được — khách được mời vào cuộc gọi không phải thành viên nhóm nên
      // không có hội thoại đó trong danh sách.
      roomName: event.isRoom
          ? (_roomNameOf?.call(event.conversationId) ?? event.conversationName)
          : null,
    );
    _startRinging();
    // Chống "chuông ma": tự đóng nếu 60s không có call.ring.stop (backend chết
    // giữa chừng, mất mạng…) — client không kẹt chuông (invariant #2 contract).
    _ringTimer?.cancel();
    _ringTimer = Timer(_localRingTimeout, () {
      if (state.phase == CallPhase.incomingRinging) {
        _toEnded(currentL10n().missedCall);
      }
    });
  }

  /// Màn hình cuộc gọi của hệ thống (CallKit) vừa nhận đổ chuông cho [callId]:
  /// lớp phủ trong app nhường lại để không có hai nơi cùng reo. Cuộc gọi KHÔNG
  /// bị từ chối — người dùng nghe / từ chối trên màn hình của hệ thống.
  void yieldRingingToSystemUi(String callId) {
    if (state.phase != CallPhase.incomingRinging || state.callId != callId) {
      return;
    }
    _stopRinging();
    state = CallState.initial;
  }

  /// `call.ring.stop` — dừng chuông trên thiết bị này (FR-021).
  void handleRingStop(CallRingStopEvent event) {
    // UI cuộc gọi native (callkit) sống ĐỘC LẬP với state của controller: khi
    // app ở nền hoặc máy khoá, chuông do nó đổ còn state ở đây vẫn là initial.
    // Vì vậy phải dọn nó TRƯỚC guard bên dưới — nếu không, người gọi hủy máy mà
    // màn hình "Nghe / Từ chối" trên máy nhận vẫn nằm nguyên đó cho tới khi hết
    // 60 giây ring timeout. Đây là đường thứ hai bên cạnh push `call_cancel`:
    // push có thể tới muộn hoặc bị OEM trì hoãn, còn sự kiện này về ngay khi
    // Centrifugo còn kết nối, và về lại qua recovery replay khi app resume.
    //
    // An toàn với mọi `reason`, kể cả `accepted_elsewhere` (cuộc gọi vẫn sống):
    // endCall của plugin có thể phát broadcast "từ chối", nhưng backend bỏ qua
    // decline của người đã ở trạng thái JOINED (xem CallLifecycleService.decline).
    unawaited(_push?.endNativeIncoming(event.callId) ?? Future<void>.value());

    if (state.phase != CallPhase.incomingRinging ||
        state.callId != event.callId) {
      return;
    }
    _stopRinging();
    switch (event.reason) {
      case 'accepted_elsewhere':
      case 'declined_elsewhere':
        state = CallState.initial; // đã xử lý ở thiết bị khác — im lặng
      case 'timeout':
        _toEnded(currentL10n().missedCall);
      default:
        state = CallState.initial;
    }
  }

  /// `call.status` — trạng thái cuộc gọi hiện tại thay đổi.
  void handleStatus(CallStatusEvent event) {
    _traceCall(
      'call.status callId=${event.callId} status=${event.status} '
      'participantCount=${event.participantCount} '
      'phaseHiệnTại=${state.phase} callIdHiệnTại=${state.callId}',
    );
    if (state.callId != event.callId) return;
    if (!event.isLive) {
      developer.log(
        'handleStatus KẾT THÚC: callId=${event.callId} status=${event.status} '
        'participantCount=${event.participantCount} phase=${state.phase}',
        name: _logName,
      );
      if (state.isActive && state.phase != CallPhase.incomingRinging) {
        _media.disconnect();
        _toEnded(_endReasonLabel());
      } else if (state.phase == CallPhase.incomingRinging) {
        _stopRinging();
        state = CallState.initial;
      }
      return;
    }
    state = state.copyWith(participantCount: event.participantCount);
    // Bên kia nghe máy trong lúc mình đang chờ → vào đàm thoại, tắt ringback.
    if (state.phase == CallPhase.outgoingRinging &&
        event.participantCount >= 2) {
      _enterInCall();
    }
  }

  // ===== Nội bộ =====

  /// Người kia đã vào phòng media trong lúc mình còn đổ chuông → vào đàm thoại
  /// ngay, không chờ `call.status`.
  ///
  /// Đường chính là sự kiện `call.status` qua Centrifugo ([handleStatus]), nhưng
  /// nó có thể tới trễ hoặc mất hẳn (kênh hội thoại chưa được subscribe khi DM
  /// vừa được tạo, WebSocket bị OS đóng băng lúc màn hình tắt, outbox dispatch
  /// nghẽn). Mất sự kiện đó thì micro không bao giờ được bật → bên kia không
  /// nghe thấy gì trong khi mình vẫn thấy "Đang đổ chuông". Sự có mặt của
  /// participant trong phòng LiveKit là bằng chứng chắc chắn hơn nhiều.
  void _enterInCallIfPeerJoined() {
    if (state.phase != CallPhase.outgoingRinging) return;
    if (!_media.hasRemoteParticipants) return;
    developer.log(
      'bên kia đã vào phòng LiveKit — vào đàm thoại không chờ call.status',
      name: _logName,
    );
    _enterInCall();
  }

  /// Vào đàm thoại — điểm hội tụ DUY NHẤT của mọi đường dẫn tới [CallPhase.inCall]
  /// (bên kia nghe máy, mình vừa nối media xong, fallback từ LiveKit). Gom lại
  /// một chỗ để ba việc luôn đi cùng nhau: tắt chuông, bật micro đã bị hoãn
  /// trong lúc đổ chuông, và chọn đường ra âm thanh.
  void _enterInCall() {
    // Mặc định theo loại cuộc gọi. Riêng người gọi đã tự bấm nút loa trong lúc
    // nghe ringback → giữ đúng lựa chọn đó, đừng bật/tắt loa sau lưng họ.
    final keepRingingChoice = _isOutgoingRinging && _speakerChosenWhileRinging;
    final speakerOn = keepRingingChoice ? state.speakerOn : state.isVideo;
    _stopRinging();
    state = state.copyWith(
      phase: CallPhase.inCall,
      connectedAt: state.connectedAt ?? DateTime.now(),
    );
    unawaited(_publishMicrophone());
    unawaited(_applyAudioRoute(speakerOn: speakerOn));
  }

  /// Bật micro khi vào đàm thoại — điểm DUY NHẤT publish micro lúc bắt đầu cuộc
  /// gọi (gọi đi hoãn tới lúc bên kia nghe máy để không câm ringback; nghe máy
  /// thì chạy ngay sau khi vào phòng).
  ///
  /// Không chặn và không giết cuộc gọi: publish có thể mất nhiều giây hoặc quá
  /// hạn trên mạng chập chờn (xem [CallMediaService.enableMicrophoneWithRetry]).
  /// Hỏng hẳn thì đưa nút micro về trạng thái TẮT — thà người dùng thấy mình
  /// đang tắt tiếng và bấm bật lại, còn hơn nói vào khoảng không.
  Future<void> _publishMicrophone() async {
    if (!state.micEnabled) return; // user đã tự tắt tiếng từ trước
    final published = await _media.enableMicrophoneWithRetry();
    // Publish mất vài giây; màn hình gọi có thể đã bị tháo trong lúc chờ.
    if (!mounted) return;
    if (!published && state.isActive) {
      _traceCall('không publish được micro — đưa nút micro về TẮT');
      state = state.copyWith(micEnabled: false);
    }
  }

  /// Chọn đường ra âm thanh khi vào đàm thoại (mặc định: gọi thoại áp tai như
  /// cuộc gọi điện thoại, gọi video ra loa ngoài). PHẢI đặt tường minh — LiveKit
  /// mặc định loa ngoài, nếu không set thì UI (nút loa) hiển thị ngược với thực
  /// tế và lần bấm đầu tiên của user không đổi được gì. Web/desktop bỏ qua an
  /// toàn.
  Future<void> _applyAudioRoute({required bool speakerOn}) async {
    await _media.setSpeakerphoneOn(speakerOn);
    // Đổi đường ra âm thanh là thao tác platform; cuộc gọi có thể đã kết thúc
    // và controller bị dispose trước khi nó trả về.
    if (!mounted) return;
    state = state.copyWith(speakerOn: speakerOn);
    unawaited(_syncProximityLock());
  }

  /// Khoá màn hình theo cảm biến tiệm cận đúng lúc người dùng thực sự kề máy
  /// vào tai: đang đàm thoại, nghe qua loa trong, không có hình để nhìn. Bật
  /// loa ngoài hoặc bật camera thì người dùng nhìn màn hình → trả về bình
  /// thường. Thiếu bước này thì má chạm nút "Kết thúc" làm cúp máy giữa chừng.
  Future<void> _syncProximityLock() async {
    if (!mounted) return;
    // Đổ chuông gọi đi cũng tính: tắt loa ngoài lúc chờ thì ringback ra loa
    // trong, người gọi kề máy vào tai — má chạm trúng nút "Hủy" là cúp máy.
    final listeningAtEar =
        state.phase == CallPhase.inCall || _isOutgoingRinging;
    final shouldLock =
        listeningAtEar && !state.speakerOn && !state.cameraEnabled;
    await _proximity.setActive(shouldLock);
  }

  Future<void> _connectMedia(
    CallJoinInfo joinInfo, {
    required bool video,
  }) async {
    // Bật foreground service TRƯỚC khi vào phòng, không phải sau: Android 9+
    // chặn app đang ở nền dùng micro, mà luồng bấm "Nghe" trên UI cuộc gọi
    // native thường chạy lúc app vừa được đánh thức/cold-start ở nền. Ngoài ra
    // service giữ mic/camera sống khi màn hình tắt.
    unawaited(_foreground.start(video: video));
    try {
      await _media.connect(
        url: joinInfo.livekitUrl,
        token: joinInfo.livekitToken,
      );
    } catch (e) {
      _traceCall('KHÔNG vào được phòng LiveKit: $e');
      developer.log('kết nối media thất bại: $e', name: _logName);
      await hangUp();
      rethrow;
    }
    // Camera bật SAU và không chặn: publish video có thể chậm/hỏng riêng, nhưng
    // cuộc gọi vẫn phải sống với âm thanh (cùng lý do như micro).
    if (video) {
      unawaited(_media.setCameraEnabled(true));
    }
    if (state.phase == CallPhase.connecting) {
      _enterInCall();
    }
  }

  /// Gọi từ màn hình cuộc gọi khi app quay lại foreground: OS thường dừng camera
  /// capturer lúc nền → remote thấy khung đen/đơ. Republish video track và bật
  /// lại micro theo trạng thái UI. No-op nếu không còn trong cuộc gọi.
  Future<void> onAppResumed() async {
    if (!state.isActive) return;
    if (state.cameraEnabled) {
      await _media.restartLocalVideo();
    }
    // Đang đổ chuông gọi đi thì micro còn hoãn tới lúc bên kia nghe máy. Bật ở
    // đây (người gọi vừa tắt/mở màn hình hay quay lại app trong lúc chờ) sẽ làm
    // câm ringback và phát tiếng mình đi trước khi bên kia nghe.
    if (_isOutgoingRinging) return;
    await _media.setMicrophoneEnabled(state.micEnabled);
  }

  void _onMediaState(CallMediaState mediaState) {
    _traceCall('media=$mediaState phase=${state.phase}');
    if (!state.isActive) return;
    switch (mediaState) {
      case CallMediaState.reconnecting:
        state = state.copyWith(reconnecting: true);
      case CallMediaState.connected:
        state = state.copyWith(reconnecting: false);
      case CallMediaState.disconnected:
        // Rớt hẳn khỏi room khi đang gọi → backend sẽ chốt outcome; client
        // hiển thị kết thúc ngay cho khỏi treo UI.
        if (state.phase == CallPhase.inCall) {
          _toEnded(currentL10n().disconnected);
        }
      case CallMediaState.connecting:
        break;
    }
  }

  String _endReasonLabel() {
    return switch (state.phase) {
      CallPhase.outgoingRinging => currentL10n().callNoAnswer,
      _ => currentL10n().callEnded,
    };
  }

  void _toEnded(String reason) {
    _traceCall('_toEnded reason="$reason" phaseTrước=${state.phase}');
    developer.log(
      '_toEnded: reason="$reason" phaseTrước=${state.phase}',
      name: _logName,
    );
    _stopRinging();
    unawaited(_foreground.stop());
    unawaited(_proximity.setActive(false));
    _clearNativeCallUi();
    state = state.copyWith(phase: CallPhase.ended, endReason: reason);
    _endedResetTimer?.cancel();
    _endedResetTimer = Timer(const Duration(seconds: 2), () {
      if (state.phase == CallPhase.ended) {
        state = CallState.initial;
      }
    });
  }

  /// FR-019 — thiếu quyền micro thì không bắt đầu/tham gia cuộc gọi.
  /// Web + macOS: không có plugin `permission_handler` cho hai nền tảng này;
  /// WebRTC (getUserMedia) tự kích hoạt hộp thoại xin quyền native khi publish
  /// track — macOS dựa trên NSCamera/NSMicrophoneUsageDescription + entitlements
  /// camera/audio-input. Gọi `permission_handler` ở đây sẽ ném
  /// MissingPluginException trên macOS và chặn cuộc gọi trước khi tới LiveKit.
  static Future<void> _requestSystemPermissions({required bool video}) async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.macOS) return;
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      throw CallPermissionDeniedException(
        permanentlyDenied: mic.isPermanentlyDenied,
      );
    }
    if (video) {
      final camera = await Permission.camera.request();
      if (!camera.isGranted) {
        throw CallPermissionDeniedException(
          permanentlyDenied: camera.isPermanentlyDenied,
        );
      }
    }
  }

  void _startRinging({bool outgoing = false}) {
    _ringtone.start(outgoing: outgoing, speakerOn: state.speakerOn);
  }

  /// Web: mở khóa audio trên cử chỉ đầu tiên của user (gọi từ app root) để chuông
  /// cuộc gọi đến không bị autoplay policy của trình duyệt chặn.
  void primeAudio() => _ringtone.prime();

  void _stopRinging() {
    _ringTimer?.cancel();
    _ringTimer = null;
    _ringtone.stop();
  }

  @override
  void dispose() {
    _ringTimer?.cancel();
    _endedResetTimer?.cancel();
    _mediaSub?.cancel();
    _callDataSub?.cancel();
    _roomChangedSub?.cancel();
    _ringtone.dispose();
    super.dispose();
  }
}
