import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../data/models/conversation_summary.dart';
import '../data/models/message.dart';
import '../data/models/conversation_info.dart';
import '../data/models/shared_item.dart';
import '../data/models/bookmark_entry.dart';
import '../data/models/meeting.dart';
import '../data/models/task.dart';
import '../data/models/user.dart';
import '../core/utils/diag_log.dart';
import 'app_secure_storage.dart';

final localCacheServiceProvider = Provider<LocalCacheService>((ref) {
  return LocalCacheService();
});

class LocalCacheService {
  static const _boxName = 'local_cache_box';
  static const _conversationsKey = 'cached_conversations';
  static const _messagesKeyPrefix = 'cached_messages_';
  static const _encryptionKeyKey = 'hive_encryption_key';
  static const _backgroundKeyPrefix = 'chat_bg_';
  static const _infoKeyPrefix = 'cached_info_';
  static const _infoPeerKeyPrefix = 'cached_info_peer_';
  static const _mediaKeyPrefix = 'cached_media_';
  static const _filesKeyPrefix = 'cached_files_';
  static const _linksKeyPrefix = 'cached_links_';
  static const _bookmarksKey = 'cached_bookmarks';
  static const _meetingsKey = 'cached_meetings';
  static const _tasksKey = 'cached_tasks';
  static const _meKey = 'cached_me';

  static const _secureStorage = appSecureStorage;

  late final bool _useFallback;
  final Map<String, dynamic> _fallbackMemoryDb = {};
  Box? _openBox;

  LocalCacheService({bool? useFallback}) {
    _useFallback = useFallback ?? _detectTest();
  }

  Future<void> init() async {
    if (_useFallback) return;
    try {
      _openBox = await _box;
      await _checkAndCleanupCacheOnUserSwitch();
    } catch (e) {
      debugPrint('LocalCacheService init error: $e');
    }
  }

  Future<void> _checkAndCleanupCacheOnUserSwitch() async {
    try {
      final rawUserId = await _secureStorage.read(key: 'user_id');
      // Chuỗi rỗng = chưa đăng nhập, cùng quy ước với `AuthStorage._valueOrNull`.
      final currentUserId = (rawUserId == null || rawUserId.isEmpty)
          ? null
          : rawUserId;
      final cachedUserId = _openBox?.get('last_cached_user_id') as String?;

      if (currentUserId != null && currentUserId != cachedUserId) {
        debugPrint(
          'User switch detected in cache. Wiping cache of user: $cachedUserId to log in user: $currentUserId',
        );
        await _openBox?.clear();
        await _openBox?.put('last_cached_user_id', currentUserId);
      } else if (currentUserId == null && cachedUserId != null) {
        debugPrint('No active user logged in. Wiping cache: $cachedUserId');
        await _openBox?.clear();
      } else if (currentUserId != null && cachedUserId == null) {
        await _openBox?.put('last_cached_user_id', currentUserId);
      }
    } catch (e) {
      debugPrint('Failed to check user switch in cache: $e');
    }
  }

  @visibleForTesting
  Future<List<int>?> getOrGenerateEncryptionKeyForTesting() =>
      _getOrGenerateEncryptionKey();

  /// Khoá mã hoá Hive dùng chung cho các box khác cần cùng mức bảo vệ (hàng đợi
  /// gửi tin — feature 033). `null` khi secure storage không dùng được.
  Future<List<int>?> hiveEncryptionKey() => _getOrGenerateEncryptionKey();

  /// `true` khi chạy test: không mở Hive, dữ liệu chỉ nằm trong RAM.
  bool get usesMemoryFallback => _useFallback;

