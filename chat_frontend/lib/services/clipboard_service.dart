import 'dart:typed_data';

export 'clipboard_service_io.dart'
    if (dart.library.html) 'clipboard_service_web.dart';

class ClipboardFile {
  final Uint8List bytes;
  final String name;
  final String mimeType;

  ClipboardFile({
    required this.bytes,
    required this.name,
    required this.mimeType,
  });
}
