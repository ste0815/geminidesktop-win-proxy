@echo off
setlocal EnableDelayedExpansion
chcp 65001 >nul

title Gemini Windows 代理补丁卸载工具

echo ================================================
echo      Gemini Windows 代理补丁 一键卸载工具
echo ================================================
echo.

REM 1. 检查 Gemini 及后台守护进程是否正在运行
set "IS_RUNNING=0"
tasklist /FI "IMAGENAME eq Gemini.exe" 2>nul | find /I "Gemini.exe" >nul && set "IS_RUNNING=1"
tasklist /FI "IMAGENAME eq GeminiConnector.exe" 2>nul | find /I "GeminiConnector.exe" >nul && set "IS_RUNNING=1"
tasklist /FI "IMAGENAME eq GeminiAppLauncher.exe" 2>nul | find /I "GeminiAppLauncher.exe" >nul && set "IS_RUNNING=1"
tasklist /FI "IMAGENAME eq GeminiCrashpadHandler.exe" 2>nul | find /I "GeminiCrashpadHandler.exe" >nul && set "IS_RUNNING=1"

if "%IS_RUNNING%"=="1" (
    echo [提示] 检测到 Gemini（或后台托盘/守护进程）仍在运行中！
    echo.
    echo 请先彻底关闭 Gemini（右键右下角系统托盘 Gemini 图标选择「退出」），
    echo 然后再重新双击运行本脚本。
    echo.
    pause
    exit /b 1
)

REM 2. 自动探测 Gemini 安装根目录（支持任意用户名与自定义安装路径）
set "GEMINI_ROOT="
for %%K in (
    "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\Gemini"
    "HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall\Gemini"
    "HKLM\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Gemini"
) do (
    if not defined GEMINI_ROOT (
        for /f "tokens=2,*" %%A in ('reg query %%~K /v InstallLocation 2^>nul ^| find /I "InstallLocation"') do (
            if exist "%%B" set "GEMINI_ROOT=%%B"
        )
    )
)

if not defined GEMINI_ROOT (
    if exist "%LOCALAPPDATA%\Google\Gemini" set "GEMINI_ROOT=%LOCALAPPDATA%\Google\Gemini"
)
if not defined GEMINI_ROOT (
    if exist "%LOCALAPPDATA%\Programs\Google\Gemini" set "GEMINI_ROOT=%LOCALAPPDATA%\Programs\Google\Gemini"
)
if not defined GEMINI_ROOT (
    if exist "%ProgramFiles%\Google\Gemini" set "GEMINI_ROOT=%ProgramFiles%\Google\Gemini"
)
if not defined GEMINI_ROOT (
    if exist "%ProgramFiles(x86)%\Google\Gemini" set "GEMINI_ROOT=%ProgramFiles(x86)%\Google\Gemini"
)

if not defined GEMINI_ROOT (
    echo [信息] 未找到 Gemini 安装目录，无需卸载。
    echo.
    pause
    exit /b 0
)

if "!GEMINI_ROOT:~-1!"=="\" set "GEMINI_ROOT=!GEMINI_ROOT:~0,-1!"

REM 3. 清理所有 app-* 版本目录中的补丁文件
set "REMOVED=0"
set "HAS_ERROR=0"
for /f "delims=" %%D in ('dir /b /ad "!GEMINI_ROOT!\app-*" 2^>nul') do (
    set "CUR_DIR=!GEMINI_ROOT!\%%D"
    if exist "!CUR_DIR!\version.dll" (
        del /F /Q "!CUR_DIR!\version.dll" >nul 2>&1
        if exist "!CUR_DIR!\version.dll" (
            echo [错误] 删除失败（文件仍被占用）: !CUR_DIR!\version.dll
            set "HAS_ERROR=1"
        ) else (
            echo [已删除] !CUR_DIR!\version.dll
            set "REMOVED=1"
        )
    )
    if exist "!CUR_DIR!\config.json" (
        del /F /Q "!CUR_DIR!\config.json" >nul 2>&1
        if exist "!CUR_DIR!\config.json" (
            echo [错误] 删除失败（文件仍被占用）: !CUR_DIR!\config.json
            set "HAS_ERROR=1"
        ) else (
            echo [已删除] !CUR_DIR!\config.json
            set "REMOVED=1"
        )
    )
)

echo.
if "%HAS_ERROR%"=="1" (
    echo [警告] 部分文件未能删除，请确认所有 Gemini 进程已退出后重试。
    pause
    exit /b 1
) else if "%REMOVED%"=="1" (
    echo [成功] 代理补丁已卸载完成。
) else (
    echo [信息] 未发现已安装的代理补丁文件，无需卸载。
)
echo.
pause
exit /b 0
