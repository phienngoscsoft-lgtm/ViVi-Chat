import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/layout/responsive.dart';
import '../../../data/my_documents_repository.dart';
import '../state/conversations_notifier.dart';
import '../state/sidebar_tab_state.dart';
import '../../../core/errors/user_facing_error.dart';
import '../../../core/l10n/current_l10n.dart';
import '../../../l10n/app_localizations.dart';

/// Feature 030 — Danh tính hiển thị của kho cá nhân.
///
/// Nhãn và biểu tượng KHÔNG lưu trong DB (server trả `name = null`): đổi tên
/// hiển thị mà phải chạy migration thì quá đắt cho một chuỗi. Gom vào đây để
/// mọi nơi vẽ kho — danh sách hội thoại, tiêu đề chat, thanh điều hướng — dùng
/// cùng một nguồn.
abstract final class MyDocumentsIdentity {
  /// Giữ nguyên tiếng Anh trên mọi ngôn ngữ giao diện, theo cách Zalo đang làm.
  static const String title = 'My Documents';

  static String get subtitle => currentL10n().myDocumentsSubtitle;

  static const IconData icon = Icons.folder_special_outlined;

  static const Color accent = Color(0xFF2E90FA);
}

/// Id hội thoại kho của người đang đăng nhập.
///
/// Server tạo kho ngay ở lần gọi đầu tiên, nên đọc provider này cũng là cách
/// khởi tạo kho. Giữ ở tầng provider để [chatScreen] biết một `c_…` là kho hay
/// là nhóm — hai loại này id không phân biệt được bằng tiền tố.
final myDocumentsStoreIdProvider = FutureProvider<String>((ref) async {
  return ref.watch(myDocumentsRepositoryProvider).fetchStoreId();
});

/// Mở kho cá nhân từ bất kỳ đâu.
///
/// Làm mới danh sách hội thoại TRƯỚC khi điều hướng: `ChatScreen` nhận ra kho
/// bằng `type` trong danh sách đó (id kho mang tiền tố `c_` giống hệt nhóm), nên
/// vào thẳng khi danh sách chưa có kho sẽ khiến màn hình gọi nhầm endpoint nhóm.
Future<void> openMyDocuments(BuildContext context, WidgetRef ref) async {
  try {
    ref.read(sidebarTabProvider.notifier).state = SidebarTab.documents;
    final storeId = await ref
        .read(myDocumentsRepositoryProvider)
        .fetchStoreId();
    await ref.read(conversationsProvider.notifier).triggerBackgroundSync();
    if (!context.mounted) return;
    if (!usesMobileUi(context)) {
      context.go('/chat/$storeId', extra: MyDocumentsIdentity.title);
    } else {
      context.push('/chat/$storeId', extra: MyDocumentsIdentity.title);
    }
  } catch (e) {
    if (context.mounted) {
      showErrorToast(
        context,
        e,
        action: AppLocalizations.of(context)!.openMyDocumentsFailed,
      );
    }
  }
}
