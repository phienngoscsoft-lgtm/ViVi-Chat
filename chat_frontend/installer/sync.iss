; ============================================================================
; Inno Setup script — đóng gói bản Windows của app NovaChat thành trình cài đặt
; ----------------------------------------------------------------------------
; Chạy TRÊN MÁY WINDOWS:
;   1. Cài Inno Setup: https://jrsoftware.org/isdl.php
;   2. Build app ở chế độ Release (xem installer/README.md) — trỏ backend prod.
;   3. Mở file này bằng Inno Setup Compiler → Build (Ctrl+F9).
;   4. File cài đặt xuất ra: installer/dist/NovaChat-Setup-1.0.0.exe
;
; Có thể đổi đường dẫn thư mục Release qua biến ReleaseDir bên dưới nếu cần.
; ============================================================================

#define AppName "NovaChat"
#define AppVersion "1.0.0"
#define AppPublisher "NovaChat"
#define AppExeName "NovaChat.exe"

; Thư mục chứa kết quả build Release (tương đối so với file .iss này).
; Mặc định: ..\build\windows\x64\runner\Release
; Nếu Flutter cũ xuất ra ..\build\windows\runner\Release thì sửa lại dòng dưới.
#define ReleaseDir "..\build\windows\x64\runner\Release"

[Setup]
; AppId giữ nguyên chuỗi cũ dù app đã đổi tên: Windows nhận diện bản cài qua
; AppId, đổi là bản mới cài song song thay vì nâng cấp đè bản khách đang dùng.
AppId={{8F2C1A94-7B3E-4D6A-9C11-SYNCCHATAPP01}}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
; Cài cho từng user → không cần quyền Admin (hợp lý cho bản dùng thử).
; Đổi thành "admin" nếu muốn cài vào Program Files chung cho mọi user.
PrivilegesRequired=lowest
OutputDir=dist
OutputBaseFilename=NovaChat-Setup-{#AppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExeName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
; Tự đóng app đang chạy khi cài đè. "force" = nếu app không phản hồi yêu cầu
; đóng lịch sự của Restart Manager thì tắt cứng, thay vì dừng lại báo lỗi.
CloseApplications=force
; Không tự mở lại app sau khi cài xong — người dùng tự bấm ở bước cuối wizard.
RestartApplications=no
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
; Chỉ dùng English mặc định để đảm bảo build được ở mọi máy/CI.
; Muốn wizard tiếng Việt: tải Vietnamese.isl (bản dịch không chính thức của Inno
; Setup) vào thư mục "Languages" của Inno Setup rồi thêm dòng:
;   Name: "vietnamese"; MessagesFile: "compiler:Languages\Vietnamese.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[InstallDelete]
; Bản cũ cài exe tên SYNC.exe. Cài đè không xoá file lạ, nên không dọn thì máy
; khách còn lại một exe mồ côi chạy được nhưng không bao giờ được cập nhật nữa.
Type: files; Name: "{app}\SYNC.exe"

[Files]
; Đóng gói TOÀN BỘ thư mục Release (exe + DLL + thư mục data/) — bắt buộc.
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{group}\{cm:UninstallProgram,{#AppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
; Gỡ app không tự tắt tiến trình đang chạy — process cũ sẽ sống sót và giữ file,
; khiến lần cài lại sau đó báo "đang được ứng dụng khác sử dụng".
; Hai bước: taskkill thường gửi WM_CLOSE (đóng lịch sự), sau đó /f tắt cứng phần
; còn sót. Lệnh thứ hai báo lỗi 128 nếu process đã thoát — Inno bỏ qua exit code.
Filename: "{sys}\taskkill.exe"; Parameters: "/im {#AppExeName}"; Flags: runhidden; RunOnceId: "CloseAppGracefully"
Filename: "{sys}\taskkill.exe"; Parameters: "/f /im {#AppExeName}"; Flags: runhidden; RunOnceId: "KillAppForced"

[Code]
// Mục tự khởi động do CHÍNH APP ghi khi người dùng bật "Khởi động cùng hệ thống"
// (tên "SYNC" — xem WindowsStartupRegistrar trong
// lib/services/launch_at_startup/launch_at_startup_registrar.dart). Bộ cài không
// tạo nó nên [Registry] không tự dọn được: gỡ app mà để lại thì mỗi lần đăng nhập
// Windows lại gọi một exe không còn tồn tại, và Task Manager hiện một mục "ma".
const
  StartupEntryName = 'SYNC';
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';
  StartupApprovedKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run';

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
  begin
    RegDeleteValue(HKCU, RunKey, StartupEntryName);
    RegDeleteValue(HKCU, StartupApprovedKey, StartupEntryName);
  end;
end;
