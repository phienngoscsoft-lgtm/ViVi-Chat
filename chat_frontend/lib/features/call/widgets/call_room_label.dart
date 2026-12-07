import 'package:flutter/material.dart';

/// Nhãn "cuộc gọi này thuộc nhóm nào" — viên thuốc mờ có icon nhóm + tên nhóm.
///
/// Cả ba màn của một cuộc gọi (đổ chuông đến, đang gọi thoại, đang gọi video)
/// đều lấy tiêu đề là tên NGƯỜI, nên nếu không có nhãn này người dùng không
/// biết mình đang trong cuộc gọi của nhóm nào. Dùng chung một widget để ba nơi
/// không lệch nhau về hình thức.
class CallRoomLabel extends StatelessWidget {
  final String roomName;

  const CallRoomLabel({super.key, required this.roomName});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('call-room-name'),
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.groups, size: 14, color: Colors.white70),
          const SizedBox(width: 6),
          // Tên nhóm dài không được đẩy nhãn tràn ra ngoài khung.
          Flexible(
            child: Text(
              roomName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
