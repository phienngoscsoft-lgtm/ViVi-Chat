import 'package:flutter/material.dart';

/// Loại tệp để chọn icon và quyết định có ảnh thu nhỏ hay không (FR-012).
enum DeviceFileKind {
  image(Icons.image, Color(0xFF2E9E5B), hasThumbnail: true),
  video(Icons.movie, Color(0xFF7A4DE0), hasThumbnail: true),
  pdf(Icons.picture_as_pdf, Color(0xFFE5453B), hasThumbnail: true),
  word(Icons.description, Color(0xFF2B6CD9)),
  excel(Icons.table_chart, Color(0xFF1E8E4E)),
  powerpoint(Icons.slideshow, Color(0xFFD9652B)),
  archive(Icons.folder_zip, Color(0xFF8A6D3B)),
  audio(Icons.audiotrack, Color(0xFFD13B8C)),
  text(Icons.article, Color(0xFF5F6B7A)),
  other(Icons.insert_drive_file, Color(0xFF7589A3));

  const DeviceFileKind(this.icon, this.color, {this.hasThumbnail = false});

  final IconData icon;
  final Color color;
  final bool hasThumbnail;

  /// Ưu tiên mime MediaStore báo; mime trống hoặc chung chung thì suy từ đuôi.
  static DeviceFileKind of({required String name, String? mime}) {
    final fromMime = _fromMime(mime);
    if (fromMime != null) return fromMime;
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return other;
    return _byExtension[name.substring(dot + 1).toLowerCase()] ?? other;
  }

  static DeviceFileKind? _fromMime(String? mime) {
    if (mime == null) return null;
    if (mime.startsWith('image/')) return image;
    if (mime.startsWith('video/')) return video;
    if (mime.startsWith('audio/')) return audio;
    if (mime == 'application/pdf') return pdf;
    return null;
  }

  static const _byExtension = {
    'jpg': image,
    'jpeg': image,
    'png': image,
    'gif': image,
    'webp': image,
    'heic': image,
    'bmp': image,
    'mp4': video,
    'mov': video,
    'mkv': video,
    'webm': video,
    '3gp': video,
    'pdf': pdf,
    'doc': word,
    'docx': word,
    'odt': word,
    'rtf': word,
    'xls': excel,
    'xlsx': excel,
    'ods': excel,
    'csv': excel,
    'ppt': powerpoint,
    'pptx': powerpoint,
    'odp': powerpoint,
    'zip': archive,
    'rar': archive,
    '7z': archive,
    'tar': archive,
    'gz': archive,
    'mp3': audio,
    'wav': audio,
    'm4a': audio,
    'aac': audio,
    'ogg': audio,
    'txt': text,
    'md': text,
    'json': text,
    'xml': text,
    'log': text,
  };
}
