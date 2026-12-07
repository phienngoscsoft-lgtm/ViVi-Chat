#Requires -Version 7
<#
.SYNOPSIS
  Chuẩn bị sẵn thư viện native cho build Windows, chạy TRƯỚC `flutter build windows`.

.DESCRIPTION
  Hai phụ thuộc native của app đều tự tải binary từ GitHub Releases ngay giữa lúc
  build, mỗi cái một lần, không thử lại và không kiểm tra file tải về:

    * flutter_webrtc — libwebrtc.zip, tải + giải nén trong CMake.
    * pdfium_dart    — pdfium-win-x64.tgz, tải trong hook/build.dart (native assets).

  Mạng runner chỉ cần chớp một nhịp là job đỏ, mà thông báo lỗi thì mù mờ
  ("The response ended prematurely" / "Building native assets failed"). Script này
  tải trước bằng curl có retry + kiểm tra archive mở được, đặt file đúng chỗ hai
  package đó kiểm tra, để bước build không phải chạm mạng nữa.

  Dùng chung cho build-windows.yml và build-windows-msix.yml.
#>
param(
    # Thư mục dự án Flutter (chứa pubspec.yaml) — nơi đặt .dart_tool cho pdfium.
    [Parameter(Mandatory = $true)][string] $FlutterProjectDir
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Find-PubPackageDir {
    param([Parameter(Mandatory = $true)][string] $NamePrefix)

    $roots = @(
        $env:PUB_CACHE,
        "$env:LOCALAPPDATA\Pub\Cache",
        "$env:APPDATA\Pub\Cache",
        "$env:USERPROFILE\.pub-cache"
    ) | Where-Object { $_ }

    foreach ($root in $roots) {
        foreach ($hosted in @('hosted\pub.dev', 'hosted\pub.dartlang.org')) {
            $hostedDir = Join-Path $root $hosted
            if (-not (Test-Path $hostedDir)) { continue }
            $match = Get-ChildItem $hostedDir -Directory -Filter "$NamePrefix-*" -ErrorAction SilentlyContinue |
                Select-Object -First 1
            if ($match) { return $match.FullName }
        }
    }
    throw "Không tìm thấy package '$NamePrefix' trong pub cache"
}

# Tải bằng curl.exe chứ không phải Invoke-WebRequest: IWR hay đứt nửa chừng với
# file lớn từ GitHub Releases, không tự thử lại và không phát hiện file tải thiếu.
# $Validate nhận đường dẫn file và ném lỗi nếu archive hỏng; file hỏng bị xoá hẳn
# để vòng sau tải lại từ đầu.
function Save-ArchiveWithRetry {
    param(
        [Parameter(Mandatory = $true)][string] $Url,
        [Parameter(Mandatory = $true)][string] $OutFile,
        [Parameter(Mandatory = $true)][scriptblock] $Validate,
        [int] $MaxAttempts = 5
    )

    foreach ($attempt in 1..$MaxAttempts) {
        & curl.exe --location --fail --show-error --silent `
            --retry 5 --retry-delay 5 --retry-all-errors `
            --connect-timeout 30 --max-time 900 `
            --output $OutFile $Url

        if ($LASTEXITCODE -eq 0 -and (Test-Path $OutFile)) {
            try {
                & $Validate $OutFile
                return
            } catch {
                Write-Host "Lần $attempt : archive hỏng — $($_.Exception.Message)"
            }
        } else {
            Write-Host "Lần $attempt : curl lỗi (exit $LASTEXITCODE)"
        }

        Remove-Item $OutFile -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds (10 * $attempt)
    }
    throw "Tải thất bại sau $MaxAttempts lần: $Url"
}

$validateZip = { param($path) [IO.Compression.ZipFile]::OpenRead($path).Dispose() }
$validateTgz = {
    param($path)
    & tar.exe -tzf $path > $null
    if ($LASTEXITCODE -ne 0) { throw "tar không đọc được $path" }
}

# --- flutter_webrtc: libwebrtc.zip -------------------------------------------
#
# Giải nén sẵn vào pub cache (thư mục THẬT). CMake >= 3.28 (bundled trong Visual
# Studio mà Flutter dùng — không đổi được qua PATH) chặn file(ARCHIVE_EXTRACT)
# "qua symlink"; mà Flutter trỏ plugin bằng .plugin_symlinks nên flutter_webrtc
# extract libwebrtc.zip sẽ fail "Cannot extract through symlink". CMakeLists của
# flutter_webrtc chỉ extract khi zip HOẶC thư mục libwebrtc chưa có → ta chuẩn bị
# sẵn cả hai (Expand-Archive không dính hạn chế của libarchive) để CMake bỏ qua.
function Initialize-LibWebRtc {
    $packageDir = Find-PubPackageDir -NamePrefix 'flutter_webrtc'
    Write-Host "flutter_webrtc: $packageDir"

    $thirdParty = Join-Path $packageDir 'third_party'
    $downloads = Join-Path $thirdParty 'downloads'
    New-Item -ItemType Directory -Force -Path $downloads | Out-Null

    $zip = Join-Path $downloads 'libwebrtc.zip'
    $cmakeLists = Get-Content (Join-Path $thirdParty 'CMakeLists.txt') -Raw
    $url = [regex]::Match($cmakeLists, 'DOWNLOAD_URL\s+"([^"]+)"').Groups[1].Value
    if (-not $url) { throw 'Không đọc được DOWNLOAD_URL từ CMakeLists.txt' }

    if (-not (Test-Path $zip)) {
        Write-Host "Tải libwebrtc: $url"
        Save-ArchiveWithRetry -Url $url -OutFile $zip -Validate $validateZip
    }
    if (-not (Test-Path (Join-Path $thirdParty 'libwebrtc'))) {
        Write-Host "Giải nén libwebrtc.zip -> $thirdParty"
        Expand-Archive -Path $zip -DestinationPath $thirdParty -Force
    }
    Get-ChildItem $thirdParty
}

# --- pdfium_dart: pdfium.dll (native assets) ---------------------------------
#
# hook/build.dart tải pdfium-win-x64.tgz rồi ghi bin/pdfium.dll vào
# <outputDirectoryShared>/<release>/win-x64/, và thoát sớm nếu file đã có. Đặt sẵn
# file đó ở đúng đường dẫn hooks runner dùng thì hook không cần mạng. Tag release
# đọc thẳng từ hook để không lệch khi nâng phiên bản package.
function Initialize-Pdfium {
    param([Parameter(Mandatory = $true)][string] $ProjectDir)

    $packageDir = Find-PubPackageDir -NamePrefix 'pdfium_dart'
    Write-Host "pdfium_dart: $packageDir"

    $hookSource = Get-Content (Join-Path $packageDir 'hook\build.dart') -Raw
    $release = [regex]::Match($hookSource, "_pdfiumRelease\s*=\s*'([^']+)'").Groups[1].Value
    if (-not $release) { throw 'Không đọc được _pdfiumRelease từ hook/build.dart' }

    $sharedDir = Join-Path $ProjectDir ".dart_tool\hooks_runner\shared\pdfium_dart\build\$($release.Replace('%2F', '_'))\win-x64"
    $dll = Join-Path $sharedDir 'pdfium.dll'
    if (Test-Path $dll) {
        Write-Host "pdfium.dll đã có sẵn: $dll"
        return
    }

    New-Item -ItemType Directory -Force -Path $sharedDir | Out-Null
    $tgz = Join-Path $sharedDir 'pdfium-win-x64.tgz'
    $url = "https://github.com/bblanchon/pdfium-binaries/releases/download/$release/pdfium-win-x64.tgz"
    Write-Host "Tải pdfium: $url"
    Save-ArchiveWithRetry -Url $url -OutFile $tgz -Validate $validateTgz

    & tar.exe -xzf $tgz -C $sharedDir 'bin/pdfium.dll'
    if ($LASTEXITCODE -ne 0) { throw 'Không giải nén được bin/pdfium.dll' }
    Move-Item (Join-Path $sharedDir 'bin\pdfium.dll') $dll -Force
    Remove-Item (Join-Path $sharedDir 'bin') -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item $tgz -Force -ErrorAction SilentlyContinue
    Get-Item $dll
}

Initialize-LibWebRtc
Initialize-Pdfium -ProjectDir (Resolve-Path $FlutterProjectDir).Path
