import 'sticker.dart';

/// Feature 039 — Hạn mức "Sticker của tôi" do máy chủ trả về.
///
/// Ứng dụng dùng nó để báo "đã đủ" / "hết lượt hôm nay" TRƯỚC khi người dùng
/// mất công chọn và cắt ảnh (FR-022). Máy chủ vẫn kiểm lại — số ở đây chỉ để
/// báo sớm, không phải chốt chặn.
class PersonalStickerQuota {
  final int maxActive;
  final int activeCount;
  final int dailyLimit;
  final int usedToday;

  const PersonalStickerQuota({
    required this.maxActive,
    required this.activeCount,
    required this.dailyLimit,
    required this.usedToday,
  });

  factory PersonalStickerQuota.fromJson(Map<String, dynamic> json) =>
      PersonalStickerQuota(
        maxActive: (json['maxActive'] as num).toInt(),
        activeCount: (json['activeCount'] as num).toInt(),
        dailyLimit: (json['dailyLimit'] as num).toInt(),
        usedToday: (json['usedToday'] as num).toInt(),
      );

  bool get isFull => activeCount >= maxActive;

  bool get isDailyLimitReached => usedToday >= dailyLimit;

  PersonalStickerQuota copyWith({int? activeCount}) => PersonalStickerQuota(
    maxActive: maxActive,
    activeCount: activeCount ?? this.activeCount,
    dailyLimit: dailyLimit,
    usedToday: usedToday,
  );
}

/// Bộ sưu tập "Của tôi": sticker đang có (mới nhất trước) + hạn mức.
class PersonalStickerCollection {
  final List<Sticker> items;
  final PersonalStickerQuota quota;

  const PersonalStickerCollection({required this.items, required this.quota});

  factory PersonalStickerCollection.fromJson(Map<String, dynamic> json) =>
      PersonalStickerCollection(
        items: (json['items'] as List)
            .cast<Map<String, dynamic>>()
            .map(Sticker.fromJson)
            .toList(),
        quota: PersonalStickerQuota.fromJson(
          json['quota'] as Map<String, dynamic>,
        ),
      );
}

/// Kết quả tạo / lưu sticker. [alreadyInCollection]: sticker cùng ảnh đã có
/// sẵn (tạo lặp, hoặc lưu lại lần nữa) — máy chủ không trừ lượt.
class PersonalStickerSaveResult {
  final Sticker sticker;
  final bool alreadyInCollection;
  final PersonalStickerQuota quota;

  const PersonalStickerSaveResult({
    required this.sticker,
    required this.alreadyInCollection,
    required this.quota,
  });

  factory PersonalStickerSaveResult.fromJson(Map<String, dynamic> json) =>
      PersonalStickerSaveResult(
        sticker: Sticker.fromJson(json['sticker'] as Map<String, dynamic>),
        alreadyInCollection: json['alreadyInCollection'] as bool,
        quota: PersonalStickerQuota.fromJson(
          json['quota'] as Map<String, dynamic>,
        ),
      );
}
