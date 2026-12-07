import 'package:flutter_riverpod/flutter_riverpod.dart';

enum SidebarTab { chat, bookmarks, admin, documents }

/// Quản lý tab hiện tại hiển thị ở cột 2 (Danh sách hội thoại hoặc Tin đánh dấu).
/// Mặc định là hiển thị danh sách chat.
final sidebarTabProvider = StateProvider<SidebarTab>((ref) => SidebarTab.chat);
