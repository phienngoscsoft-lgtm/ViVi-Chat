import 'package:image_picker/image_picker.dart' show XFile;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final androidDocumentPickerProvider = Provider<AndroidDocumentPicker>((ref) {
  return AndroidDocumentPicker();
});

/// Tài liệu người dùng vừa chọn — mới có metadata, nội dung chưa được sao chép.
class PickedDocument {
  const PickedDocument({required this.uri, required this.name, this.size});

  final String uri;
  final String name;

  /// Dung lượng provider báo trước; null khi provider không biết (hiếm).
  final int? size;
}

/// Tệp vượt trần [AndroidDocumentPicker.readBytes] cho phép — phát hiện được
/// giữa lúc sao chép khi provider không báo dung lượng trước.
class DocumentTooLargeException implements Exception {
  const DocumentTooLargeException(this.name);

  final String name;

  @override
  String toString() => 'DocumentTooLargeException($name)';
}

/// Wrapper quanh method channel `app.chat/document_picker` (native ở
/// `DocumentPickerChannel.kt`). Chỉ Android.
///
/// Khác file_picker ở chỗ tách "chọn" khỏi "sao chép": [pick] trả dung lượng
/// ngay nên tệp quá lớn trên Google Drive bị từ chối tức thì, không phải tải
/// hết về máy trước.
class AndroidDocumentPicker {
  static const _channel = MethodChannel('app.chat/document_picker');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Trả null khi người dùng đóng trình chọn mà không chọn gì.
  Future<List<PickedDocument>?> pick() async {
    final raw = await _channel.invokeListMethod<Map<Object?, Object?>>('pick');
    if (raw == null || raw.isEmpty) return null;
    return [
      for (final item in raw)
        PickedDocument(
          uri: item['uri']! as String,
          name: item['name']! as String,
          size: (item['size'] as num?)?.toInt(),
        ),
    ];
  }

  /// Sao chép [document] về cache rồi đọc ra RAM. Ném
  /// [DocumentTooLargeException] khi nội dung thật vượt [maxBytes].
  Future<Uint8List> readBytes(
    PickedDocument document, {
    required int maxBytes,
  }) async {
    final String? path;
    try {
      path = await _channel.invokeMethod<String>('copyToCache', {
        'uri': document.uri,
        'name': document.name,
        'maxBytes': maxBytes,
      });
    } on PlatformException catch (e) {
      if (e.code == 'too_large') throw DocumentTooLargeException(document.name);
      rethrow;
    }
    return XFile(path!).readAsBytes();
  }
}
