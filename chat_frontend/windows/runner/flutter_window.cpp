#include "flutter_window.h"

#include <optional>
#include <variant>

#include "flutter/generated_plugin_registrant.h"
#include "single_instance.h"

#include <desktop_multi_window/desktop_multi_window_plugin.h>
#include <flutter_inappwebview_windows/flutter_inappwebview_windows_plugin_c_api.h>
#include <pasteboard/pasteboard_plugin.h>
#include <screen_retriever_windows/screen_retriever_windows_plugin_c_api.h>
#include <url_launcher_windows/url_launcher_windows.h>
#include <video_player_win/video_player_win_plugin_c_api.h>
#include <window_manager/window_manager_plugin.h>

#include <appmodel.h>

#include <string>

namespace {

// Nhãn hiển thị trong huy hiệu. Quá 99 thì hai chữ số cũng đã sát giới hạn đọc
// được ở kích thước 16x16 mà taskbar thu về, nên chốt ở "99+".
std::wstring BadgeLabel(int count) {
  if (count > 99) return L"99+";
  return std::to_wstring(count);
}

// Tạo HICON huy hiệu tròn đỏ có số tin chưa đọc, nền trong suốt, để làm overlay
// icon taskbar. count <= 0 trả về chấm tròn trơn. Người gọi phải DestroyIcon.
//
// Vẽ số bằng GDI thay vì dùng BadgeUpdateManager của WinRT: BadgeUpdateManager
// chỉ chạy khi app có package identity (tức phải đóng gói MSIX), còn overlay
// icon chạy ở mọi chế độ — bản .exe hiện tại cũng có huy hiệu số.
HICON CreateBadgeIcon(int count) {
  const int size = 32;

  BITMAPV5HEADER header = {};
  header.bV5Size = sizeof(BITMAPV5HEADER);
  header.bV5Width = size;
  header.bV5Height = size;
  header.bV5Planes = 1;
  header.bV5BitCount = 32;
  header.bV5Compression = BI_BITFIELDS;
  header.bV5RedMask = 0x00FF0000;
  header.bV5GreenMask = 0x0000FF00;
  header.bV5BlueMask = 0x000000FF;
  header.bV5AlphaMask = 0xFF000000;

  HDC hdc = GetDC(nullptr);
  void* bits = nullptr;
  HBITMAP color = CreateDIBSection(hdc, reinterpret_cast<BITMAPINFO*>(&header),
                                   DIB_RGB_COLORS, &bits, nullptr, 0);
  ReleaseDC(nullptr, hdc);
  if (!color || !bits) {
    if (color) DeleteObject(color);
    return nullptr;
  }

  // ARGB (0xAARRGGBB). Đỏ Material (#E53935) đặc trong hình tròn, ngoài trong suốt.
  // DIB là bottom-up nhưng hình tròn đối xứng nên chỉ số mảng tính theo chiều
  // nào cũng ra cùng kết quả.
  DWORD* pixels = static_cast<DWORD*>(bits);
  const double center = (size - 1) / 2.0;
  const double radius = size * 0.42;
  auto is_inside_circle = [&](int x, int y) {
    const double dx = x - center;
    const double dy = y - center;
    return (dx * dx + dy * dy) <= (radius * radius);
  };
  for (int y = 0; y < size; ++y) {
    for (int x = 0; x < size; ++x) {
      pixels[y * size + x] = is_inside_circle(x, y) ? 0xFFE53935 : 0x00000000;
    }
  }

  if (count > 0) {
    const std::wstring label = BadgeLabel(count);
    // Chữ càng nhiều càng phải nhỏ để nằm lọt trong đường tròn.
    const int font_height = label.size() >= 3 ? 15 : (label.size() == 2 ? 20 : 26);

    HDC mem_dc = CreateCompatibleDC(nullptr);
    HGDIOBJ old_bitmap = SelectObject(mem_dc, color);
    HFONT font = CreateFontW(font_height, 0, 0, 0, FW_BOLD, FALSE, FALSE, FALSE,
                             DEFAULT_CHARSET, OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS,
                             ANTIALIASED_QUALITY, DEFAULT_PITCH, L"Segoe UI");
    HGDIOBJ old_font = SelectObject(mem_dc, font);
    SetBkMode(mem_dc, TRANSPARENT);
    SetTextColor(mem_dc, RGB(255, 255, 255));

    RECT text_rect = {0, 0, size, size};
    DrawTextW(mem_dc, label.c_str(), -1, &text_rect,
              DT_CENTER | DT_VCENTER | DT_SINGLELINE | DT_NOCLIP);

    SelectObject(mem_dc, old_font);
    DeleteObject(font);
    SelectObject(mem_dc, old_bitmap);
    DeleteDC(mem_dc);

    // GDI vẽ chữ nhưng KHÔNG ghi kênh alpha — pixel chữ thành alpha 0 và biến
    // mất khi Windows blend overlay. Đặt lại alpha đặc cho toàn bộ hình tròn.
    GdiFlush();
    for (int y = 0; y < size; ++y) {
      for (int x = 0; x < size; ++x) {
        if (is_inside_circle(x, y)) {
          pixels[y * size + x] |= 0xFF000000;
        }
      }
    }
  }

  HBITMAP mask = CreateBitmap(size, size, 1, 1, nullptr);
  ICONINFO icon_info = {};
  icon_info.fIcon = TRUE;
  icon_info.hbmColor = color;
  icon_info.hbmMask = mask;
  HICON icon = CreateIconIndirect(&icon_info);

  DeleteObject(color);
  DeleteObject(mask);
  return icon;
}

// AppUserModelID mà Windows đang gán cho tiến trình. Chỉ có giá trị khi app
// chạy dưới dạng gói (MSIX) — bản .exe rời trả về chuỗi rỗng.
//
// Toast của flutter_local_notifications phải đăng ký đúng AUMID này: bản đóng
// gói mà khai AUMID tự chọn thì Windows coi là app khác và nuốt toast.
std::wstring CurrentPackageAppUserModelId() {
  UINT32 length = 0;
  LONG rc = GetCurrentApplicationUserModelId(&length, nullptr);
  if (rc != ERROR_INSUFFICIENT_BUFFER || length == 0) {
    return L"";  // APPMODEL_ERROR_NO_PACKAGE — app chưa đóng gói.
  }
  std::wstring aumid(length, L'\0');
  rc = GetCurrentApplicationUserModelId(&length, aumid.data());
  if (rc != ERROR_SUCCESS) return L"";
  aumid.resize(length == 0 ? 0 : length - 1);  // bỏ ký tự NUL cuối
  return aumid;
}

std::string ToUtf8(const std::wstring& value) {
  if (value.empty()) return "";
  const int needed = WideCharToMultiByte(CP_UTF8, 0, value.data(),
                                         static_cast<int>(value.size()),
                                         nullptr, 0, nullptr, nullptr);
  if (needed <= 0) return "";
  std::string result(needed, '\0');
  WideCharToMultiByte(CP_UTF8, 0, value.data(), static_cast<int>(value.size()),
                      result.data(), needed, nullptr, nullptr);
  return result;
}

// Plugin cho engine của cửa sổ xem ảnh riêng (Feature 038).
//
// CỐ Ý không gọi RegisterPlugins(): nhiều plugin giữ trạng thái chung của cả
// tiến trình và hỏng khi đăng ký lần hai — flutter_webrtc/livekit (cuộc gọi
// đang chạy), system_tray (khay thứ hai), flutter_local_notifications. Cửa sổ
// ảnh chỉ cần điều khiển cửa sổ của nó, phát video, ghi clipboard và webview
// (xem tài liệu Office). PDF (pdfium) là FFI — không cần đăng ký.
// desktop_multi_window tự đăng ký cho engine mới ngay sau callback này.
void RegisterMediaViewerWindowPlugins(flutter::PluginRegistry* registry) {
  WindowManagerPluginRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("WindowManagerPlugin"));
  ScreenRetrieverWindowsPluginCApiRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("ScreenRetrieverWindowsPluginCApi"));
  VideoPlayerWinPluginCApiRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("VideoPlayerWinPluginCApi"));
  PasteboardPluginRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("PasteboardPlugin"));
  UrlLauncherWindowsRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("UrlLauncherWindows"));
  FlutterInappwebviewWindowsPluginCApiRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("FlutterInappwebviewWindowsPluginCApi"));
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  DesktopMultiWindowSetWindowCreatedCallback([](void* controller) {
    auto* view_controller =
        reinterpret_cast<flutter::FlutterViewController*>(controller);
    RegisterMediaViewerWindowPlugins(view_controller->engine());
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // Kênh điều khiển huy hiệu overlay trên taskbar + truy vấn AUMID từ phía Dart.
  taskbar_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "app/windows_taskbar",
          &flutter::StandardMethodCodec::GetInstance());
  taskbar_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setBadgeCount") {
          int count = 0;
          if (const auto* args =
                  std::get_if<flutter::EncodableMap>(call.arguments())) {
            auto it = args->find(flutter::EncodableValue("count"));
            if (it != args->end()) {
              if (const auto* value = std::get_if<int32_t>(&it->second)) {
                count = *value;
              }
            }
          }
          SetUnreadCount(count);
          result->Success();
        } else if (call.method_name() == "getPackageAppUserModelId") {
          const std::string aumid = ToUtf8(CurrentPackageAppUserModelId());
          // Chuỗi rỗng → chưa đóng gói; trả null để Dart dùng AUMID mặc định.
          if (aumid.empty()) {
            result->Success();
          } else {
            result->Success(flutter::EncodableValue(aumid));
          }
        } else {
          result->NotImplemented();
        }
      });

  // Đăng ký message phát khi taskbar button được (tái) tạo — cần vẽ lại overlay
  // sau khi Explorer khởi động lại.
  taskbar_button_created_msg_ = RegisterWindowMessage(L"TaskbarButtonCreated");

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::SetUnreadCount(int count) {
  unread_count_ = count < 0 ? 0 : count;
  ApplyOverlayIcon();
}

