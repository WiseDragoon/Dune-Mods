// DragBuild's native bridge: a small UE4SS C++ mod that gives DragBuild's Lua a few functions Lua cannot do itself: it calls
// a UFunction UE4SS's Lua can't (SnapToGhost, DragBuild/research/feasibility.md §14). The game keeps an inventory's items in
// native data that has no reflected fields, so Lua alone cannot list them either (MODDING-NOTES, "Storage Sorter").
// This file began as the Storage Sorter's bridge. The Storage Sorter and Portals now use the same code from WiseCore
// (WiseCore/native/bridge.hpp: bridge::AllowedMods names the mods that get it); DragBuild does not require WiseCore, so it
// keeps its own DLL, whose allowlist is DragBuild alone. A change to one of the two copies belongs in the other.
//
//   NativeBridgeVersion()                       -> 4
//   NativeRead(address, length)                 -> the bytes at address (a Lua string), or nil if unreadable
//   NativeWrite(address, hex)                   -> true, or false if the memory could not be written
//   NativeCall(object, function, patches)       -> the function's parameter block after the call (a Lua string),
//                                                  or nil. The block is zero-filled, then patched, then passed to
//                                                  ProcessEvent: exactly how UE4SS's own Lua calls functions
//                                                  (LuaUObject.cpp, a zeroed buffer, no struct constructors). It is
//                                                  never constructed or destroyed by engine struct code: UE4SS's
//                                                  UStruct::InitializeStruct/DestroyStruct use stock vtable slots,
//                                                  which are other functions in this game (see ue4ss_abi.hpp).
//                                                  Memory the call's outputs own (array data, text) is left alone:
//                                                  the bytes stay readable, and it leaks. patches: hex records,
//                                                  each 8 hex digits offset, 8 hex digits length, then the bytes,
//                                                  copied into the block before the call (plain values only:
//                                                  object pointers, ids, numbers). A record whose length is
//                                                  ffffffff is a pointer into the block: 8 more hex digits give a
//                                                  target offset, and the block's address plus that offset is
//                                                  written at the record's offset (some outputs hold a pointer to
//                                                  themselves, which the game's own callers set before the call).
//   NativeName(comparisonIndex, number)         -> an FName as text
//   NativeSize(object, kind)                    -> kind 0: a UStruct's size; kind 1: a UFunction's parameter size
//   NativeRealloc(address, size)                -> the game's allocator (FMemory::Realloc): the block at address (0: a
//                                                  new one) grown or shrunk to size bytes, its content kept; the new
//                                                  address, or nil. For an engine container's own data only (a TSet
//                                                  the game reallocates and frees itself later: the Storage Sorter's
//                                                  crafting counts). Added without a version change: Lua checks that
//                                                  it exists.
//
// Every touch of game memory or game code runs under structured exception handling: a bad address or a failing call
// returns nil (or false) to Lua instead of crashing the game at once. A fault inside game code can still leave the
// game broken (a lock held, half-done work), so after the first fault NativeCall refuses every call until the game
// restarts; reads and names keep working.
// Functions are registered only into the Lua states of the mods named in AllowedMods, before their main.lua runs.
// Logs go to <mod>/dlls/bridge.log.
#include "ue4ss_abi.hpp"
#include "guarded.hpp"
#include <malloc.h>
#include <cstdio>
#include <cstring>

using RC::LuaMadeSimple::Lua;
using namespace RC::Unreal;

namespace
{
    constexpr int Version = 4; // 2: zero-filled calls, no calls after a fault; 3: pointers into the block;
                               // 4: reads/writes checked with VirtualQuery and copied by our own loop (guarded.hpp)
    bool Faulted = false;      // set by the first faulting NativeCall; game thread only
    constexpr int64_t MaxRead = 1 << 20;
#ifndef BRIDGE_ALLOWED_MODS
#define BRIDGE_ALLOWED_MODS L"DragBuild"
#endif
#ifndef BRIDGE_MOD_NAME
#define BRIDGE_MOD_NAME L"DragBuild"
#endif
#ifndef BRIDGE_MOD_DESCRIPTION
#define BRIDGE_MOD_DESCRIPTION L"Native helper for Drag Build: calls a game function its Lua cannot."
#endif
    const wchar_t* AllowedMods[] = { BRIDGE_ALLOWED_MODS };

