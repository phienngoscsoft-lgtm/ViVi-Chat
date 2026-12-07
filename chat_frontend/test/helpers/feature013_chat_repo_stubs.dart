// Helper test: stub 6 method mới của ChatRepository do Feature 013 thêm vào,
// cho các fake `implements ChatRepository` trong test cũ (bookmarks /
// conversations / hide_for_me / forward). Các test này không động tới panel
// info nên throw UnimplementedError cho rõ — bất kỳ gọi nào tới sẽ fail rõ
// chứ không lặng lẽ.
//
// Áp dụng: `class _FakeChatRepo with Feature013ChatRepoStubs implements ChatRepository {...}`.

import 'package:chat_frontend/data/models/add_members_result.dart';
import 'package:chat_frontend/data/models/bookmark_entry.dart';
import 'package:chat_frontend/data/models/conversation_info.dart';
import 'package:chat_frontend/data/models/conversation_summary.dart';
import 'package:chat_frontend/data/models/message.dart';
import 'package:chat_frontend/data/models/room.dart';
import 'package:chat_frontend/data/models/search_hit.dart';
import 'package:chat_frontend/data/models/shared_item.dart';
import 'package:chat_frontend/data/models/user.dart';
import 'package:chat_frontend/data/message_repository.dart';

mixin Feature013ChatRepoStubs {
  Future<ConversationInfo> getConversationInfo(String conversationId) async =>
      ConversationInfo(
        conversationId: conversationId,
        type: 'room',
        isPinned: false,
        mediaCount: 0,
        fileCount: 0,
        linkCount: 0,
      );

  Future<ConversationInfo> getConversationInfoByPeer(String peerId) async =>
      ConversationInfo(
        conversationId: 'c_$peerId',
        type: 'dm',
        isPinned: false,
        mediaCount: 0,
        fileCount: 0,
        linkCount: 0,
      );

  Future<Page<MediaItem>> listConversationMedia(
    String conversationId, {
    String type = 'both',
    int limit = 8,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async => const Page<MediaItem>(items: []);

  Future<Page<FileItem>> listConversationFiles(
    String conversationId, {
    int limit = 5,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
    String? fileType,
  }) async => const Page<FileItem>(items: []);

  Future<Page<LinkItem>> listConversationLinks(
    String conversationId, {
    int limit = 5,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async => const Page<LinkItem>(items: []);

  Future<Page<VoiceItem>> listConversationVoices(
    String conversationId, {
    int limit = 10,
    DateTime? before,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) => throw UnimplementedError(
    'listConversationVoices not stubbed in this fake',
  );

  Future<ConversationInfo?> getCachedConversationInfo(
    String conversationId,
  ) async => null;

  Future<ConversationInfo?> getCachedConversationInfoByPeer(
    String peerId,
  ) async => null;

  Future<Page<MediaItem>> getCachedConversationMedia(
    String conversationId,
  ) async => const Page<MediaItem>(items: []);

  Future<Page<FileItem>> getCachedConversationFiles(
    String conversationId,
  ) async => const Page<FileItem>(items: []);

  Future<Page<LinkItem>> getCachedConversationLinks(
    String conversationId,
  ) async => const Page<LinkItem>(items: []);

  Future<BookmarkListPage?> getCachedBookmarks() async => null;

  BookmarkListPage? getCachedBookmarksSync() => null;

  Future<void> pinConversation(String conversationId, bool pinned) =>
      throw UnimplementedError('pinConversation not stubbed in this fake');

  Future<void> tagConversation(String conversationId, String? tag) =>
      throw UnimplementedError('tagConversation not stubbed in this fake');

  Future<void> markConversationAsRead(
    String conversationId, {
    String? messageId,
  }) => throw UnimplementedError(
    'markConversationAsRead not stubbed in this fake',
  );

  Future<void> markAllConversationsAsRead() => throw UnimplementedError(
    'markAllConversationsAsRead not stubbed in this fake',
  );

  Future<void> muteConversation(String conversationId, int? durationMinutes) =>
      throw UnimplementedError('muteConversation not stubbed in this fake');

  // Feature 018 — search-in-conversation
  Future<SearchPage<SearchHit>> searchInDm(
    String peerId, {
    required String q,
    String? senderId,
    DateTime? from,
    DateTime? to,
    String scope = 'text',
    int limit = 20,
    DateTime? before,
  }) => throw UnimplementedError('searchInDm not stubbed in this fake');

  // Feature 014 — Group chat
  Future<Room> createRoom({
    String? name,
    required List<String> memberIds,
    String? clientRoomId,
  }) => throw UnimplementedError('createRoom not stubbed in this fake');

  Future<Room> getRoom(String roomId) =>
      throw UnimplementedError('getRoom not stubbed in this fake');

  Future<List<RoomMember>> listRoomMembers(String roomId) =>
      throw UnimplementedError('listRoomMembers not stubbed in this fake');

  Future<ChatMessage> sendRoomMessage(
    String roomId,
    String text, {
    String? clientId,
    String? replyToMessageId,
    Attachment? attachment,
    String? stickerId,
    ContactRef? contact,
    LocationRef? location,
    List<String> mentionedUserIds = const [],
    bool mentionsAll = false,
    MessageTextFormat? format,
  }) => throw UnimplementedError('sendRoomMessage not stubbed in this fake');

  Future<List<ChatMessage>> listRoomMessages(
    String roomId, {
    String? before,
    String? until,
    int limit = 50,
  }) => throw UnimplementedError('listRoomMessages not stubbed in this fake');

  // Feature 014 US2 — admin actions
  Future<Room> updateRoom(String roomId, {String? name, String? avatarUrl}) =>
      throw UnimplementedError('updateRoom not stubbed in this fake');

  Future<void> dissolveRoom(String roomId) =>
      throw UnimplementedError('dissolveRoom not stubbed in this fake');

  Future<void> leaveRoom(String roomId) =>
      throw UnimplementedError('leaveRoom not stubbed in this fake');

  Future<AddMembersResult> addRoomMembers(
    String roomId,
    List<String> memberIds,
  ) => throw UnimplementedError('addRoomMembers not stubbed in this fake');

  Future<void> kickRoomMember(String roomId, String userId) =>
      throw UnimplementedError('kickRoomMember not stubbed in this fake');

  Future<RoomMember> changeMemberRole(
    String roomId,
    String userId,
    String role,
  ) => throw UnimplementedError('changeMemberRole not stubbed in this fake');

  Future<Room> transferRoomOwnership(String roomId, String newOwnerId) =>
      throw UnimplementedError(
        'transferRoomOwnership not stubbed in this fake',
      );

  // Feature 015 — Nhắc hẹn (Zalo-style Reminder)
  Future<ChatMessage> createAppointment({
    String? conversationId,
    String? peerId,
    required String title,
    required int appointmentTime,
    required String repeatType,
    required bool remindAll,
    required List<String> assigneeIds,
  }) => throw UnimplementedError('createAppointment not stubbed in this fake');

  Future<void> updateAppointment(
    String id, {
    required String title,
    required int appointmentTime,
    required String repeatType,
    required bool remindAll,
    required List<String> assigneeIds,
  }) => throw UnimplementedError('updateAppointment not stubbed in this fake');
  Future<void> cancelAppointment(String id) =>
      throw UnimplementedError('cancelAppointment not stubbed in this fake');

  Future<List<ConversationSummary>> getCachedConversations() async => const [];

  List<ConversationSummary> getCachedConversationsSync() => const [];

  Future<List<ChatMessage>> getCachedMessages(String chatId) async => const [];

  List<ChatMessage> getCachedMessagesSync(String chatId) => const [];

  Future<void> cacheMessage(String chatId, ChatMessage message) async {}

  Future<void> cacheMessageRecall(
    String chatId,
    String messageId,
    int recalledAt,
  ) async {}

  Future<void> cacheMessageReaction(
    String chatId,
    String messageId,
    String userId,
    String? emoji,
  ) async {}

  Future<void> syncConversations({void Function()? onSyncDone}) async {}

  // Được các fake override để cung cấp danh sách hội thoại của test.
  Future<List<ConversationSummary>> listConversations();

  Future<List<ConversationSummary>> syncConversationsDirect() {
    return listConversations();
  }

  Future<void> saveConversations(List<ConversationSummary> items) async {}

  Future<Map<String, int>> getUnreadSync() async => {};

  Future<Map<String, dynamic>> centrifugoSubscribeToken(String channel) async =>
      {};

  Future<void> updateNickname(
    String conversationId,
    String targetUserId,
    String? nickname,
  ) => throw UnimplementedError('updateNickname not stubbed in this fake');

  Future<AppUser> fetchUserProfile(String userId) =>
      throw UnimplementedError('fetchUserProfile not stubbed in this fake');

  Future<void> replaceTempMessage(
    String chatId,
    String tempId,
    ChatMessage realMsg,
  ) async {}

  Future<void> updateMessageStatus(
    String chatId,
    String messageId,
    MessageStatus status,
  ) async {}

  List<MediaItem> getCachedConversationMediaSync(String conversationId) =>
      const [];

  List<FileItem> getCachedConversationFilesSync(String conversationId) =>
      const [];

  List<LinkItem> getCachedConversationLinksSync(String conversationId) =>
      const [];

  Future<int> recallBatch(List<String> messageIds) =>
      throw UnimplementedError('recallBatch not stubbed in this fake');

  Future<List<Appointment>> listAppointments({
    String? conversationId,
    String? peerId,
  }) => throw UnimplementedError('listAppointments not stubbed in this fake');

  Future<void> clearConversationHistory({
    required String conversationId,
    required String chatCacheId,
  }) => throw UnimplementedError(
    'clearConversationHistory not stubbed in this fake',
  );

  Future<void> clearCachedMessages(String chatCacheId) =>
      throw UnimplementedError('clearCachedMessages not stubbed in this fake');
}
