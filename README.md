# Gemini Desktop Windows Proxy (`geminidesktop-win-proxy`)

为 **Google Gemini Windows 桌面端** 打造的轻量级进程级代理补丁（**免管理员权限、免 TUN 虚拟网卡**）。

通过将 `version.dll` 与 `config.json` 放入 Gemini 应用目录，利用 Windows DLL 加载顺序自动劫持并拦截 `Gemini.exe`（含登录认证 `libcurl`）及其 Go 后端子进程 `GeminiConnector.exe` 的全部网络流量，强制转发至本地 Clash 等 SOCKS5 / HTTP 代理。

---

## 为什么需要这个补丁？

在 Windows 上使用 Clash 等常规系统代理（甚至部分 TUN 配置）时，Gemini Windows 桌面端常出现**无法登录、OAuth 认证超时或后端连接失败**，根本原因在于其内部的三段式网络架构：

1. **登录认证超时（`libcurl` 直连）**  
   Gemini 桌面端主进程加载了原生 N-API 模块 `gemini_native.node`（内部静态链接 `libcurl`）。当浏览器完成 Google 登录回调本地端口后，该模块直接通过 `WS2_32.dll` 向 `accounts.google.com` / `www.googleapis.com` 发起 Token 交换，**默认不读取 Windows 系统代理**，导致 `curl code 28 (TIMEOUT_EXCEEDED)`。
2. **后台连接器直连（`GeminiConnector.exe` Go 进程）**  
   主进程会派生 Go 编写的子进程 `GeminiConnector.exe` 连接 `robinfrontend-pa.googleapis.com:443`。Go 在 Windows 下通过异步 `ConnectEx` + `IOCP` 直连，默认同样不走系统代理。
3. **网页视图（Chromium `NetworkService`）**  
   承载 `https://gemini.google.com/app` 的网络服务进程；若未开启系统代理也需要接管，开启系统代理时则需对 `127.0.0.1` 回环代理透明旁路以防死循环。

### 本补丁的解决方案

- **零侵入侧载**：`app-<版本>\Gemini.exe` 静态导入 `VERSION.dll`，本补丁伪装 `version.dll` 并将全部 17 个系统导出函数懒加载转发至 `System32\version.dll`。
- **全链路 Winsock / IOCP 拦截**：基于 MinHook 拦截 `getaddrinfo`/`GetAddrInfoW`（FakeIP 防 DNS 污染）、`connect`/`WSAConnect`（覆盖 `libcurl`）、`ConnectEx`/`GetQueuedCompletionStatus(Ex)`（覆盖 Go 异步 IOCP）以及 SOCKS5 UDP Associate（覆盖 QUIC/UDP），同时自动旁路本机回环地址（保障 OAuth `localhost` 回调与代理端口不死循环）。
- **子进程精准注入**：拦截 `CreateProcessW/A`，自动将补丁注入到 `GeminiConnector.exe`，不暂停、不干扰 Chromium 沙箱子进程。
- **单文件零依赖**：静态编译 `/MT`，仅依赖 `KERNEL32.dll` 与 `WS2_32.dll`，无需安装 VC++ 运行库。

---

## 快速开始（开箱即用）

> 仓库中的 [`dist/`](dist/) 目录已包含编译好的 `version.dll`、`config.json` 与一键批处理脚本，下载后无需编译即可直接使用。

### 1. 修改代理端口（如需要）

打开 `dist/config.json`，确认代理类型与端口（默认对接 Clash 混合端口 `127.0.0.1:7897`）：

```json
{
  "proxy": {
    "type": "socks5",
    "host": "127.0.0.1",
    "port": 7897,
    "username": "",
    "password": ""
  }
}
```

> 支持 `socks5`（推荐，支持 TCP + UDP/QUIC）和 `http`（HTTP CONNECT）。

### 2. 一键安装

1. **彻底退出 Gemini**（如右下角系统托盘有 Gemini 图标，请右键选择退出）。
2. 双击运行 **`dist/install.bat`**。
3. 脚本会自动：
   - 检测 `Gemini.exe`、`GeminiConnector.exe`、`GeminiAppLauncher.exe`、`GeminiCrashpadHandler.exe` 是否仍在运行；
   - 通过注册表与常见路径自动定位本机 Gemini 安装目录（兼容任意用户名与自定义盘符，若未自动识别支持直接拖入目录或 `Gemini.exe`）；
   - 按版本号自动匹配最新的 `app-X.Y.Z` 目录并部署 `version.dll` 与 `config.json`。
4. 启动 Gemini 即可正常登录与使用。

> **提示**：Gemini 桌面端支持后台自动更新（如从 `app-1.28.1` 升级到 `app-1.29.x`）。更新后只需彻底退出 Gemini，重新双击一次 `install.bat` 即可自动迁移到新版本目录。

### 3. 一键卸载

彻底退出 Gemini 后，双击运行 **`dist/uninstall.bat`** 即可清理所有版本目录中的 `version.dll` 和 `config.json`，完全恢复原状。

