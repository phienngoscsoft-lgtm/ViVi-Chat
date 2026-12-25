import 'dart:ui';

import 'package:screen_retriever/screen_retriever.dart';

/// Vùng làm việc (đã trừ taskbar/dock/thanh menu) của mọi màn hình đang cắm.
Future<List<Rect>> readVisibleScreenAreas() async {
  final displays = await screenRetriever.getAllDisplays();
  return [
    for (final display in displays)
      (display.visiblePosition ?? Offset.zero) &
          (display.visibleSize ?? display.size),
  ];
}
