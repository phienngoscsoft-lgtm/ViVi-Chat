import 'launch_at_startup_registrar.dart';

/// Web không có registry; chỉ tồn tại để bản web biên dịch được (bản web không
/// bao giờ chọn nhánh Windows).
StartupRegistry createWindowsStartupRegistry() =>
    throw UnsupportedError('Registry Windows không có trên web');