---

## 配置说明（`config.json`）

| 字段 | 默认值 | 说明 |
| :--- | :--- | :--- |
| `log_level` | `"info"` | 日志等级：`debug` / `info` / `warn` / `error` |
| `proxy.type` | `"socks5"` | 代理协议：`socks5` 或 `http` |
| `proxy.host` | `"127.0.0.1"` | 代理服务器地址 |
| `proxy.port` | `7897` | 代理服务器端口（Clash 常见端口为 `7897` 或 `7890`） |
| `fake_ip.enabled` | `true` | 开启 FakeIP，在代理端完成域名解析，防止本地 DNS 污染 |
| `proxy_rules.allowed_ports` | `[80, 443]` | 走代理的目标端口白名单；设为空数组 `[]` 表示代理所有端口 |
| `proxy_rules.udp_mode` | `"auto"` | UDP/QUIC 策略：`auto`（SOCKS5 走 UDP Associate）/ `block` / `direct` / `proxy` |
| `bypass_network_service` | `false` | 是否旁路 Chromium `NetworkService` 进程；默认 `false`（全流量接管） |
| `child_injection` | `true` | 是否自动注入目标子进程（如 `GeminiConnector.exe`） |
| `target_processes` | `["GeminiConnector.exe"]` | 需要远程注入的子进程白名单 |

---

## 日志与排障

补丁运行日志自动生成在 Gemini 当前版本目录下的 `logs` 文件夹中，例如：

```text
%LOCALAPPDATA%\Google\Gemini\app-1.28.1\logs\proxy-YYYYMMDD.log
```

正常生效时，可在日志中看到类似记录：

```text
[信息] GeminiProxy DLL 已加载 (version.dll 劫持模式), 进程=Gemini.exe
[信息] SOCKS5: 隧道建立成功, 目标=accounts.google.com:443, BND.PORT=7897
[信息] [成功] 已注入新建子进程: target_basename=GeminiConnector.exe
[信息] ConnectEx 正重定向 robinfrontend-pa.googleapis.com:443 到代理
[信息] SOCKS5: 隧道建立成功, 目标=robinfrontend-pa.googleapis.com:443, BND.PORT=7897
```

如遇异常：
- 确认本地代理软件已启动，且 `config.json` 中的端口与协议一致；
- 可将 `log_level` 改为 `"debug"` 后重启 Gemini 查看详细连接日志。

---

## 从源码编译

### 环境要求

- Windows x64
- Visual Studio 2022（含「使用 C++ 的桌面开发」工具集与 CMake）

### 编译命令

在项目根目录执行：

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
```

编译完成后，会自动生成静态链接的 x64 `version.dll`，并将 `version.dll`、`config.json`、`install.bat`、`uninstall.bat` 打包至 `dist/` 目录。

---

## 目录结构

```text
.
├── CMakeLists.txt          # CMake 构建配置（单目标 x64 静态链接 version.dll）
├── build.ps1               # 一键编译与打包脚本
├── config.json             # 默认代理配置模板
├── install.bat             # Windows 便携一键安装脚本
├── uninstall.bat           # Windows 便携一键卸载脚本
├── install.ps1             # PowerShell 安装脚本（支持 -ForceStop）
├── uninstall.ps1           # PowerShell 卸载脚本
├── dist/                   # 开箱即用分发包（含预编译 version.dll 与批处理脚本）
├── include/                # MinHook 与 nlohmann/json 头文件（自包含，无外部依赖）
└── src/
    ├── main.cpp            # DLL 入口与 Gemini 进程控制
    ├── core/               # 配置解析、跨进程安全日志、UDP 策略
    ├── hooks/              # Winsock / IOCP / CreateProcess Hook 与进程识别
    ├── injection/          # 子进程 DLL 远程注入器
    ├── network/            # FakeIP、SOCKS5、HTTP CONNECT、UDP Associate、本地旁路
    └── proxy/              # version.dll 懒加载导出转发层
```

---

## 致谢与开源协议

- 核心网络 Hook 引擎、FakeIP、SOCKS5/HTTP CONNECT 协议栈及 `version.dll` 转发思路参考并裁剪自开源项目 [yuaotian/antigravity-proxy](https://github.com/yuaotian/antigravity-proxy)（去除了所有非 Gemini 的 IDE 专属模块、弹窗及自动联网检查）。
- API Hook 底层基于 [TsudaKageyu/minhook](https://github.com/TsudaKageyu/minhook)（BSD-2-Clause）。
- JSON 解析基于 [nlohmann/json](https://github.com/nlohmann/json)（MIT）。
- 详细许可证条款见 [LICENSE.txt](LICENSE.txt)。

> 本项目仅用于解决合法网络环境下的本地代理适配与开发调试问题，不修改 Gemini 任何客户端二进制文件，不含任何遥测、弹窗或远程联网逻辑。
