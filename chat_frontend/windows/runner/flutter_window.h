#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>

#include "win32_window.h"

// shobjidl.h (ITaskbarList3) phải nằm SAU win32_window.h vì cần <windows.h>
// được include trước.
#include <shobjidl.h>

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Kênh nhận yêu cầu cập nhật huy hiệu "tin chưa đọc" trên icon taskbar, và
  // truy vấn AppUserModelID thật của tiến trình.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      taskbar_channel_;

  // ITaskbarList3 để đặt overlay icon; tạo lazy, giữ lại để tái dùng.
  ITaskbarList3* taskbar_list_ = nullptr;

  // Số tin chưa đọc đang hiển thị — giữ lại để vẽ lại khi taskbar bị dựng lại
  // (Explorer restart phát message TaskbarButtonCreated). 0 = không có huy hiệu.
  int unread_count_ = 0;

  // Mã message "TaskbarButtonCreated" (đăng ký runtime).
  UINT taskbar_button_created_msg_ = 0;

  // Đặt số tin chưa đọc hiển thị trên icon taskbar (0 = gỡ huy hiệu).
  void SetUnreadCount(int count);

  // Áp overlay icon theo unread_count_ hiện tại.
  void ApplyOverlayIcon();
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
