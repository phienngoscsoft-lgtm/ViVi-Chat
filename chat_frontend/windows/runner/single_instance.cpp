#include "single_instance.h"

namespace {

// "Local\" → phạm vi mỗi phiên đăng nhập, nên hai người dùng đăng nhập cùng
// lúc trên một máy vẫn mở được app riêng.
constexpr const wchar_t kMutexName[] = L"Local\\ViViChat.SingleInstance";
constexpr const wchar_t kMainWindowProp[] = L"ViViChat.MainWindow";
constexpr const wchar_t kActivationMessageName[] = L"ViViChat.ActivateWindow";

HWND FindRunningInstanceWindow() {
  HWND found = nullptr;
  ::EnumWindows(
      [](HWND window, LPARAM lparam) -> BOOL {
        if (::GetPropW(window, kMainWindowProp) == nullptr) {
          return TRUE;  // không phải cửa sổ chính của ViVi Chat → duyệt tiếp
        }
        *reinterpret_cast<HWND*>(lparam) = window;
        return FALSE;
      },
      reinterpret_cast<LPARAM>(&found));
  return found;
}

}  // namespace

UINT single_instance::ActivationMessage() {
  static const UINT message = ::RegisterWindowMessageW(kActivationMessageName);
  return message;
}

bool single_instance::AcquireOrActivateRunningInstance() {
  // Handle cố ý không đóng: Windows tự giải phóng mutex khi tiến trình kết thúc,
  // kể cả khi app thoát bằng exit(0) từ menu khay.
  ::CreateMutexW(nullptr, TRUE, kMutexName);
  if (::GetLastError() != ERROR_ALREADY_EXISTS) {
    // Gồm cả trường hợp tạo mutex thất bại: thà mở app còn hơn không mở được.
    return true;
  }

  HWND running_window = FindRunningInstanceWindow();
  if (running_window != nullptr) {
    // Windows chỉ cho tiến trình đang giữ foreground nhường quyền bật cửa sổ.
    // Tiến trình này đang giữ vì người dùng vừa khởi động nó.
    DWORD running_pid = 0;
    ::GetWindowThreadProcessId(running_window, &running_pid);
    ::AllowSetForegroundWindow(running_pid);
    ::PostMessageW(running_window, ActivationMessage(), 0, 0);
  }
  // Không tìm thấy cửa sổ nghĩa là bản đang chạy còn đang khởi tạo — vẫn thoát
  // để không có hai tiến trình; cửa sổ của bản kia sẽ tự hiện lên.
  return false;
}

void single_instance::MarkMainWindow(HWND window) {
  ::SetPropW(window, kMainWindowProp, reinterpret_cast<HANDLE>(1));
}

void single_instance::ActivateWindow(HWND window) {
  ::ShowWindow(window, ::IsIconic(window) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window);
}
