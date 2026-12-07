import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/conversation_repository.dart';
import '../../../data/media_repository.dart';
import '../state/conversations_notifier.dart';
import '../../../data/models/conversation_info.dart';
import '../../../data/models/message.dart';
import '../../../data/models/shared_item.dart';
import '../search/chat_search_state.dart';
import '../state/nickname_revision.dart';

/// Trạng thái panel "Thông tin hội thoại" được mở hay đóng khi panel sống
/// trong shell (nằm cạnh hoặc ngăn kéo — xem `sidePanelPresentationOf`).
/// Android/iOS hẹp push route nên dùng navigation stack, không cần provider này.
final infoPanelOpenProvider = StateProvider<bool>((ref) => false);

/// Đóng panel thông tin và tìm kiếm (hai panel loại trừ nhau nên tối đa một
/// cái đang mở). Trả `true` nếu thực sự có panel vừa đóng — để phím Esc biết
/// đã xử lý xong, không làm thêm việc khác.
bool closeSidePanels(WidgetRef ref) {
  final infoWasOpen = ref.read(infoPanelOpenProvider);
  final searchWasOpen = ref.read(chatSearchOpenProvider);
  if (infoWasOpen) ref.read(infoPanelOpenProvider.notifier).state = false;
  if (searchWasOpen) ref.read(chatSearchOpenProvider.notifier).state = false;
  return infoWasOpen || searchWasOpen;
}

/// Subview "Nhắc hẹn" (Reminder board) mở bên trong panel thông tin (thay vì
/// điều hướng full-screen). Bấm hàng "Nhắc hẹn" → true; nút back → false.
/// Reset khi đổi hội thoại. Áp dụng cho cả DM và nhóm.
final reminderBoardOpenProvider = StateProvider<bool>((ref) => false);

/// Feature 027 — subview "Bảng tin hội thoại" mở bên trong panel thông tin:
/// gom ghim + bình chọn (và ghi chú khi có) về một chỗ. Bấm hàng "Ghim, bình
/// chọn" → true; nút back → false. Reset khi đổi hội thoại.
final conversationBoardOpenProvider = StateProvider<bool>((ref) => false);

/// Cột 4 có 2 view: "Thông tin hội thoại" (mặc định) và "Kho lưu trữ" (khi
/// user bấm "Xem tất cả"). Tách provider ra để khi bấm back trong Kho lưu trữ
/// chỉ cần set lại view = info, không cần đóng cả panel. Chỉ áp dụng cho
/// wide-layout — mobile vẫn push route fullscreen riêng.
enum InfoPanelView { info, storageMedia, storageFiles, storageLinks }

final infoPanelViewProvider = StateProvider<InfoPanelView>(
  (ref) => InfoPanelView.info,
);

/// Section nào trong panel đang expand. Key là chuỗi "<conversationId>::<sectionKey>".
/// Local state, không persist (SC-009 chỉ cần giữ trong session).
final sectionExpandedProvider = StateProvider.family<bool, String>(
  (ref, _key) => true,
);

/// Header info: peer + counters + pin/mute state. Auto-dispose khi panel đóng.
final conversationInfoProvider = AsyncNotifierProvider.autoDispose
    .family<ConversationInfoNotifier, ConversationInfo, String>(() {
      return ConversationInfoNotifier();
    });

class ConversationInfoNotifier
    extends AutoDisposeFamilyAsyncNotifier<ConversationInfo, String> {
  @override
  FutureOr<ConversationInfo> build(String arg) async {
    ref.watch(nicknameRevisionProvider);
    final repo = ref.watch(conversationRepositoryProvider);
    final cached = await repo.getCachedConversationInfo(arg);
    _fetchFresh(arg);
    if (cached != null) {
      return cached;
    }
    return repo.getConversationInfo(arg);
  }

  Future<void> _fetchFresh(String conversationId) async {
    try {
      final repo = ref.read(conversationRepositoryProvider);
      final fresh = await repo.getConversationInfo(conversationId);
      state = AsyncValue.data(fresh);
    } catch (e, stack) {
      if (!state.hasValue) {
        state = AsyncValue.error(e, stack);
      }
    }
  }
}

/// Preview media (image+video) 8 thumbnail mới nhất cho panel.
final conversationMediaProvider = AsyncNotifierProvider.autoDispose
    .family<ConversationMediaNotifier, Page<MediaItem>, String>(() {
      return ConversationMediaNotifier();
    });

class ConversationMediaNotifier
    extends AutoDisposeFamilyAsyncNotifier<Page<MediaItem>, String> {
  @override
  FutureOr<Page<MediaItem>> build(String arg) async {
    final repo = ref.watch(mediaRepositoryProvider);
    final cached = await repo.getCachedConversationMedia(arg);
    _fetchFresh(arg);
    if (cached.items.isNotEmpty) {
      return cached;
    }
    return repo.listConversationMedia(arg, limit: 8);
  }

  Future<void> _fetchFresh(String conversationId) async {
    try {
      final repo = ref.read(mediaRepositoryProvider);
      final fresh = await repo.listConversationMedia(conversationId, limit: 8);
      state = AsyncValue.data(fresh);
    } catch (e, stack) {
      if (!state.hasValue) {
        state = AsyncValue.error(e, stack);
      }
    }
  }
}

