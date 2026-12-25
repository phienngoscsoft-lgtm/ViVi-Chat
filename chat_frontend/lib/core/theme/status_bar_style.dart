import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

/// Biểu tượng thanh trạng thái màu tối, cho màn nền sáng không có AppBar.
///
/// Màn như vậy phải tự bọc `AnnotatedRegion`: bỏ trống thì biểu tượng giữ màu
/// trắng của màn trước (nền xanh, splash) và chìm vào nền trắng.
const SystemUiOverlayStyle darkStatusBarIcons = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
);
