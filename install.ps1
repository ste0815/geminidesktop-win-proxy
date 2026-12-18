param(
    [string]$GeminiAppDir = "",
    [switch]$ForceStop,
    [switch]$PreserveConfig
)

$ErrorActionPreference = "Stop"
$ProjectDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# 优先使用同目录的 version.dll，兼容源码根目录下的 dist\version.dll
$DistDll = Join-Path $ProjectDir "version.dll"
if (-not (Test-Path $DistDll)) {
    $DistDll = Join-Path $ProjectDir "dist\version.dll"
}
$DistConfig = Join-Path $ProjectDir "config.json"

if (-not (Test-Path $DistDll)) {
    throw "未找到 version.dll，请确保与脚本在同一目录（或先运行 .\build.ps1）。"
}
if (-not (Test-Path $DistConfig)) {
    throw "未找到 config.json，请确保与脚本在同一目录。"
}

# 自动定位 %LOCALAPPDATA%\Google\Gemini\app-* 最新版本目录
if (-not $GeminiAppDir) {
    $geminiRoot = Join-Path $env:LOCALAPPDATA "Google\Gemini"
    if (-not (Test-Path $geminiRoot)) {
        throw "未找到 Gemini 安装目录: $geminiRoot"
    }
    $appDirs = Get-ChildItem $geminiRoot -Directory -Filter "app-*" | Sort-Object {
        $verText = $_.Name -replace "^app-", ""
        try { [version]$verText } catch { [version]"0.0.0" }
    } -Descending
    if (-not $appDirs -or $appDirs.Count -eq 0) {
        throw "未在 $geminiRoot 下找到 app-* 版本目录"
    }
    $GeminiAppDir = $appDirs[0].FullName
}

if (-not (Test-Path (Join-Path $GeminiAppDir "Gemini.exe"))) {
    throw "目标目录不含 Gemini.exe: $GeminiAppDir"
}

$running = Get-Process -Name "Gemini", "GeminiConnector", "GeminiAppLauncher", "GeminiCrashpadHandler" -ErrorAction SilentlyContinue
if ($running) {
    if ($ForceStop) {
        Write-Host "[install] 正在关闭运行中的 Gemini / GeminiConnector 进程..."
        $running | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 800
    } else {
        throw "检测到 Gemini 正在运行，请先彻底关闭 Gemini（含托盘图标）后再执行，或添加 -ForceStop 参数。"
    }
}

Write-Host "[install] 目标目录: $GeminiAppDir"
Copy-Item $DistDll (Join-Path $GeminiAppDir "version.dll") -Force

$targetConfig = Join-Path $GeminiAppDir "config.json"
if ($PreserveConfig -and (Test-Path $targetConfig)) {
    Write-Host "[install] 已保留现有配置文件: $targetConfig"
} else {
    Copy-Item $DistConfig $targetConfig -Force
    Write-Host "[install] 已写入配置文件: $targetConfig"
}

Write-Host "[install] 补丁部署成功！日志目录: $(Join-Path $GeminiAppDir 'logs')" -ForegroundColor Green