  bool _detectTest() {
    try {
      return io.Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  Future<List<int>?> _getOrGenerateEncryptionKey() async {
    try {
      final rawKey = await _secureStorage.read(key: _encryptionKeyKey);
      if (rawKey == null) {
        final newKey = Hive.generateSecureKey();
        await _secureStorage.write(
          key: _encryptionKeyKey,
          value: base64Url.encode(newKey),
        );
        return newKey;
      }
      return base64Url.decode(rawKey);
    } catch (e) {
      DiagLog.log('[CACHE] đọc/sinh key mã hoá Hive LỖI: $e');
      try {
        // CHỈ dọn key mã hoá của chính cache này. Trước đây chỗ này gọi
        // `deleteAll()` — xoá sạch cả `app_jwt`/`user_id`/`app_refresh_token`,
        // nghĩa là một cache hỏng cũng đăng xuất người dùng. Nó chạy trong
        // `main()` TRƯỚC `runApp` ở mỗi lần khởi động, nên trên máy có secure
        // storage trục trặc thì mở app lần nào cũng mất phiên.
        await _secureStorage.delete(key: _encryptionKeyKey);

        // Delete the corrupted Hive box on disk because we can no longer decrypt it
        try {
          await Hive.deleteBoxFromDisk(_boxName);
        } catch (delError) {
          debugPrint(
            'Failed to delete corrupted Box from disk on error: $delError',
          );
        }

        // Generate and store a new key
        final newKey = Hive.generateSecureKey();
        await _secureStorage.write(
          key: _encryptionKeyKey,
          value: base64Url.encode(newKey),
        );
        return newKey;
      } catch (innerError) {
        debugPrint('Failed to recover secure key after error: $innerError');
        return null;
      }
    }
  }

  Future<Box?> get _box async {
    if (_openBox != null) return _openBox;
    if (_useFallback) return null;
    try {
      if (Hive.isBoxOpen(_boxName)) {
        _openBox = Hive.box(_boxName);
        return _openBox;
      }

      final keyBytes = await _getOrGenerateEncryptionKey();
      if (keyBytes != null) {
        try {
          _openBox = await Hive.openBox(
            _boxName,
            encryptionCipher: HiveAesCipher(keyBytes),
          );
          return _openBox;
        } catch (e) {
          debugPrint(
            'Failed to open encrypted Hive box: $e. Recreating box...',
          );
          try {
            await Hive.deleteBoxFromDisk(_boxName);
          } catch (delError) {
            debugPrint('Failed to delete corrupted Box from disk: $delError');
          }
          _openBox = await Hive.openBox(
            _boxName,
            encryptionCipher: HiveAesCipher(keyBytes),
          );
          return _openBox;
        }
      } else {
        debugPrint(
          'Secure key is not available. Falling back to unencrypted box.',
        );
        _openBox = await Hive.openBox(_boxName);
        return _openBox;
      }
    } catch (e) {
      debugPrint('Unhandled error opening Hive box: $e');
      return null;
    }
  }

  /// Save conversations list to cache
  Future<void> saveConversations(
    List<ConversationSummary> conversations,
  ) async {
    final jsonList = conversations.map((c) => c.toJson()).toList();
    final box = await _box;
    if (box != null) {
      await box.put(_conversationsKey, jsonList);
    } else {
      _fallbackMemoryDb[_conversationsKey] = jsonList;
    }
  }

  /// Retrieve cached conversations
  Future<List<ConversationSummary>> getConversations() async {
    try {
      final box = await _box;
      final raw = box != null
          ? box.get(_conversationsKey)
          : _fallbackMemoryDb[_conversationsKey];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return ConversationSummary.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  List<ConversationSummary> getConversationsSync() {
    try {
      final box = _openBox;
      final raw = box != null
          ? box.get(_conversationsKey)
          : _fallbackMemoryDb[_conversationsKey];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return ConversationSummary.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Save messages for a specific chat ID (conversationId/peerId)
  Future<void> saveMessages(String chatId, List<ChatMessage> messages) async {
    // We only keep the last 50 messages per chat for local offline history to save storage
    final recentMessages = messages.length > 50
        ? messages.sublist(messages.length - 50)
        : messages;
    final jsonList = recentMessages.map((m) => m.toJson()).toList();
    final box = await _box;
    if (box != null) {
      await box.put('$_messagesKeyPrefix$chatId', jsonList);
    } else {
      _fallbackMemoryDb['$_messagesKeyPrefix$chatId'] = jsonList;
    }
  }

  /// Retrieve cached messages for a specific chat ID
  Future<List<ChatMessage>> getMessages(String chatId) async {
    try {
      final box = await _box;
      final raw = box != null
          ? box.get('$_messagesKeyPrefix$chatId')
          : _fallbackMemoryDb['$_messagesKeyPrefix$chatId'];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return ChatMessage.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  List<ChatMessage> getMessagesSync(String chatId) {
    try {
      final box = _openBox;
      final raw = box != null
          ? box.get('$_messagesKeyPrefix$chatId')
          : _fallbackMemoryDb['$_messagesKeyPrefix$chatId'];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return ChatMessage.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Kiểm tra nhanh một [messageId] đã có trong cache của [chatId] chưa — đọc
  /// thẳng `id` trên map thô, KHÔNG deserialize toàn bộ [ChatMessage] (rẻ vì
  /// được gọi cho mỗi tin đến, kể cả khi recovery replay hàng loạt).
  bool containsMessageSync(String chatId, String messageId) {
    if (messageId.isEmpty) return false;
    try {
      final box = _openBox;
      final raw = box != null
          ? box.get('$_messagesKeyPrefix$chatId')
          : _fallbackMemoryDb['$_messagesKeyPrefix$chatId'];
      if (raw == null) return false;
      for (final item in raw as List) {
        if ((item as Map)['id'] == messageId) return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Gỡ hẳn các tin khỏi cache của một chat — dùng cho "xoá chỉ ở phía tôi".
  ///
  /// Bắt buộc phải gỡ khỏi cache chứ không chỉ ẩn trên UI: màn chat nạp cache
  /// trước rồi mới merge lịch sử từ server, mà bước merge chỉ thêm chứ không
  /// xoá — tin còn trong cache sẽ hiện lại nguyên vẹn ở lần mở kế tiếp.
  Future<void> removeMessages(String chatId, Set<String> messageIds) async {
    if (messageIds.isEmpty) return;
    final current = await getMessages(chatId);
    if (current.isEmpty) return;
    final remaining = current
        .where((m) => !messageIds.contains(m.id))
        .toList(growable: false);
    if (remaining.length == current.length) return;
    await saveMessages(chatId, remaining);
  }

  /// Add a single message to the cache of a specific chat ID (useful for realtime/sending)
  Future<void> addMessage(String chatId, ChatMessage message) async {
    final current = await getMessages(chatId);
    await saveMessages(chatId, _upsertMessage(current, message));
  }

  /// Hai tin nhắn là CÙNG một tin logic khi trùng `id`, trùng `clientMessageId`,
  /// hoặc `id` của bên này khớp `clientMessageId` của bên kia (bản optimistic tạm
  /// dùng `clientMessageId` làm `id` tạm thời trước khi server trả `id` thật).
  ///
  /// Dùng để chống trùng ở tầng cache: outbox at-least-once có thể giao lại cùng
  /// một tin, và tin realtime có thể tới trong lúc bản optimistic tạm còn nằm cache.
  bool _isSameLogicalMessage(ChatMessage a, ChatMessage b) {
    if (a.id == b.id) return true;
    final aClientId = a.clientMessageId;
    final bClientId = b.clientMessageId;
    if (aClientId != null && aClientId.isNotEmpty) {
      if (aClientId == bClientId || aClientId == b.id) return true;
    }
    if (bClientId != null && bClientId.isNotEmpty && bClientId == a.id) {
      return true;
    }
    return false;
  }

  /// Chèn hoặc cập nhật `message` vào `current` theo danh tính logic (id hoặc
  /// clientMessageId), giữ nguyên vị trí bản cũ và loại mọi bản trùng. Không có
  /// bản trùng nào thì append vào cuối (mới nhất).
  List<ChatMessage> _upsertMessage(
    List<ChatMessage> current,
    ChatMessage message,
  ) {
    final result = <ChatMessage>[];
    bool placed = false;
    for (final existing in current) {
      if (_isSameLogicalMessage(existing, message)) {
        if (!placed) {
          result.add(message);
          placed = true;
        }
        // Bỏ qua các bản trùng còn lại (nếu cache đã lỡ nhân đôi trước đó).
      } else {
        result.add(existing);
      }
    }
    if (!placed) result.add(message);
    return result;
  }

  /// Update the status of a specific message in cache (useful for Optimistic UI)
  Future<void> updateMessageStatus(
    String chatId,
    String messageId,
    MessageStatus status,
  ) async {
    final current = await getMessages(chatId);
    final updated = current.map((m) {
      if (m.id == messageId) {
        return m.copyWith(status: status);
      }
      return m;
    }).toList();
    await saveMessages(chatId, updated);
  }

  /// Replace a temporary optimistic message with the real one from the server in cache
  Future<void> replaceTempMessageInCache(
    String chatId,
    String tempId,
    ChatMessage realMsg,
  ) async {
    final current = await getMessages(chatId);
    // Gỡ bản optimistic tạm (khớp theo tempId) rồi upsert realMsg — bảo đảm chỉ
    // còn đúng một bản kể cả khi tin realtime đã cache realMsg trước đó (đua giữa
    // response HTTP và event outbox at-least-once).
    final withoutTemp = current
        .where((m) => m.id != tempId && m.clientMessageId != tempId)
        .toList();
    await saveMessages(chatId, _upsertMessage(withoutTemp, realMsg));
  }

  /// Save selected background key for a conversation
  Future<void> saveChatBackground(String chatId, String backgroundKey) async {
    final box = await _box;
    if (box != null) {
      await box.put('$_backgroundKeyPrefix$chatId', backgroundKey);
    } else {
      _fallbackMemoryDb['$_backgroundKeyPrefix$chatId'] = backgroundKey;
    }
  }

  /// Retrieve the background key for a conversation
  Future<String?> getChatBackground(String chatId) async {
    try {
      final box = await _box;
      final raw = box != null
          ? box.get('$_backgroundKeyPrefix$chatId')
          : _fallbackMemoryDb['$_backgroundKeyPrefix$chatId'];
      return raw as String?;
    } catch (_) {
      return null;
    }
  }

  // --- Cached Info & Shared items (Feature 013/014) ---

  Future<void> saveConversationInfo(
    String conversationId,
    ConversationInfo info,
  ) async {
    final box = await _box;
    final jsonMap = info.toJson();
    if (box != null) {
      await box.put('$_infoKeyPrefix$conversationId', jsonMap);
      final peerId = info.peer?.id;
      if (peerId != null) {
        await box.put('$_infoPeerKeyPrefix$peerId', jsonMap);
      }
    } else {
      _fallbackMemoryDb['$_infoKeyPrefix$conversationId'] = jsonMap;
      final peerId = info.peer?.id;
      if (peerId != null) {
        _fallbackMemoryDb['$_infoPeerKeyPrefix$peerId'] = jsonMap;
      }
    }
  }

  Future<ConversationInfo?> getConversationInfo(String conversationId) async {
    try {
      final box = await _box;
      final raw = box != null
          ? box.get('$_infoKeyPrefix$conversationId')
          : _fallbackMemoryDb['$_infoKeyPrefix$conversationId'];
      if (raw == null) return null;
      final map = Map<String, dynamic>.from(raw as Map);
      return ConversationInfo.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<ConversationInfo?> getConversationInfoByPeer(String peerId) async {
    try {
      final box = await _box;
      final raw = box != null
          ? box.get('$_infoPeerKeyPrefix$peerId')
          : _fallbackMemoryDb['$_infoPeerKeyPrefix$peerId'];
      if (raw == null) return null;
      final map = Map<String, dynamic>.from(raw as Map);
      return ConversationInfo.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveConversationMedia(
    String conversationId,
    List<MediaItem> items,
  ) async {
    final jsonList = items.map((i) => i.toJson()).toList();
    final box = await _box;
    if (box != null) {
      await box.put('$_mediaKeyPrefix$conversationId', jsonList);
    } else {
      _fallbackMemoryDb['$_mediaKeyPrefix$conversationId'] = jsonList;
    }
  }

  Future<List<MediaItem>> getConversationMedia(String conversationId) async {
    try {
      final box = await _box;
      final raw = box != null
          ? box.get('$_mediaKeyPrefix$conversationId')
          : _fallbackMemoryDb['$_mediaKeyPrefix$conversationId'];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return MediaItem.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveConversationFiles(
    String conversationId,
    List<FileItem> items,
  ) async {
    final jsonList = items.map((i) => i.toJson()).toList();
    final box = await _box;
    if (box != null) {
      await box.put('$_filesKeyPrefix$conversationId', jsonList);
    } else {
      _fallbackMemoryDb['$_filesKeyPrefix$conversationId'] = jsonList;
    }
  }

  Future<List<FileItem>> getConversationFiles(String conversationId) async {
    try {
      final box = await _box;
      final raw = box != null
          ? box.get('$_filesKeyPrefix$conversationId')
          : _fallbackMemoryDb['$_filesKeyPrefix$conversationId'];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return FileItem.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveConversationLinks(
    String conversationId,
    List<LinkItem> items,
  ) async {
    final jsonList = items.map((i) => i.toJson()).toList();
    final box = await _box;
    if (box != null) {
      await box.put('$_linksKeyPrefix$conversationId', jsonList);
    } else {
      _fallbackMemoryDb['$_linksKeyPrefix$conversationId'] = jsonList;
    }
  }

  Future<List<LinkItem>> getConversationLinks(String conversationId) async {
    try {
      final box = await _box;
      final raw = box != null
          ? box.get('$_linksKeyPrefix$conversationId')
          : _fallbackMemoryDb['$_linksKeyPrefix$conversationId'];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return LinkItem.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  // --- Cached Bookmarks, Meetings & Tasks (Offline-First) ---

  BookmarkListPage? getBookmarksSync() {
    try {
      final box = _openBox;
      final raw = box != null
          ? box.get(_bookmarksKey)
          : _fallbackMemoryDb[_bookmarksKey];
      if (raw == null) return null;
      final map = Map<String, dynamic>.from(raw as Map);
      return BookmarkListPage.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  List<Meeting>? getMeetingsSync() {
    try {
      final box = _openBox;
      final raw = box != null
          ? box.get(_meetingsKey)
          : _fallbackMemoryDb[_meetingsKey];
      if (raw == null) return null;
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return Meeting.fromJson(map);
      }).toList();
    } catch (_) {
      return null;
    }
  }

  List<Task>? getTasksSync() {
    try {
      final box = _openBox;
      final raw = box != null
          ? box.get(_tasksKey)
          : _fallbackMemoryDb[_tasksKey];
      if (raw == null) return null;
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return Task.fromJson(map);
      }).toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveBookmarks(BookmarkListPage page) async {
    final jsonMap = page.toJson();
    final box = await _box;
    if (box != null) {
      await box.put(_bookmarksKey, jsonMap);
    } else {
      _fallbackMemoryDb[_bookmarksKey] = jsonMap;
    }
  }

  Future<BookmarkListPage?> getBookmarks() async {
    try {
      final box = await _box;
      final raw = box != null
          ? box.get(_bookmarksKey)
          : _fallbackMemoryDb[_bookmarksKey];
      if (raw == null) return null;
      final map = Map<String, dynamic>.from(raw as Map);
      return BookmarkListPage.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveMeetings(List<Meeting> meetings) async {
    final jsonList = meetings.map((m) => m.toJson()).toList();
    final box = await _box;
    if (box != null) {
      await box.put(_meetingsKey, jsonList);
    } else {
      _fallbackMemoryDb[_meetingsKey] = jsonList;
    }
  }

  Future<List<Meeting>> getMeetings() async {
    try {
      final box = await _box;
      final raw = box != null
          ? box.get(_meetingsKey)
          : _fallbackMemoryDb[_meetingsKey];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return Meeting.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveTasks(List<Task> tasks) async {
    final jsonList = tasks.map((t) => t.toJson()).toList();
    final box = await _box;
    if (box != null) {
      await box.put(_tasksKey, jsonList);
    } else {
      _fallbackMemoryDb[_tasksKey] = jsonList;
    }
  }

  Future<List<Task>> getTasks() async {
    try {
      final box = await _box;
      final raw = box != null
          ? box.get(_tasksKey)
          : _fallbackMemoryDb[_tasksKey];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return Task.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveMe(AppUser me) async {
    final jsonMap = me.toJson();
    final box = await _box;
    if (box != null) {
      await box.put(_meKey, jsonMap);
    } else {
      _fallbackMemoryDb[_meKey] = jsonMap;
    }
  }

  Future<AppUser?> getMe() async {
    try {
      final box = await _box;
      final raw = box != null ? box.get(_meKey) : _fallbackMemoryDb[_meKey];
      if (raw == null) return null;
      final map = Map<String, dynamic>.from(raw as Map);
      return AppUser.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  AppUser? getMeSync() {
    try {
      final box = _openBox;
      final raw = box != null ? box.get(_meKey) : _fallbackMemoryDb[_meKey];
      if (raw == null) return null;
      final map = Map<String, dynamic>.from(raw as Map);
      return AppUser.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  List<MediaItem> getConversationMediaSync(String conversationId) {
    try {
      final box = _openBox;
      final raw = box != null
          ? box.get('$_mediaKeyPrefix$conversationId')
          : _fallbackMemoryDb['$_mediaKeyPrefix$conversationId'];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return MediaItem.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  List<FileItem> getConversationFilesSync(String conversationId) {
    try {
      final box = _openBox;
      final raw = box != null
          ? box.get('$_filesKeyPrefix$conversationId')
          : _fallbackMemoryDb['$_filesKeyPrefix$conversationId'];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return FileItem.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  List<LinkItem> getConversationLinksSync(String conversationId) {
    try {
      final box = _openBox;
      final raw = box != null
          ? box.get('$_linksKeyPrefix$conversationId')
          : _fallbackMemoryDb['$_linksKeyPrefix$conversationId'];
      if (raw == null) return const [];
      final list = raw as List;
      return list.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return LinkItem.fromJson(map);
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Remove/clear all cached data (useful on logout)
  Future<void> clearAll() async {
    final box = await _box;
    if (box != null) {
      await box.clear();
    } else {
      _fallbackMemoryDb.clear();
    }
  }
}