/// Preview 5 file gần nhất.
final conversationFilesProvider = AsyncNotifierProvider.autoDispose
    .family<ConversationFilesNotifier, Page<FileItem>, String>(() {
      return ConversationFilesNotifier();
    });

class ConversationFilesNotifier
    extends AutoDisposeFamilyAsyncNotifier<Page<FileItem>, String> {
  @override
  FutureOr<Page<FileItem>> build(String arg) async {
    final repo = ref.watch(mediaRepositoryProvider);
    final cached = await repo.getCachedConversationFiles(arg);
    _fetchFresh(arg);
    if (cached.items.isNotEmpty) {
      return cached;
    }
    return repo.listConversationFiles(arg, limit: 5);
  }

  Future<void> _fetchFresh(String conversationId) async {
    try {
      final repo = ref.read(mediaRepositoryProvider);
      final fresh = await repo.listConversationFiles(conversationId, limit: 5);
      state = AsyncValue.data(fresh);
    } catch (e, stack) {
      if (!state.hasValue) {
        state = AsyncValue.error(e, stack);
      }
    }
  }
}

/// Preview 5 link gần nhất.
final conversationLinksProvider = AsyncNotifierProvider.autoDispose
    .family<ConversationLinksNotifier, Page<LinkItem>, String>(() {
      return ConversationLinksNotifier();
    });

class ConversationLinksNotifier
    extends AutoDisposeFamilyAsyncNotifier<Page<LinkItem>, String> {
  @override
  FutureOr<Page<LinkItem>> build(String arg) async {
    final repo = ref.watch(mediaRepositoryProvider);
    final cached = await repo.getCachedConversationLinks(arg);
    _fetchFresh(arg);
    if (cached.items.isNotEmpty) {
      return cached;
    }
    return repo.listConversationLinks(arg, limit: 5);
  }

  Future<void> _fetchFresh(String conversationId) async {
    try {
      final repo = ref.read(mediaRepositoryProvider);
      final fresh = await repo.listConversationLinks(conversationId, limit: 5);
      state = AsyncValue.data(fresh);
    } catch (e, stack) {
      if (!state.hasValue) {
        state = AsyncValue.error(e, stack);
      }
    }
  }
}

/// Helper: pin/unpin một conversation rồi invalidate danh sách + info.
/// Nhận `WidgetRef` vì caller là widget (không phải provider definition).
Future<void> pinConversationFromInfo(
  WidgetRef ref, {
  required String conversationId,
  required bool pinned,
}) async {
  await ref
      .read(conversationRepositoryProvider)
      .pinConversation(conversationId, pinned);
  ref
      .read(conversationsProvider.notifier)
      .togglePinInMemory(conversationId, pinned);
  ref.invalidate(conversationInfoProvider(conversationId));
}

/// Helper: set/unset mute.
/// [durationMinutes]: null = unmute, -1 = vĩnh viễn, >0 = số phút.
Future<void> muteConversationFromInfo(
  WidgetRef ref, {
  required String conversationId,
  required int? durationMinutes,
}) async {
  await ref
      .read(conversationRepositoryProvider)
      .muteConversation(conversationId, durationMinutes);
  ref
      .read(conversationsProvider.notifier)
      .muteConversationInMemory(conversationId, durationMinutes);
  ref.invalidate(conversationInfoProvider(conversationId));
}

/// Mọi provider của panel dựng từ nội dung hội thoại: số đếm + 3 kho xem
/// trước. Dùng khi nội dung cũ đổi mà không rõ loại tin (thu hồi, ẩn phía tôi,
/// xoá lịch sử). Provider không ai đang xem thì invalidate là no-op.
List<ProviderOrFamily> infoPanelContentProviders(String conversationId) => [
  conversationInfoProvider(conversationId),
  conversationMediaProvider(conversationId),
  conversationFilesProvider(conversationId),
  conversationLinksProvider(conversationId),
];

const _mediaContentTypes = {'image', 'video'};
const _fileContentType = 'file';

/// Cùng quy tắc với `UrlExtractor` phía backend — tin khớp mới vào kho link.
final _urlPattern = RegExp(r'https?://[^\s)]+', caseSensitive: false);

/// Provider của panel phải nạp lại khi [message] vừa tới [conversationId]: số
/// đếm cộng kho xem trước đúng loại tin. Rỗng với tin không hiện trong panel
/// (chữ thuần, sticker, cuộc gọi…) — nạp lại vô cớ là 4 request cho mỗi tin
/// khi panel đang mở cạnh một nhóm đông.
List<ProviderOrFamily> infoPanelProvidersAffectedBy(
  String conversationId,
  ChatMessage message,
) {
  final affectedPreviews = <ProviderOrFamily>[
    if (_mediaContentTypes.contains(message.contentType))
      conversationMediaProvider(conversationId),
    if (message.contentType == _fileContentType)
      conversationFilesProvider(conversationId),
    // Ảnh kèm chú thích có link vào cả kho ảnh lẫn kho link (spec 013 C10).
    if (_urlPattern.hasMatch(message.text))
      conversationLinksProvider(conversationId),
  ];
  if (affectedPreviews.isEmpty) return const [];
  return [conversationInfoProvider(conversationId), ...affectedPreviews];
}
