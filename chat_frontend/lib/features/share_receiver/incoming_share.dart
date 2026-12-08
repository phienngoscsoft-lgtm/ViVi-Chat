import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import '../../core/router.dart';

/// Loại tệp được chia sẻ từ hệ điều hành — quyết định hạn mức dung lượng áp
/// dụng, khớp với `app.storage.max-*-mb` của backend.
enum SharedFileKind {
  image(20),
  video(100),
  file(200);

  const SharedFileKind(this.maxMegabytes);

  final int maxMegabytes;

  int get maxBytes => maxMegabytes * 1024 * 1024;
}

/// Một tệp nhận được qua share sheet. Đường dẫn trỏ tới bản sao trong thư mục
/// tạm do plugin tạo, nên chỉ dùng được trong phiên chia sẻ hiện tại.
class SharedFileRef {
  const SharedFileRef({required this.path, required this.kind, this.mimeType});

  final String path;
  final SharedFileKind kind;
  final String? mimeType;
}

/// Nội dung người dùng chia sẻ từ ứng dụng khác vào ViVi Chat.
///
/// Hệ điều hành gộp mọi loại vào cùng một danh sách `SharedMediaFile`, trong đó
/// text và URL đi trong trường `path` chứ không phải một tệp có thật — tách hai
/// nhánh ngay tại đây để phần còn lại của luồng không phải đoán.
class IncomingShare {
  const IncomingShare({this.files = const [], this.text});

  final List<SharedFileRef> files;
  final String? text;

  bool get isEmpty => files.isEmpty && (text == null || text!.trim().isEmpty);

  factory IncomingShare.fromSharedMedia(List<SharedMediaFile> media) {
    final files = <SharedFileRef>[];
    final texts = <String>[];

    for (final item in media) {
      switch (item.type) {
        case SharedMediaType.text:
        case SharedMediaType.url:
          if (item.path.trim().isNotEmpty) texts.add(item.path.trim());
        case SharedMediaType.image:
          files.add(
            SharedFileRef(
              path: item.path,
              kind: SharedFileKind.image,
              mimeType: item.mimeType,
            ),
          );
        case SharedMediaType.video:
          files.add(
            SharedFileRef(
              path: item.path,
              kind: SharedFileKind.video,
              mimeType: item.mimeType,
            ),
          );
        case SharedMediaType.file:
          files.add(
            SharedFileRef(
              path: item.path,
              kind: SharedFileKind.file,
              mimeType: item.mimeType,
            ),
          );
      }
    }

    return IncomingShare(
      files: files,
      text: texts.isEmpty ? null : texts.join('\n'),
    );
  }
}

/// Nội dung chia sẻ đang chờ được mở màn chọn người nhận.
///
/// Mọi nội dung nhận từ hệ thống đều đi qua đây thay vì đẩy route ngay: lúc
/// khởi động lạnh, app còn đang ở splash và chưa chắc đã đăng nhập.
final pendingShareProvider = StateProvider<IncomingShare?>((ref) => null);

/// Mở màn chọn người nhận nếu đang có nội dung chờ, rồi dọn hàng đợi.
///
/// Đẩy qua [pushAboveMainScreen] để splash không bao giờ nằm dưới màn chia sẻ
/// — nếu còn, gửi xong pop về sẽ kẹt ở màn trắng quay vòng.
void openPendingShare(WidgetRef ref) {
  final share = ref.read(pendingShareProvider);
  if (share == null) return;
  ref.read(pendingShareProvider.notifier).state = null;
  pushAboveMainScreen(
    ref.read(routerProvider),
    '/share-receiver',
    extra: share,
  );
}
