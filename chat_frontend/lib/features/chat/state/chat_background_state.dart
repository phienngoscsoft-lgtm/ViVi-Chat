import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../services/chat_wallpaper_service.dart';
import '../../../services/local_cache_service.dart';

/// Key nền dạng ảnh thiết bị: `image:<tên file trong thư mục wallpaper>`.
const String chatBackgroundImageKeyPrefix = 'image:';

class ChatBackgroundNotifier extends StateNotifier<String> {
  ChatBackgroundNotifier(this._cacheService, this._chatId) : super('default') {
    _loadBackground();
  }

  final LocalCacheService _cacheService;
  final String _chatId;

  Future<void> _loadBackground() async {
    final bg = await _cacheService.getChatBackground(_chatId);
    if (bg == null) return;
    if (bg.startsWith(chatBackgroundImageKeyPrefix)) {
      // Cache sẵn đường dẫn thư mục wallpaper để build decoration đồng bộ
      // TRƯỚC khi emit key — tránh frame đầu rơi về nền mặc định.
      await ensureChatWallpaperDirCached();
    }
    if (mounted) state = bg;
  }

  Future<void> changeBackground(String backgroundKey) async {
    state = backgroundKey;
    await _cacheService.saveChatBackground(_chatId, backgroundKey);
  }
}

final chatBackgroundProvider =
    StateNotifierProvider.family<ChatBackgroundNotifier, String, String>((
      ref,
      chatId,
    ) {
      final cacheService = ref.watch(localCacheServiceProvider);
      return ChatBackgroundNotifier(cacheService, chatId);
    });
