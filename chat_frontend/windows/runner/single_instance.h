#ifndef RUNNER_SINGLE_INSTANCE_H_
#define RUNNER_SINGLE_INSTANCE_H_

#include <windows.h>

// Chỉ cho phép một tiến trình ViVi Chat chạy trong mỗi phiên đăng nhập Windows.
//
// Nhấn nút X không thoát app mà chỉ ẩn cửa sổ xuống khay (xem onWindowClose
// trong lib/app.dart). Không có chốt này, mở lại app từ shortcut sẽ sinh thêm
// một tiến trình với icon khay, kết nối realtime và Hive box riêng.
namespace single_instance {

// Thông điệp cửa sổ mà tiến trình khởi động sau gửi cho tiến trình đang chạy
// để yêu cầu hiện lại cửa sổ. Trả 0 nếu Windows không đăng ký được.
UINT ActivationMessage();

// Trả true nếu tiến trình này là bản duy nhất và được phép chạy tiếp. Nếu đã
// có bản khác, đánh thức cửa sổ của bản đó rồi trả false.
bool AcquireOrActivateRunningInstance();

// Đánh dấu cửa sổ chính để tiến trình khởi động sau tìm thấy được.
void MarkMainWindow(HWND window);

// Hiện và đưa cửa sổ lên trước — kể cả khi đang ẩn dưới khay hoặc thu nhỏ.
void ActivateWindow(HWND window);

}  // namespace single_instance

#endif  // RUNNER_SINGLE_INSTANCE_H_
