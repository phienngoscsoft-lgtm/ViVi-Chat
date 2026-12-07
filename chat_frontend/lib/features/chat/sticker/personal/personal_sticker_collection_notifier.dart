import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../data/models/personal_sticker_collection.dart';
import '../../../../data/models/sticker.dart';
import '../../../../data/personal_sticker_repository.dart';
import '../../../../services/auth_storage.dart';

/// Feature 039 — bộ sưu tập "Sticker của tôi" của người đang đăng nhập.
///
/// Dùng chung cho bảng chọn sticker (mục "Của tôi", tra "Gần đây") và menu tin
/// ("Lưu thành sticker" cần biết hạn mức trước khi mở bước cắt ảnh).
final personalStickerCollectionProvider =
    AsyncNotifierProvider<
      PersonalStickerCollectionNotifier,
      PersonalStickerCollection?
    >(PersonalStickerCollectionNotifier.new);

class PersonalStickerCollectionNotifier
    extends AsyncNotifier<PersonalStickerCollection?> {
  @override
  FutureOr<PersonalStickerCollection?> build() {
    // Bộ sưu tập thuộc về từng tài khoản; provider không autoDispose nên phải
    // neo vào chủ phiên, thiếu neo thì tài khoản sau thấy sticker của tài khoản
    // trước. null = chưa đăng nhập.
    if (ref.watch(currentAccountIdProvider) == null) return null;
    return ref.watch(personalStickerRepositoryProvider).listMine();
  }

  /// Hỏi lại máy chủ — gọi mỗi lần mở bảng chọn để sticker tạo/xoá trên máy
  /// khác hiện ra (FR-004). Lỗi mạng giữ nguyên dữ liệu cũ thay vì xoá trắng.
  Future<void> refresh() async {
    if (ref.read(currentAccountIdProvider) == null) return;
    try {
      final fresh = await ref
          .read(personalStickerRepositoryProvider)
          .listMine();
      state = AsyncValue.data(fresh);
    } catch (error, stackTrace) {
      if (state.valueOrNull == null) {
        state = AsyncValue.error(error, stackTrace);
      }
    }
  }

  /// Đưa sticker vừa tạo / lưu / khôi phục lên đầu (FR-011), không nhân đôi
  /// khi máy chủ báo đã có sẵn.
  void applySaveResult(PersonalStickerSaveResult result) {
    final current = state.valueOrNull;
    final others = <Sticker>[
      for (final sticker in current?.items ?? const <Sticker>[])
        if (sticker.id != result.sticker.id) sticker,
    ];
    // "Đã có" mà danh sách trên máy chưa có (tạo ở máy khác chưa tải lại) thì
    // vẫn phải hiện ra; đã hiện rồi thì giữ nguyên vị trí.
    final alreadyShown = others.length != (current?.items.length ?? 0);
    final items = result.alreadyInCollection && alreadyShown
        ? current!.items
        : [result.sticker, ...others];
    state = AsyncValue.data(
      PersonalStickerCollection(items: items, quota: result.quota),
    );
  }

  /// Gỡ sticker vừa xoá khỏi danh sách hiển thị và trừ số đang có.
  void removeLocally(String stickerId) {
    final current = state.valueOrNull;
    if (current == null) return;
    final remaining = [
      for (final sticker in current.items)
        if (sticker.id != stickerId) sticker,
    ];
    if (remaining.length == current.items.length) return;
    state = AsyncValue.data(
      PersonalStickerCollection(
        items: remaining,
        quota: current.quota.copyWith(activeCount: remaining.length),
      ),
    );
  }
}
