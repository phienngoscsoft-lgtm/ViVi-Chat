// Entry point cho download file đa nền tảng. Trên web (`dart.library.html`)
// dùng implementation fetch-as-blob + `<a download>` để buộc trình duyệt
// lưu file thay vì mở tab. Trên native (`dart.library.io`) fallback
// `url_launcher` external (nền tảng mobile/desktop chưa cần native save).
export 'file_downloader_io.dart'
    if (dart.library.html) 'file_downloader_web.dart';
