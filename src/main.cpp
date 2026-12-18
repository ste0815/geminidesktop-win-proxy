// 防止 windows.h 自动包含 winsock.h (避免与 winsock2.h 冲突)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif

#include <windows.h>
#include <cwchar>
#include <string>
#include "core/Config.hpp"
#include "core/Logger.hpp"
#include "hooks/ProcessName.hpp"

namespace Hooks {
    void Install(bool enableNetworkHooks);
    void Uninstall();
}

namespace VersionProxy {
    bool Initialize();
    void Uninitialize();
}

namespace {
    static HANDLE g_hookOwnerMutex = NULL;
    static bool g_ownsHooks = false;

    static bool TryClaimProcessHookOwnership() {
        wchar_t name[64] = {};
        swprintf(name, sizeof(name) / sizeof(name[0]), L"Local\\GeminiProxy_Hooks_%lu",
                 static_cast<unsigned long>(GetCurrentProcessId()));
        HANDLE mutex = CreateMutexW(NULL, FALSE, name);
        if (mutex == NULL) {
            return true;
        }
        if (GetLastError() == ERROR_ALREADY_EXISTS) {
            CloseHandle(mutex);
            return false;
        }
        g_hookOwnerMutex = mutex;
        return true;
    }

    static void ReleaseProcessHookOwnership() {
        if (g_hookOwnerMutex != NULL) {
            CloseHandle(g_hookOwnerMutex);
            g_hookOwnerMutex = NULL;
        }
    }

    static std::string GetCurrentProcessBaseName() {
        char processPath[MAX_PATH] = {0};
        const DWORD len = GetModuleFileNameA(NULL, processPath, MAX_PATH);
        if (len == 0 || len >= MAX_PATH) return "Unknown";
        return Hooks::ExtractBaseNameFromPathLike(processPath);
    }

    static bool IsChromiumNetworkServiceProcess() {
        const wchar_t* commandLine = GetCommandLineW();
        return commandLine != nullptr &&
               std::wcsstr(commandLine, L"--utility-sub-type=network.mojom.NetworkService") != nullptr;
    }
}

BOOL WINAPI DllMain(HINSTANCE hinstDLL, DWORD fdwReason, LPVOID lpvReserved) {
    switch (fdwReason) {
    case DLL_PROCESS_ATTACH: {
        DisableThreadLibraryCalls(hinstDLL);

        // 懒加载模式：真正的系统 version.dll 在首次导出调用时加载，避免 DllMain Loader Lock
        VersionProxy::Initialize();

        const std::string processName = GetCurrentProcessBaseName();
        Core::Logger::Info("GeminiProxy DLL 已加载 (version.dll 劫持模式), 进程=" + processName);

        // 加载同目录下的 config.json；加载失败时进入 BYPASS 模式，避免影响正常启动
        const bool loaded = Core::Config::Instance().Load("config.json");
        if (!loaded) {
            Core::Logger::Error("配置加载失败：已进入 BYPASS 模式（不安装 Hooks）。请检查 config.json。");
            break;
        }

        // 同进程单实例保护：防止 version.dll 侧载与父进程远程注入重复安装 Hook
        if (!TryClaimProcessHookOwnership()) {
            Core::Logger::Warn("[单实例] 当前进程已有代理实例安装了 Hook，本副本仅保留 version.dll 转发。");
            break;
        }
        g_ownsHooks = true;

        const auto& config = Core::Config::Instance();
        const bool isNetService = Hooks::IsGeminiHostProcessName(processName) && IsChromiumNetworkServiceProcess();
        const bool bypassNetworkService = config.bypassNetworkService && isNetService;
        const bool enableNetworkHooks = !bypassNetworkService;

        Core::Logger::Info(enableNetworkHooks
            ? "当前进程 " + processName + (isNetService ? " (NetworkService)" : "") + " 使用全量模式：安装网络与子进程注入 Hook"
            : "当前进程 " + processName + " (NetworkService) 使用旁路模式：仅安装进程创建 Hook");

        Hooks::Install(enableNetworkHooks);
        break;
    }

    case DLL_PROCESS_DETACH: {
        if (lpvReserved != nullptr) {
            Core::Logger::TryInfoAtProcessDetach("进程终止，DLL 随当前进程分离");
            break;
        }

        if (g_ownsHooks) {
            Hooks::Uninstall();
            ReleaseProcessHookOwnership();
            g_ownsHooks = false;
        }
        VersionProxy::Uninitialize();
        Core::Logger::Info("DLL 被显式释放：已完成 Hooks 与版本代理清理");
        break;
    }
    }
    return TRUE;
}