void FlutterWindow::ApplyOverlayIcon() {
  HWND hwnd = GetHandle();
  if (!hwnd) return;

  if (!taskbar_list_) {
    HRESULT hr = CoCreateInstance(CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&taskbar_list_));
    if (FAILED(hr) || !taskbar_list_) {
      taskbar_list_ = nullptr;
      return;
    }
    taskbar_list_->HrInit();
  }

  if (unread_count_ > 0) {
    HICON icon = CreateBadgeIcon(unread_count_);
    // Mô tả cho trình đọc màn hình. Giữ ASCII: build chưa bật cờ MSVC /utf-8
    // nên wide-literal có dấu tiếng Việt sẽ bị dịch sai thành ký tự rác.
    const std::wstring description =
        std::to_wstring(unread_count_) + L" unread messages";
    taskbar_list_->SetOverlayIcon(hwnd, icon, description.c_str());
    if (icon) DestroyIcon(icon);
  } else {
    taskbar_list_->SetOverlayIcon(hwnd, nullptr, L"");
  }
}

void FlutterWindow::OnDestroy() {
  if (taskbar_list_) {
    taskbar_list_->Release();
    taskbar_list_ = nullptr;
  }

  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  // Người dùng mở lại app trong khi bản này đang ẩn dưới khay → tiến trình mới
  // đã tự thoát và nhờ cửa sổ này hiện lên.
  const UINT activation_message = single_instance::ActivationMessage();
  if (activation_message != 0 && message == activation_message) {
    single_instance::ActivateWindow(hwnd);
    return 0;
  }

  // Taskbar button vừa được (tái) tạo (vd Explorer khởi động lại) → vẽ lại
  // overlay để chấm đỏ không bị mất.
  if (taskbar_button_created_msg_ != 0 &&
      message == taskbar_button_created_msg_) {
    ApplyOverlayIcon();
    return 0;
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
