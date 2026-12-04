// UE4SS hook probe: a minimal, independently written UE4SS C++ mod.
// It registers the same set of empty UE4SS callbacks NBS Core registers at start-up (map load, actor end-play, console,
// engine tick and three StaticConstructObject post-callbacks), through the same UE4SS entry points and callback options (RC::Unreal::Hook::RegisterStaticConstructObjectPostCallback with FCallbackOptions). If the game still
// runs out of memory with only this mod enabled, the crash is in UE4SS's hook path under Proton, not in NBS Core.
// Declarations below mirror UE4SS f58e8f84's exported ABI (UE4SS/include/Mod/CppUserModBase.hpp); no UE4SS or NBS code is copied.
#include <windows.h>
#include <atomic>
#include <cstdio>
#include <functional>
#include <memory>
#include <string>
#include <string_view>
#include <vector>

#define RC_UE4SS_API __declspec(dllimport)

namespace RC
{
    using StringType = std::wstring;
    using StringViewType = std::wstring_view;
    namespace GUI { class GUITab; }
    namespace LuaMadeSimple { class Lua; }

    class CppUserModBase
    {
      protected:
        std::vector<std::shared_ptr<GUI::GUITab>> GUITabs{};

      public:
        StringType ModName{};
        StringType ModVersion{};
        StringType ModDescription{};
        StringType ModAuthors{};
        StringType ModIntendedSDKVersion{};

        RC_UE4SS_API CppUserModBase();
        RC_UE4SS_API virtual ~CppUserModBase();
        RC_UE4SS_API virtual auto on_update() -> void;
        RC_UE4SS_API virtual auto on_unreal_init() -> void;
        RC_UE4SS_API virtual auto on_ui_init() -> void;
        RC_UE4SS_API virtual auto on_program_start() -> void;
        RC_UE4SS_API virtual auto on_lua_start(StringViewType, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, std::vector<LuaMadeSimple::Lua*>&) -> void;
        RC_UE4SS_API virtual auto on_lua_start(LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, std::vector<LuaMadeSimple::Lua*>&) -> void;
        RC_UE4SS_API virtual auto on_lua_stop(StringViewType, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, std::vector<LuaMadeSimple::Lua*>&) -> void;
        RC_UE4SS_API virtual auto on_lua_stop(LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, std::vector<LuaMadeSimple::Lua*>&) -> void;
        RC_UE4SS_API virtual auto on_dll_load(StringViewType) -> void;
        RC_UE4SS_API virtual auto render_tab() -> void;
        RC_UE4SS_API virtual auto on_lua_start(StringViewType, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua*) -> void;
        RC_UE4SS_API virtual auto on_lua_start(LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua*) -> void;
        RC_UE4SS_API virtual auto on_lua_stop(StringViewType, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua*) -> void;
        RC_UE4SS_API virtual auto on_lua_stop(LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua&, LuaMadeSimple::Lua*) -> void;
        RC_UE4SS_API virtual auto on_cpp_mods_loaded() -> void;
    };

    namespace Unreal
    {
        class UObject;
        class UEngine;
        class AActor;
        class UPendingNetGame;
        class FString;
        class FOutputDevice;
        struct FWorldContext;
        struct FURL;
        enum EEndPlayReason : int;
        struct FStaticConstructObjectParameters;
        namespace Hook
        {
            template <typename T> class TCallbackIterationData;

            // 72 bytes (two flag bytes, then owner and hook names); built by UE4SS's exported constructors.
            struct FCallbackOptions
            {
                RC_UE4SS_API FCallbackOptions();
                RC_UE4SS_API FCallbackOptions(const FCallbackOptions&);
                RC_UE4SS_API ~FCallbackOptions();
                alignas(8) unsigned char Raw[72];
            };