    std::wstring Folder()
    {
        wchar_t path[MAX_PATH];
        HMODULE self{};
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                           reinterpret_cast<LPCWSTR>(&Folder), &self);
        GetModuleFileNameW(self, path, MAX_PATH);
        std::wstring file(path);
        return file.substr(0, file.find_last_of(L"\\/") + 1);
    }

    void Log(const std::string& text)
    {
        if (FILE* f = _wfopen((Folder() + L"bridge.log").c_str(), L"a"))
        {
            SYSTEMTIME t;
            GetLocalTime(&t);
            fprintf(f, "%02d:%02d:%02d %s\n", t.wHour, t.wMinute, t.wSecond, text.c_str());
            fclose(f);
        }
    }

    std::string Utf8(const std::wstring& text)
    {
        if (text.empty()) return {};
        int n = WideCharToMultiByte(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0, nullptr, nullptr);
        std::string out(n, '\0');
        WideCharToMultiByte(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), out.data(), n, nullptr, nullptr);
        return out;
    }

    int HexDigit(char c)
    {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return c - 'a' + 10;
        if (c >= 'A' && c <= 'F') return c - 'A' + 10;
        return -1;
    }

    // Hex text to bytes; false on an odd length or a non-hex character.
    bool FromHex(std::string_view hex, std::string& out)
    {
        if (hex.size() % 2) return false;
        out.resize(hex.size() / 2);
        for (size_t i = 0; i < out.size(); ++i)
        {
            int hi = HexDigit(hex[2 * i]), lo = HexDigit(hex[2 * i + 1]);
            if (hi < 0 || lo < 0) return false;
            out[i] = static_cast<char>(hi * 16 + lo);
        }
        return true;
    }

    // ---- guarded primitives: no C++ objects with destructors in these frames (SEH rules) ----------------------------
    bool GuardedParmsSize(UFunction* function, int* size)
    {
        __try { *size = function->GetParmsSize(); return true; }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    bool GuardedStructureSize(UStruct* type, int* size)
    {
        __try { *size = type->GetStructureSize(); return true; }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    bool GuardedProcessEvent(UObject* object, UFunction* function, void* block)
    {
        __try { object->ProcessEvent(function, block); return true; }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    bool GuardedRealloc(void* original, size_t size, void** result)
    {
        __try { *result = FMemory::Realloc(original, size, 0); return true; } // 0: the allocator's default alignment
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    bool GuardedNameText(const FName* name, std::wstring* text);

    // FName::ToString returns a std::wstring, which may not live in an SEH frame: built in a helper.
    void NameText(const FName* name, std::wstring* text) { *text = name->ToString(); }
    bool GuardedNameText(const FName* name, std::wstring* text)
    {
        __try { NameText(name, text); return true; }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    // ---- the Lua functions -------------------------------------------------------------------------------------------
    int L_Version(const Lua& lua)
    {
        lua.set_integer(Version);
        return 1;
    }

    int L_Read(const Lua& lua)
    {
        int64_t address = lua.is_integer() ? lua.get_integer() : 0;
        int64_t length = lua.is_integer() ? lua.get_integer() : 0;
        if (address == 0 || length <= 0 || length > MaxRead) { lua.set_nil(); return 1; }
        std::string bytes(static_cast<size_t>(length), '\0');
        if (!guarded::GuardedRead(bytes.data(), reinterpret_cast<const void*>(address), bytes.size())) { lua.set_nil(); return 1; }
        lua.set_string(bytes.data(), bytes.size());
        return 1;
    }

    int L_Write(const Lua& lua)
    {
        int64_t address = lua.is_integer() ? lua.get_integer() : 0;
        std::string bytes;
        bool ok = address != 0 && lua.is_string() && FromHex(lua.get_string(), bytes) && !bytes.empty()
            && guarded::GuardedWrite(reinterpret_cast<void*>(address), bytes.data(), bytes.size());
        lua.set_bool(ok);
        return 1;
    }

    int L_Realloc(const Lua& lua)
    {
        int64_t address = lua.is_integer() ? lua.get_integer() : 0;
        int64_t size = lua.is_integer() ? lua.get_integer() : 0;
        void* result = nullptr;
        if (size <= 0 || size > MaxRead || (address != 0 && address < 0x10000)
            || !GuardedRealloc(reinterpret_cast<void*>(address), static_cast<size_t>(size), &result) || !result)
        {
            Log("NativeRealloc: failed (" + std::to_string(size) + " bytes)");
            lua.set_nil();
            return 1;
        }
        lua.set_integer(reinterpret_cast<int64_t>(result));
        return 1;
    }

    int L_Call(const Lua& lua)
    {
        int64_t objectAddress = lua.is_integer() ? lua.get_integer() : 0;
        int64_t functionAddress = lua.is_integer() ? lua.get_integer() : 0;
        std::string patches;
        if (lua.is_string() && !FromHex(lua.get_string(), patches)) { lua.set_nil(); return 1; }
        if (Faulted)
        {
            Log("NativeCall: refused, an earlier call faulted (restart the game)");
            lua.set_nil();
            return 1;
        }
        auto* object = reinterpret_cast<UObject*>(objectAddress);
        auto* function = reinterpret_cast<UFunction*>(functionAddress);
        int size = 0;
        if (!object || !function || !GuardedParmsSize(function, &size) || size < 0 || size > 65536) { lua.set_nil(); return 1; }
        // Zero-filled like UE4SS's own calls; the extra room only absorbs a write past a misjudged size.
        size_t room = static_cast<size_t>(size) + 64;
        auto* block = static_cast<unsigned char*>(_aligned_malloc(room, 16));
        if (!block) { lua.set_nil(); return 1; }
        memset(block, 0, room);
        // patches: [u32 offset][u32 length][bytes], big-endian hex digits as written by Lua's string.format("%08x")
        size_t at = 0;
        bool good = true;
        while (good && at + 8 <= patches.size())
        {
            auto u32 = [&](size_t p) {
                return (static_cast<uint32_t>(static_cast<unsigned char>(patches[p])) << 24)
                    | (static_cast<uint32_t>(static_cast<unsigned char>(patches[p + 1])) << 16)
                    | (static_cast<uint32_t>(static_cast<unsigned char>(patches[p + 2])) << 8)
                    | static_cast<uint32_t>(static_cast<unsigned char>(patches[p + 3]));
            };
            uint32_t offset = u32(at), length = u32(at + 4);
            at += 8;
            if (length == 0xFFFFFFFFu) // a pointer into the block
            {
                if (at + 4 > patches.size()) { good = false; break; }
                uint32_t target = u32(at);
                at += 4;
                if (static_cast<size_t>(offset) + 8 > static_cast<size_t>(size) || target >= static_cast<uint32_t>(size)) { good = false; break; }
                unsigned char* pointer = block + target;
                memcpy(block + offset, &pointer, 8);
                continue;
            }
            if (at + length > patches.size() || static_cast<size_t>(offset) + length > static_cast<size_t>(size)) { good = false; break; }
            memcpy(block + offset, patches.data() + at, length);
            at += length;
        }
        if (!good || at != patches.size())
        {
            _aligned_free(block);
            lua.set_nil();
            return 1;
        }
        if (!GuardedProcessEvent(object, function, block))
        {
            Faulted = true;
            Log("NativeCall: the call faulted; native calls are off until the game restarts");
            lua.set_nil(); // the block is left allocated: game code may still point into it
            return 1;
        }
        lua.set_string(reinterpret_cast<char*>(block), static_cast<size_t>(size));
        _aligned_free(block);
        return 1;
    }

    int L_Name(const Lua& lua)
    {
        FName name;
        name.ComparisonIndex = static_cast<uint32_t>(lua.is_integer() ? lua.get_integer() : 0);
        name.Number = static_cast<uint32_t>(lua.is_integer() ? lua.get_integer() : 0);
        std::wstring text;
        if (!GuardedNameText(&name, &text)) { lua.set_nil(); return 1; }
        std::string utf8 = Utf8(text);
        lua.set_string(utf8.data(), utf8.size());
        return 1;
    }

    int L_Size(const Lua& lua)
    {
        int64_t address = lua.is_integer() ? lua.get_integer() : 0;
        int64_t kind = lua.is_integer() ? lua.get_integer() : 0;
        int size = 0;
        bool ok = address != 0 && (kind == 1 ? GuardedParmsSize(reinterpret_cast<UFunction*>(address), &size)
                                             : GuardedStructureSize(reinterpret_cast<UStruct*>(address), &size));
        if (ok) lua.set_integer(size); else lua.set_nil();
        return 1;
    }

    bool Allowed(RC::StringViewType name)
    {
        for (const wchar_t* m : AllowedMods)
            if (name == m) return true;
        return false;
    }

    void Register(Lua& lua)
    {
        lua.register_function("NativeBridgeVersion", &L_Version);
        lua.register_function("NativeRead", &L_Read);
        lua.register_function("NativeWrite", &L_Write);
        lua.register_function("NativeCall", &L_Call);
        lua.register_function("NativeName", &L_Name);
        lua.register_function("NativeSize", &L_Size);
        lua.register_function("NativeRealloc", &L_Realloc);
    }

    class DragBuildBridge final : public RC::CppUserModBase
    {
      public:
        DragBuildBridge()
        {
            ModName = BRIDGE_MOD_NAME;
            ModVersion = L"1";
            ModDescription = BRIDGE_MOD_DESCRIPTION;
            ModAuthors = L"Dune Launcher (Linux)";
            if (FILE* f = _wfopen((Folder() + L"bridge.log").c_str(), L"w")) fclose(f); // one launch per log
            Log("loaded");
        }

        // UE4SS calls both forms for every Lua mod that starts, before its main.lua; registering twice is harmless.
        auto on_lua_start(RC::StringViewType mod, Lua& lua, Lua& main, Lua&, Lua* hook) -> void override
        {
            if (!Allowed(mod)) return;
            Register(lua);
            Register(main);
            if (hook) Register(*hook);
            Log("functions registered for " + Utf8(std::wstring(mod)));
        }

        auto on_lua_start(RC::StringViewType mod, Lua& lua, Lua& main, Lua&, std::vector<Lua*>& hooks) -> void override
        {
            if (!Allowed(mod)) return;
            Register(lua);
            Register(main);
            for (Lua* hook : hooks)
                if (hook) Register(*hook);
        }
    };
}

extern "C" __declspec(dllexport) RC::CppUserModBase* start_mod() { return new DragBuildBridge(); }
extern "C" __declspec(dllexport) void uninstall_mod(RC::CppUserModBase* mod) { delete mod; }
