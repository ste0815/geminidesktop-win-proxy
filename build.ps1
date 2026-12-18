param(
    [ValidateSet("Release", "Debug")]
    [string]$Config = "Release"
)

$ErrorActionPreference = "Stop"
$ProjectDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$BuildDir = Join-Path $ProjectDir "build"

# 查找 Visual Studio 2022 及内置 CMake
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$cmake = Get-Command cmake -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $cmake -and (Test-Path $vswhere)) {
    $vsInstall = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($vsInstall) {
        $candidate = Join-Path $vsInstall "Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe"
        if (Test-Path $candidate) { $cmake = $candidate }
    }
}

if (-not $cmake) {
    throw "未找到 cmake.exe，请安装 CMake 或 Visual Studio C++ 构建工具。"
}

Write-Host "[build] 使用 CMake: $cmake"
& $cmake -S $ProjectDir -B $BuildDir -A x64 -DSTATIC_RUNTIME=ON
if ($LASTEXITCODE -ne 0) { throw "CMake 配置失败" }

& $cmake --build $BuildDir --config $Config --target version
if ($LASTEXITCODE -ne 0) { throw "编译 version.dll 失败" }

$dllPath = Join-Path $BuildDir "$Config\version.dll"
if (-not (Test-Path $dllPath)) {
    throw "未找到编译产物: $dllPath"
}

$distDir = Join-Path $ProjectDir "dist"
New-Item -ItemType Directory -Force -Path $distDir | Out-Null
Copy-Item $dllPath (Join-Path $distDir "version.dll") -Force
Copy-Item (Join-Path $ProjectDir "config.json") (Join-Path $distDir "config.json") -Force
foreach ($bat in @("install.bat", "uninstall.bat")) {
    $batPath = Join-Path $ProjectDir $bat
    if (Test-Path $batPath) { Copy-Item $batPath (Join-Path $distDir $bat) -Force }
}

$info = Get-Item (Join-Path $distDir "version.dll")
Write-Host "[build] 编译与打包完成: $distDir (version.dll: $([math]::Round($info.Length / 1KB, 1)) KB)" -ForegroundColor Green