            using StaticConstructObjectPost = std::function<void(TCallbackIterationData<UObject*>&, const FStaticConstructObjectParameters&)>;
            RC_UE4SS_API auto RegisterStaticConstructObjectPostCallback(StaticConstructObjectPost, FCallbackOptions) -> unsigned long long;
            using LoadMapCallback = std::function<void(TCallbackIterationData<bool>&, UEngine*, FWorldContext&, FURL, UPendingNetGame*, FString&)>;
            RC_UE4SS_API auto RegisterLoadMapPreCallback(LoadMapCallback, FCallbackOptions) -> unsigned long long;
            RC_UE4SS_API auto RegisterLoadMapPostCallback(LoadMapCallback, FCallbackOptions) -> unsigned long long;
            RC_UE4SS_API auto RegisterEndPlayPreCallback(std::function<void(TCallbackIterationData<void>&, AActor*, EEndPlayReason)>, FCallbackOptions) -> unsigned long long;
            RC_UE4SS_API auto RegisterEngineTickPreCallback(std::function<void(TCallbackIterationData<void>&, UEngine*, float, bool)>, FCallbackOptions) -> unsigned long long;
            RC_UE4SS_API auto RegisterProcessConsoleExecCallback(std::function<void(TCallbackIterationData<bool>&, UObject*, const wchar_t*, FOutputDevice&, UObject*)>, FCallbackOptions) -> unsigned long long;
            RC_UE4SS_API auto RegisterProcessConsoleExecCallback(std::function<bool(UObject*, const wchar_t*, FOutputDevice&, UObject*)>) -> void;
        }
    }
}

namespace
{
    std::atomic<unsigned long long> calls{0};

