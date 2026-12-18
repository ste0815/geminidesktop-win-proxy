param(
    [string]$GeminiAppDir = "",
    [switch]$ForceStop,
    [switch]$RemoveLogs
)

$ErrorActionPreference = "Stop"

if (-not $GeminiAppDir) {
    $geminiRoot = Join-Path $env:LOCALAPPDATA "Google\Gemini"
    if (-not (Test-Path $geminiRoot)) {
        Write-Host "[uninstall] 未找到 Gemini 安装目录: $geminiRoot"
        exit 0
    }
    $appDirs = Get-ChildItem $geminiRoot -Directory -Filter "app-*"
} else {
    $appDirs = @(Get-Item $GeminiAppDir)
}

$running = Get-Process -Name "Gemini", "GeminiConnector" -ErrorAction SilentlyContinue
if ($running) {
    if ($ForceStop) {
        $running | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 800
    } else {
        throw "检测到 Gemini 正在运行，请先退出或添加 -ForceStop 参数。"
    }
}

foreach ($dir in $appDirs) {
    $dll = Join-Path $dir.FullName "version.dll"
    $cfg = Join-Path $dir.FullName "config.json"
    if (Test-Path $dll) {
        Remove-Item $dll -Force
        Write-Host "[uninstall] 已删除: $dll"
    }
    if (Test-Path $cfg) {
        Remove-Item $cfg -Force
        Write-Host "[uninstall] 已删除: $cfg"
    }
    if ($RemoveLogs) {
        $logs = Join-Path $dir.FullName "logs"
        if (Test-Path $logs) {
            Remove-Item $logs -Recurse -Force
            Write-Host "[uninstall] 已删除日志目录: $logs"
        }
    }
}

Write-Host "[uninstall] 卸载完成。" -ForegroundColor Green
