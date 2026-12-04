// UE4SS Console Hook Deferral: an independently written UE4SS C++ mod for Linux / Proton.
//
// Problem: when a C++ mod calls RC::Unreal::Hook::RegisterProcessConsoleExecCallback (the FCallbackOptions overload)
// from on_unreal_init, UE4SS (3.0.1-1140-gf58e8f84, WPS Dune Launcher 2.1.3 runtime) inline-patches the game's
// UObject::ProcessConsoleExec while Dune: Awakening is still starting, and under Proton the game runs out of memory
// ~30 ms later. Registering the same callback once UE4SS's event loop runs is harmless.
//
// Fix: while this mod loads (before any mod's on_unreal_init), patch that UE4SS export to jump here. Registrations made
// by mods (callers outside UE4SS.dll) are queued; UE4SS's own calls pass straight through. Two seconds after UE4SS's
// event loop starts calling on_update, the export is restored and the queued callbacks are registered for real, in order.
// Nothing outside UE4SS.dll is changed.
#include "ue4ss_abi.hpp"
#include <intrin.h>
#include <cstdio>
#include <cstring>
#include <mutex>

using namespace RC::Unreal;
using ConsoleCallback = std::function<void(Hook::TCallbackIterationData<bool>&, UObject*, const wchar_t*, FOutputDevice&, UObject*)>;
using RegisterFn = unsigned long long (*)(ConsoleCallback, Hook::FCallbackOptions);

namespace
{
    constexpr const char* ExportName =
        "?RegisterProcessConsoleExecCallback@Hook@Unreal@RC@@YA_KV?$function@$$A6AXAEAV?$TCallbackIterationData@_N@Hook@Unreal@RC@@"
        "PEAVUObject@34@PEB_WAEAVFOutputDevice@34@1@Z@std@@UFCallbackOptions@123@@Z";
    constexpr size_t PatchSize = 12; // mov rax, imm64; jmp rax

    std::recursive_mutex lock;
    HMODULE ue4ss{};
    unsigned char* target{};
    unsigned char original[PatchSize]{};
    bool patched = false;
    bool released = false;
    ULONGLONG releaseAt = 0;
    unsigned long long nextFakeId = 0xDEF0000000000001ull;

    struct Pending
    {
        ConsoleCallback callback;
        std::unique_ptr<Hook::FCallbackOptions> options;
        HMODULE caller;
    };
    std::vector<Pending> pending;

    std::wstring Folder()
    {
        wchar_t path[MAX_PATH];
        HMODULE self{};
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, reinterpret_cast<LPCWSTR>(&Folder), &self);
        GetModuleFileNameW(self, path, MAX_PATH);
        std::wstring file(path);
        return file.substr(0, file.find_last_of(L"\\/") + 1);
    }

    void Log(const std::string& text)
    {
        if (FILE* f = _wfopen((Folder() + L"defer.log").c_str(), L"a"))
        {
            SYSTEMTIME t;
            GetLocalTime(&t);
            fprintf(f, "%02d:%02d:%02d.%03d %s\n", t.wHour, t.wMinute, t.wSecond, t.wMilliseconds, text.c_str());
            fclose(f);
        }
    }

    std::string ModuleName(HMODULE module)
    {
        char path[MAX_PATH] = "?";
        if (module) GetModuleFileNameA(module, path, MAX_PATH);
        std::string full(path);
        auto slash = full.find_last_of("\\/");
        auto parent = full.find_last_of("\\/", slash == std::string::npos ? 0 : slash - 1);
        // Mods are all dlls\main.dll: report "<ModFolder>\dlls\main.dll".
        auto grand = parent == std::string::npos ? std::string::npos : full.find_last_of("\\/", parent - 1);
        return grand == std::string::npos ? full : full.substr(grand + 1);
    }

    bool Write(const unsigned char* bytes)
    {
        DWORD old{};
        if (!VirtualProtect(target, PatchSize, PAGE_EXECUTE_READWRITE, &old)) return false;
        memcpy(target, bytes, PatchSize);
        VirtualProtect(target, PatchSize, old, &old);
        FlushInstructionCache(GetCurrentProcess(), target, PatchSize);
        return true;
    }

    unsigned long long Replacement(ConsoleCallback callback, Hook::FCallbackOptions options);

    bool Patch()
    {
        unsigned char jump[PatchSize] = {0x48, 0xB8, 0, 0, 0, 0, 0, 0, 0, 0, 0xFF, 0xE0};
        auto address = reinterpret_cast<unsigned long long>(&Replacement);
        memcpy(jump + 2, &address, 8);
        return patched = Write(jump);
    }

    void Unpatch()
    {
        if (patched) Write(original);
        patched = false;
    }

    // Calls UE4SS's own function with the export restored for the duration of the call.
    unsigned long long CallOriginal(ConsoleCallback callback, const Hook::FCallbackOptions& options)
    {
        bool repatch = patched;
        Unpatch();
        auto id = reinterpret_cast<RegisterFn>(target)(std::move(callback), options);
        if (repatch) Patch();
        return id;
    }

    unsigned long long Replacement(ConsoleCallback callback, Hook::FCallbackOptions options)
    {
        std::lock_guard guard(lock);
        HMODULE caller{};
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                           reinterpret_cast<LPCWSTR>(_ReturnAddress()), &caller);
        if (released || caller == ue4ss)
        {
            return CallOriginal(std::move(callback), options);
        }
        pending.push_back({std::move(callback), std::make_unique<Hook::FCallbackOptions>(options), caller});
        Log("deferred a console-command callback from " + ModuleName(caller));
        return nextFakeId++;
    }

    void Release()
    {
        std::lock_guard guard(lock);
        released = true;
        Unpatch();
        Log("event loop running: restoring UE4SS's function and registering " + std::to_string(pending.size()) + " deferred callback(s)");
        for (auto& item : pending)
        {
            auto id = reinterpret_cast<RegisterFn>(target)(std::move(item.callback), *item.options);
            char text[64];
            snprintf(text, sizeof text, " -> id 0x%llx", id);
            Log("registered for " + ModuleName(item.caller) + text);
        }
        pending.clear();
    }

    class ConsoleHookDeferral final : public RC::CppUserModBase
    {
      public:
        ConsoleHookDeferral()
        {
            ModName = L"ConsoleHookDeferral";
            ModVersion = L"1.0";
            ModDescription = L"Defers mods' UE4SS console-command hooks until the game has started (Proton crash workaround).";
            ModAuthors = L"Dune Launcher (Linux)";
            ue4ss = GetModuleHandleW(L"UE4SS.dll");
            target = ue4ss ? reinterpret_cast<unsigned char*>(GetProcAddress(ue4ss, ExportName)) : nullptr;
            if (!target)
            {
                Log("UE4SS export not found: nothing changed (different UE4SS version?)");
                return;
            }
            memcpy(original, target, PatchSize);
            Log(Patch() ? "watching mods' console-command registrations until the event loop runs" : "could not patch UE4SS: nothing changed");
        }

        ~ConsoleHookDeferral() override
        {
            std::lock_guard guard(lock);
            Unpatch();
        }

        auto on_update() -> void override
        {
            if (released || !target) return;
            if (releaseAt == 0)
            {
                releaseAt = GetTickCount64() + 2000;
                return;
            }
            if (GetTickCount64() >= releaseAt) Release();
        }
    };
}

extern "C" __declspec(dllexport) RC::CppUserModBase* start_mod() { return new ConsoleHookDeferral(); }
extern "C" __declspec(dllexport) void uninstall_mod(RC::CppUserModBase* mod) { delete mod; }