    std::wstring Folder()
    {
        wchar_t path[MAX_PATH];
        HMODULE self{};
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, reinterpret_cast<LPCWSTR>(&Folder), &self);
        GetModuleFileNameW(self, path, MAX_PATH);
        std::wstring file(path);
        return file.substr(0, file.find_last_of(L"\\/") + 1);
    }

    void Log(const char* text)
    {
        wchar_t path[MAX_PATH];
        HMODULE self{};
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, reinterpret_cast<LPCWSTR>(&Log), &self);
        GetModuleFileNameW(self, path, MAX_PATH);
        std::wstring file(path);
        file = file.substr(0, file.find_last_of(L"\\/") + 1) + L"probe.log";
        if (FILE* f = _wfopen(file.c_str(), L"a"))
        {
            SYSTEMTIME t;
            GetLocalTime(&t);
            fprintf(f, "%02d:%02d:%02d.%03d %s (callbacks so far: %llu)\n", t.wHour, t.wMinute, t.wSecond, t.wMilliseconds, text, calls.load());
            fclose(f);
        }
    }


    // Game build 26592269: UObject::ProcessConsoleExec (VTableLayout.ini slot 88) is at RVA 0xDE48D0.
    constexpr uintptr_t ConsoleExecRva = 0xDE48D0;

    struct Snapshot
    {
        unsigned char code[24]{};
        size_t pointers{}; // 8-byte values equal to the function's address in the image's data sections
        std::vector<uintptr_t> where;
    };

    Snapshot Take()
    {
        Snapshot shot;
        auto base = reinterpret_cast<unsigned char*>(GetModuleHandleW(nullptr));
        auto target = reinterpret_cast<uintptr_t>(base) + ConsoleExecRva;
        memcpy(shot.code, reinterpret_cast<void*>(target), sizeof shot.code);
        auto dos = reinterpret_cast<IMAGE_DOS_HEADER*>(base);
        auto nt = reinterpret_cast<IMAGE_NT_HEADERS64*>(base + dos->e_lfanew);
        auto section = IMAGE_FIRST_SECTION(nt);
        for (unsigned i = 0; i < nt->FileHeader.NumberOfSections; ++i, ++section)
        {
            if (section->Characteristics & IMAGE_SCN_MEM_EXECUTE) continue;
            auto start = reinterpret_cast<uintptr_t*>(base + section->VirtualAddress);
            size_t count = section->Misc.VirtualSize / 8;
            for (size_t k = 0; k < count; ++k)
            {
                if (start[k] == target)
                {
                    ++shot.pointers;
                    if (shot.where.size() < 4096) shot.where.push_back(reinterpret_cast<uintptr_t>(&start[k]) - reinterpret_cast<uintptr_t>(base));
                }
            }
        }
        return shot;
    }

    std::string Hex(const unsigned char* bytes, size_t n)
    {
        std::string out;
        char b[4];
        for (size_t i = 0; i < n; ++i) { snprintf(b, sizeof b, "%02x", bytes[i]); out += b; }
        return out;
    }

    Snapshot before;
    bool deferring = false;
    ULONGLONG registerAt = 0;
    std::string deferred;

    class ProbeMod final : public RC::CppUserModBase
    {
      public:
        ProbeMod()
        {
            ModName = L"UE4SSHookProbe";
            ModVersion = L"1.0";
            ModDescription = L"Registers one empty StaticConstructObject post-callback.";
            ModAuthors = L"probe";
            Log("constructed");
        }

        auto on_unreal_init() -> void override
        {
            Log("on_unreal_init");
            if (GetEnvironmentVariableW(L"PROBE_NO_HOOK", nullptr, 0) != 0 || GetFileAttributesW(L"Z:\\tmp\\probe-no-hook") != INVALID_FILE_ATTRIBUTES)
            {
                Log("hook skipped");
                return;
            }
            using namespace RC::Unreal::Hook;
            auto options = [] {
                FCallbackOptions o;
                o.Raw[0] = 0; // same flag bytes NBS Core passes (0x0100)
                o.Raw[1] = 1;
                return o;
            };
            auto empty = [](auto&&...) { ++calls; };
            // The same set NBS Core registers in on_unreal_init, in the same order, all doing nothing.
            // dlls/probe.txt lists the callbacks to register (one word each, repeats allowed):
            // loadmappre loadmappost sco endplay console tick. Missing file: NBS's full set.
            std::wstring dir = Folder();
            std::string words = pendingWords.empty() ? std::string("loadmappre loadmappost sco endplay sco console tick tick sco") : pendingWords;
            if (pendingWords.empty())
            if (FILE* f = _wfopen((dir + L"probe.txt").c_str(), L"r"))
            {
                char buffer[512] = {};
                words.assign(buffer, fread(buffer, 1, sizeof buffer - 1, f));
                fclose(f);
            }
            before = Take();
            Log(("console target before: code " + Hex(before.code, 24) + ", data pointers " + std::to_string(before.pointers)).c_str());
            std::string done;
            size_t at = 0;
            while (at < words.size())
            {
                size_t end = words.find_first_of(" \t\r\n", at);
                std::string w = words.substr(at, end == std::string::npos ? std::string::npos : end - at);
                at = end == std::string::npos ? words.size() : end + 1;
                if (w.empty()) continue;
                if (w.rfind("delay", 0) == 0 && !deferring)
                {
                    deferring = true;
                    registerAt = GetTickCount64() + 1000ull * strtoull(w.c_str() + 5, nullptr, 10);
                    deferred = words.substr(at);
                    done += w + " (rest deferred) ";
                    break;
                }
                if (w == "loadmappre") RegisterLoadMapPreCallback(empty, options());
                else if (w == "loadmappost") RegisterLoadMapPostCallback(empty, options());
                else if (w == "sco") RegisterStaticConstructObjectPostCallback(empty, options());
                else if (w == "endplay") RegisterEndPlayPreCallback(empty, options());
                else if (w == "console") RegisterProcessConsoleExecCallback(empty, options());
                else if (w == "consoleold")
                    RegisterProcessConsoleExecCallback(std::function<bool(RC::Unreal::UObject*, const wchar_t*, RC::Unreal::FOutputDevice&, RC::Unreal::UObject*)>(
                        [](RC::Unreal::UObject*, const wchar_t*, RC::Unreal::FOutputDevice&, RC::Unreal::UObject*) { return false; }));
                else if (w == "tick") RegisterEngineTickPreCallback(empty, options());
                else { done += "(unknown " + w + ") "; continue; }
                done += w + " ";
            }
            Log(("registered: " + done).c_str());
            Snapshot after = Take();
            std::string diff;
            for (auto at : before.where)
            {
                bool still = false;
                for (auto a2 : after.where) still |= a2 == at;
                if (!still) { char b[32]; snprintf(b, sizeof b, " 0x%llx", (unsigned long long)at); diff += b; }
            }
            Log(("console target after: code " + Hex(after.code, 24) + ", data pointers " + std::to_string(after.pointers) + "; slots changed at RVA" + (diff.empty() ? " none" : diff.substr(0, 600))).c_str());
        }

        std::string pendingWords;

        auto on_update() -> void override
        {
            if (deferring && registerAt != 0 && GetTickCount64() >= registerAt)
            {
                registerAt = 0;
                pendingWords = deferred.empty() ? std::string(" ") : deferred;
                Log("deferred registration starts");
                on_unreal_init();
            }
            static ULONGLONG next = 0;
            // Watch the console function's first bytes; log every change (a second patch on top of the first).
            static std::string last;
            auto base = reinterpret_cast<unsigned char*>(GetModuleHandleW(nullptr));
            std::string now = Hex(base + ConsoleExecRva, 24);
            if (now != last)
            {
                last = now;
                Log(("console code now " + now).c_str());
            }
            if (GetTickCount64() >= next)
            {
                next = GetTickCount64() + 5000;
                Log("alive");
            }
        }
    };
}

extern "C" __declspec(dllexport) RC::CppUserModBase* start_mod() { return new ProbeMod(); }
extern "C" __declspec(dllexport) void uninstall_mod(RC::CppUserModBase* mod) { delete mod; }
