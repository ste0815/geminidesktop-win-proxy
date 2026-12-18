@echo off
setlocal EnableDelayedExpansion
chcp 65001 >nul

title Gemini Windows 代理补丁安装工具

set "SCRIPT_DIR=%~dp0"
set "SRC_DLL=%SCRIPT_DIR%version.dll"
set "SRC_CFG=%SCRIPT_DIR%config.json"

echo ================================================
echo      Gemini Windows 代理补丁 一键安装工具
echo ================================================
echo.

REM 1. 检查同目录下必需文件
if not exist "%SRC_DLL%" (
    echo [错误] 当前目录下未找到 version.dll
    echo 请确保 install.bat、version.dll、config.json 位于同一个文件夹中。
    echo 当前目录: %SCRIPT_DIR%
    echo.
    pause
    exit /b 1
)

if not exist "%SRC_CFG%" (
    echo [错误] 当前目录下未找到 config.json
    echo 请确保 install.bat、version.dll、config.json 位于同一个文件夹中。
    echo 当前目录: %SCRIPT_DIR%
    echo.
    pause
    exit /b 1
)

REM 2. 检查 Gemini 及后台守护进程是否正在运行
set "IS_RUNNING=0"
tasklist /FI "IMAGENAME eq Gemini.exe" 2>nul | find /I "Gemini.exe" >nul && set "IS_RUNNING=1"
tasklist /FI "IMAGENAME eq GeminiConnector.exe" 2>nul | find /I "GeminiConnector.exe" >nul && set "IS_RUNNING=1"
tasklist /FI "IMAGENAME eq GeminiAppLauncher.exe" 2>nul | find /I "GeminiAppLauncher.exe" >nul && set "IS_RUNNING=1"
tasklist /FI "IMAGENAME eq GeminiCrashpadHandler.exe" 2>nul | find /I "GeminiCrashpadHandler.exe" >nul && set "IS_RUNNING=1"

if "%IS_RUNNING%"=="1" (
    echo [提示] 检测到 Gemini（或后台托盘/守护进程）仍在运行中！
    echo.
    echo 请先彻底关闭 Gemini：
    echo   1. 右键点击右下角系统托盘里的 Gemini 图标，选择「退出」；
    echo   2. 若仍提示运行中，可在任务管理器结束 Gemini 相关进程。
    echo 关闭后再重新双击运行本脚本。
    echo.
    pause
    exit /b 1
)

REM 3. 自动探测 Gemini 安装根目录（支持任意用户名与自定义安装路径）
set "GEMINI_ROOT="

REM 3.1 优先从注册表读取真实安装路径（支持任意盘符和用户名）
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

REM 3.2 依次检查当前用户和系统常见安装路径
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

REM 3.3 若仍未自动找到，支持手动拖入目录或 Gemini.exe
if defined GEMINI_ROOT goto :FOUND_ROOT

echo [提示] 未能自动检测到 Gemini 安装目录。
echo 请将 Gemini 安装目录（或桌面/安装目录里的 Gemini.exe）拖入本窗口，然后按回车：
set "USER_INPUT="
set /p "USER_INPUT=> "
if not defined USER_INPUT (
    echo [取消] 未输入路径，安装已退出。
    echo.
    pause
    exit /b 1
)
for %%I in ("!USER_INPUT!") do set "USER_CLEAN=%%~I"
if /I "!USER_CLEAN:~-10!"=="Gemini.exe" (
    for %%F in ("!USER_CLEAN!") do set "GEMINI_ROOT=%%~dpF"
) else (
    set "GEMINI_ROOT=!USER_CLEAN!"
)

:FOUND_ROOT

REM 去除路径末尾多余的反斜杠
if "!GEMINI_ROOT:~-1!"=="\" set "GEMINI_ROOT=!GEMINI_ROOT:~0,-1!"

if not exist "!GEMINI_ROOT!" (
    echo [错误] 找不到目录: !GEMINI_ROOT!
    echo 请确认本机已安装 Google Gemini Windows 桌面版。
    echo.
    pause
    exit /b 1
)

REM 4. 定位最新版本目录 app-X.Y.Z（也兼容用户直接拖入 app-X.Y.Z 目录本身）
set "TARGET_DIR="
set "BEST_VER=000000000000000"
for /f "delims=" %%D in ('dir /b /ad "!GEMINI_ROOT!\app-*" 2^>nul') do (
    set "V1=0"
    set "V2=0"
    set "V3=0"
    for /f "tokens=2,3,4 delims=-." %%a in ("%%D") do (
        if not "%%a"=="" set "V1=%%a"
        if not "%%b"=="" set "V2=%%b"
        if not "%%c"=="" set "V3=%%c"
    )
    set "P1=00000!V1!"
    set "P2=00000!V2!"
    set "P3=00000!V3!"
    set "CUR_VER=!P1:~-5!!P2:~-5!!P3:~-5!"
    if not defined TARGET_DIR (
        set "BEST_VER=!CUR_VER!"
        set "TARGET_DIR=!GEMINI_ROOT!\%%D"
    ) else if "!CUR_VER!" GTR "!BEST_VER!" (
        set "BEST_VER=!CUR_VER!"
        set "TARGET_DIR=!GEMINI_ROOT!\%%D"
    )
)

REM 若目录下没有 app-*，但直接包含 Electron 主程序和 resources\app.asar，说明用户直接指向了版本目录
if not defined TARGET_DIR (
    if exist "!GEMINI_ROOT!\Gemini.exe" if exist "!GEMINI_ROOT!\resources\app.asar" (
        set "TARGET_DIR=!GEMINI_ROOT!"
    )
)

if not defined TARGET_DIR (
    echo [错误] 未在以下目录中找到 Gemini 版本文件夹（app-*）:
    echo        !GEMINI_ROOT!
    echo.
    pause
    exit /b 1
)

if not exist "!TARGET_DIR!\Gemini.exe" (
    echo [错误] 目录中未找到 Gemini.exe:
    echo        !TARGET_DIR!
    echo.
    pause
    exit /b 1
)

REM 5. 复制补丁文件到目标目录
echo [信息] 自动定位到 Gemini 安装目录:
echo        !TARGET_DIR!
echo.

copy /Y "%SRC_DLL%" "!TARGET_DIR!\version.dll" >nul
if errorlevel 1 (
    echo [错误] 复制 version.dll 失败！请确认 Gemini 已完全退出且无安全软件拦截。
    echo.
    pause
    exit /b 1
)

copy /Y "%SRC_CFG%" "!TARGET_DIR!\config.json" >nul
if errorlevel 1 (
    echo [错误] 复制 config.json 失败！
    echo.
    pause
    exit /b 1
)

echo [成功] 代理补丁已安装完成！
echo.
echo   - 目标目录 : !TARGET_DIR!
echo   - 日志目录 : !TARGET_DIR!\logs
echo   - 代理配置 : 默认 socks5 127.0.0.1:7897（如需改端口，修改同目录 config.json 后重跑本脚本）
echo.
echo 现在可以正常启动 Gemini 了。
echo （提示：若以后 Gemini 自动更新版本，重新双击一次本脚本即可。）
echo.
pause
exit /b 0
