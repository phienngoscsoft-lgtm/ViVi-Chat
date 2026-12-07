/// Feature 011 — Summary 1 pack hiển thị trên tab picker. Mirror
/// `StickerDtos.StickerPackSummary` backend.
class StickerPack {
  final String id;
  final String slug;
  final String name;
  final String coverUrl;
  final int stickerCount;
  final int sortOrder;
  final int version;

  const StickerPack({
    required this.id,
    required this.slug,
    required this.name,
    required this.coverUrl,
    required this.stickerCount,
    required this.sortOrder,
    required this.version,
  });

  factory StickerPack.fromJson(Map<String, dynamic> json) => StickerPack(
    id: json['id'] as String,
    slug: json['slug'] as String,
    name: json['name'] as String,
    coverUrl: json['coverUrl'] as String,
    stickerCount: (json['stickerCount'] as num).toInt(),
    sortOrder: (json['sortOrder'] as num).toInt(),
    version: (json['version'] as num).toInt(),
  );
}
