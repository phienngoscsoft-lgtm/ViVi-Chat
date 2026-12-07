import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Số thế hệ của tên gợi nhớ, tăng mỗi lần người dùng đặt/xoá một tên.
///
/// Tên gợi nhớ là toàn cục theo người xem (`user_nicknames` khoá theo cặp người,
/// không theo hội thoại), nên server áp nó vào MỌI hội thoại có mặt người đó.
/// Mọi provider đang giữ tên lấy từ server chỉ cần `ref.watch` số này là tự tính
/// lại khi tên đổi — chắc chắn hơn việc nhớ gọi `invalidate` cho đúng từng
/// provider ở từng chỗ đổi tên, vốn đã bỏ sót hai lần: quên danh sách thành viên,
/// rồi chỉ làm mới đúng hội thoại đang mở nên các nhóm chung vẫn giữ tên cũ.
final nicknameRevisionProvider = StateProvider<int>((ref) => 0);
