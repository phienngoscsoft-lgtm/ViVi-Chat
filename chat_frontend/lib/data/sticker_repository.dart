import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'models/sticker.dart';
import 'models/sticker_pack.dart';

/// Feature 011 — Repository catalog sticker. In-memory cache per session
/// (cache theo provider scope; logout/restart app → reset). Tab pack hit
/// cache → mở < 300ms (SC-002).
class StickerRepository {
  final ApiClient _api;
  StickerRepository(this._api);

  List<StickerPack>? _packsCache;
  final Map<String, List<Sticker>> _stickersByPack = {};

  Future<List<StickerPack>> listPacks({bool forceRefresh = false}) async {
    if (!forceRefresh && _packsCache != null) return _packsCache!;
    final res = await _api.get('/api/stickers/packs') as Map<String, dynamic>;
    final items = (res['items'] as List)
        .cast<Map<String, dynamic>>()
        .map(StickerPack.fromJson)
        .toList();
    _packsCache = items;
    return items;
  }

  /// Trả `(pack, stickers)`. Cache stickers theo pack.id (đã hit thì không
  /// network round-trip).
  Future<(StickerPack, List<Sticker>)> getPack(
    String packIdOrSlug, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _stickersByPack.containsKey(packIdOrSlug)) {
      // Lookup pack từ cache list nếu có
      final cachedPack = _packsCache?.firstWhere(
        (p) => p.id == packIdOrSlug || p.slug == packIdOrSlug,
        orElse: () => throw StateError('Pack not in cache'),
      );
      if (cachedPack != null) {
        return (cachedPack, _stickersByPack[packIdOrSlug]!);
      }
    }
    final res =
        await _api.get('/api/stickers/packs/$packIdOrSlug')
            as Map<String, dynamic>;
    final pack = StickerPack.fromJson(res['pack'] as Map<String, dynamic>);
    final stickers = (res['stickers'] as List)
        .cast<Map<String, dynamic>>()
        .map(Sticker.fromJson)
        .toList();
    _stickersByPack[pack.id] = stickers;
    _stickersByPack[pack.slug] = stickers;
    return (pack, stickers);
  }

  void clearCache() {
    _packsCache = null;
    _stickersByPack.clear();
  }
}

final stickerRepositoryProvider = Provider<StickerRepository>((ref) {
  return StickerRepository(ref.watch(apiClientProvider));
});
