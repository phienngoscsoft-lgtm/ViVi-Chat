import 'package:flutter/widgets.dart';

/// Vùng nội dung mà người dùng chạm hoặc vuốt xuống để ẩn bàn phím — hành vi
/// quen thuộc của các app chat (Zalo, Messenger). Không có lớp này thì trên iOS
/// người dùng gần như không có đường đóng bàn phím vì máy không có nút Back.
///
/// Mốc để ẩn là **vị trí ngón tay**, không phải quãng đường đã vuốt: vuốt
/// xuống cho tới khi ngón tay chạm vào vùng bàn phím thì bàn phím tắt ngay tại
/// đó. Người dùng thấy được đích đến của thao tác thay vì phải đoán xem đã vuốt
/// "đủ dài" chưa.
///
/// Vuốt ngược lên không bao giờ ẩn: khi bàn phím hiện, vùng nội dung nằm hoàn
/// toàn phía trên bàn phím nên ngón tay đi lên chỉ càng rời xa mốc.
///
/// Panel bung dưới ô soạn (lưới tiện ích, bảng emoji, bảng chọn ảnh) chiếm
/// đúng chỗ bàn phím nên được đối xử y hệt: vuốt xuống tới vùng panel thì panel
/// đóng. Màn chat cấp [openPanelHeight] để biết mốc, và [onDismissPanel] để
/// đóng.
///
/// Không dùng [ScrollViewKeyboardDismissBehavior.onDrag] của Flutter vì nó ẩn
/// ngay khi ngón tay vừa nhúc nhích: chỉ liếc lại tin phía trên cũng mất bàn
/// phím và mất luôn ngữ cảnh đang gõ.
class DismissKeyboardArea extends StatelessWidget {
  const DismissKeyboardArea({
    super.key,
    required this.child,
    this.openPanelHeight,
    this.onDismissPanel,
  });

  final Widget child;

  /// Chiều cao panel đang bung dưới ô soạn, 0 khi không có panel nào. Đọc ngay
  /// lúc vuốt chứ không nhận sẵn giá trị: panel đóng/mở liên tục, truyền sẵn số
  /// thì vùng nội dung phải dựng lại theo mỗi lần đổi.
  final double Function()? openPanelHeight;

  final VoidCallback? onDismissPanel;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) =>
          _handleScrollNotification(context, notification),
      // translucent để lớp bắt tap KHÔNG nuốt cử chỉ của widget con: tap mở
      // ảnh, long-press mở menu tin nhắn, tap link… vẫn chạy bình thường vì
      // recognizer của con thắng gesture arena trước recognizer ở đây.
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => _dismissKeyboard(context),
        child: child,
      ),
    );
  }

  bool _handleScrollNotification(
    BuildContext context,
    ScrollNotification notification,
  ) {
    final dragDetails = _fingerDragOf(notification);
    if (dragDetails == null || dragDetails.delta.dy <= 0) {
      return false; // không phải ngón tay đang đi xuống
    }
    if (_hasReachedKeyboard(context, dragDetails.globalPosition)) {
      _dismissKeyboard(context);
    } else if (_hasReachedOpenPanel(context, dragDetails.globalPosition)) {
      onDismissPanel?.call();
    }
    return false; // không chặn — widget khác vẫn nhận được notification
  }

  /// Thao tác kéo do ngón tay, kể cả khi đã cuộn hết danh sách (overscroll).
  ///
  /// `dragDetails == null` nghĩa là cuộn do quán tính sau khi thả, hoặc do code
  /// gọi (nhảy tới tin nhắn được ghim, cuộn xuống đáy khi có tin mới) — không
  /// phải ý định của người dùng nên không được ẩn bàn phím.
  DragUpdateDetails? _fingerDragOf(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification) {
      return notification.dragDetails;
    }
    if (notification is OverscrollNotification) {
      return notification.dragDetails;
    }
    return null;
  }

  /// Ngón tay đã xuống tới vùng bàn phím chưa.
  ///
  /// Đọc kích thước từ [View] chứ không từ `MediaQuery`: Scaffold đã "tiêu thụ"
  /// viewInsets để co body tránh bàn phím, nên `MediaQuery` bên trong body báo
  /// bottom = 0 và không còn biết bàn phím cao bao nhiêu.
  bool _hasReachedKeyboard(BuildContext context, Offset fingerPosition) {
    final view = View.of(context);
    final keyboardHeight = view.viewInsets.bottom / view.devicePixelRatio;
    if (keyboardHeight <= 0) {
      return false; // bàn phím đang đóng, không có gì để ẩn
    }
    final screenHeight = view.physicalSize.height / view.devicePixelRatio;
    return fingerPosition.dy >= screenHeight - keyboardHeight;
  }

  /// Ngón tay đã xuống tới vùng panel đang bung dưới ô soạn chưa.
  bool _hasReachedOpenPanel(BuildContext context, Offset fingerPosition) {
    final panelHeight = openPanelHeight?.call() ?? 0;
    if (panelHeight <= 0) return false; // không có panel nào đang mở
    final view = View.of(context);
    final ratio = view.devicePixelRatio;
    final screenHeight = view.physicalSize.height / ratio;
    // Panel nằm trên vạch điều hướng của máy, nên mốc phải trừ cả phần đó.
    final panelTop =
        screenHeight - view.viewPadding.bottom / ratio - panelHeight;
    return fingerPosition.dy >= panelTop;
  }

  void _dismissKeyboard(BuildContext context) =>
      FocusScope.of(context).unfocus();
}

/// Vùng nội dung tĩnh (đang tải lịch sử, hội thoại chưa có tin nào) được lấp
/// đầy khung cha và **luôn** nhận thao tác kéo.
///
/// [DismissKeyboardArea] biết ngón tay đi tới đâu nhờ nghe `ScrollNotification`
/// của danh sách tin nhắn. Màn rỗng không có danh sách nào, nên nếu để nội dung
/// trần thì cú vuốt xuống không sinh notification và bàn phím không ẩn được —
/// đúng lúc người dùng cần ẩn nhất, vì màn chưa có gì để đọc.
///
/// Cũng cần cho danh sách ngắn hơn khung nhìn: `ScrollController` riêng làm
/// `primary` = false, nên Flutter không tự cấp [AlwaysScrollableScrollPhysics]
/// và nội dung ngắn sẽ từ chối kéo.
class AlwaysDraggableFill extends StatelessWidget {
  const AlwaysDraggableFill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: child,
        ),
      ),
    );
  }
}
