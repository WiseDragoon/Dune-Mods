// The native helper for Lua mods (NativeRead, NativeWrite, NativeCall, NativeName, NativeSize, NativeRealloc, NativeBridgeVersion), carried by
// WiseCore so that every mod that needs it uses this one copy. Written in the Storage Sorter and proven live there; DragBuild, which does not
// require WiseCore, builds its own copy (DragBuild/native/bridge.cpp: a change to one belongs in the other). Lua cannot read an inventory's items (the game keeps them in native data without reflected fields) or
// call a function with a raw parameter block; these do, under structured exception handling (a bad address or a failing call answers nil to Lua
// instead of crashing the game; after the first faulting NativeCall every call is refused until the game restarts).
//   NativeBridgeVersion()                       -> 4
//   NativeRead(address, length)                 -> the bytes at address (a Lua string), or nil if unreadable
//   NativeWrite(address, hex)                   -> true, or false if the memory could not be written
//   NativeCall(object, function, patches)       -> the function's parameter block after the call (a Lua string), or nil. The block is
//                                                  zero-filled, then patched, then passed to ProcessEvent, as UE4SS's own Lua calls functions.
//                                                  patches: hex records, each 8 hex digits offset, 8 hex digits length, then the bytes (plain
//                                                  values only); a record whose length is ffffffff is a pointer into the block (8 more hex
//                                                  digits give a target offset): some outputs hold a pointer to themselves.
//   NativeName(comparisonIndex, number)         -> an FName as text
//   NativeSize(object, kind)                    -> kind 0: a UStruct's size; kind 1: a UFunction's parameter size
//   NativeRealloc(address, size)                -> the game's allocator (FMemory::Realloc), for an engine container's own data only
//   NativeSharedFolder()                        -> the folder of the Lua files WiseCore carries for the mods (WiseCore/Scripts/shared, forward
//                                                  slashes, no trailing slash), so a mod can dofile them instead of shipping copies; nil if unknown.
//                                                  Not a bridge change: NativeBridgeVersion stays 4, the mods' copies of native.lua check for that.
// Functions are registered into the Lua states of every mod but DragBuild (bridge::Allowed), before their main.lua runs. Log: WiseCore/dlls/bridge.log.
// Scripts/native.lua (shared/native.lua in the repository) is the Lua side that calls these by parameter name.
#pragma once
#include "ue4ss_abi.hpp"
#include "guarded.hpp"
#include "folders.hpp"
#include <malloc.h>
#include <cstdio>
#include <cstring>
#include <string>
#include <string_view>

using RC::LuaMadeSimple::Lua;

namespace bridge
{
    using namespace RC::Unreal;
    constexpr int Version = 4; // 2: zero-filled calls, no calls after a fault; 3: pointers into the block;
                               // 4: reads/writes checked with VirtualQuery and copied by our own loop (guarded.hpp)
    bool Faulted = false;      // set by the first faulting NativeCall; game thread only
    constexpr int64_t MaxRead = 1 << 20;
    // Every mod's Lua gets the helper but DragBuild's: one DLL serves any number of mods (each mod's Lua state gets its own registration), and
    // a mod that needs it no longer has to be added to a list (the user's decision, 2026-12-13). DragBuild carries its own copy of the bridge
    // and does not require WiseCore, so two registrations would meet in its Lua state. The Storage Sorter has no DLL of its own any more
    // (2026-12-12): it and DevBridge get the helper from here.
    const wchar_t* ExcludedMods[] = { L"DragBuild" };

    inline std::wstring Folder()
    {
        wchar_t path[MAX_PATH];
        HMODULE self{};
        GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                           reinterpret_cast<LPCWSTR>(&Folder), &self);
        GetModuleFileNameW(self, path, MAX_PATH);
        std::wstring file(path);
        return file.substr(0, file.find_last_of(L"\\/") + 1);
    }

    inline void Log(const std::string& text)
    {
        if (FILE* f = _wfopen((Folder() + L"bridge.log").c_str(), L"a"))
        {
            SYSTEMTIME t;
            GetLocalTime(&t);
            fprintf(f, "%02d:%02d:%02d %s\n", t.wHour, t.wMinute, t.wSecond, text.c_str());
            fclose(f);
        }
    }

    inline std::string Utf8(const std::wstring& text)
    {
        if (text.empty()) return {};
        int n = WideCharToMultiByte(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0, nullptr, nullptr);
        std::string out(n, '\0');
        WideCharToMultiByte(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), out.data(), n, nullptr, nullptr);
        return out;
    }

    inline int HexDigit(char c)
    {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return c - 'a' + 10;
        if (c >= 'A' && c <= 'F') return c - 'A' + 10;
        return -1;
    }

    // Hex text to bytes; false on an odd length or a non-hex character.
    inline bool FromHex(std::string_view hex, std::string& out)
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
    inline bool GuardedParmsSize(UFunction* function, int* size)
    {
        __try { *size = function->GetParmsSize(); return true; }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    inline bool GuardedStructureSize(UStruct* type, int* size)
    {
        __try { *size = type->GetStructureSize(); return true; }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    inline bool GuardedProcessEvent(UObject* object, UFunction* function, void* block)
    {
        __try { object->ProcessEvent(function, block); return true; }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    inline bool GuardedRealloc(void* original, size_t size, void** result)
    {
        __try { *result = FMemory::Realloc(original, size, 0); return true; } // 0: the allocator's default alignment
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    inline bool GuardedNameText(const FName* name, std::wstring* text);

    // FName::ToString returns a std::wstring, which may not live in an SEH frame: built in a helper.
    inline void NameText(const FName* name, std::wstring* text) { *text = name->ToString(); }
    inline bool GuardedNameText(const FName* name, std::wstring* text)
    {
        __try { NameText(name, text); return true; }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    // ---- the Lua functions -------------------------------------------------------------------------------------------
    inline int L_Version(const Lua& lua)
    {
        lua.set_integer(Version);
        return 1;
    }

    inline int L_SharedFolder(const Lua& lua)
    {
        std::string folder = Utf8(folders::SharedFolderOf(Folder()));
        if (folder.empty()) lua.set_nil();
        else lua.set_string(folder.c_str(), folder.size());
        return 1;
    }

    inline int L_Read(const Lua& lua)
    {
        int64_t address = lua.is_integer() ? lua.get_integer() : 0;
        int64_t length = lua.is_integer() ? lua.get_integer() : 0;
        if (address == 0 || length <= 0 || length > MaxRead) { lua.set_nil(); return 1; }
        std::string bytes(static_cast<size_t>(length), '\0');
        if (!guarded::GuardedRead(bytes.data(), reinterpret_cast<const void*>(address), bytes.size())) { lua.set_nil(); return 1; }
        lua.set_string(bytes.data(), bytes.size());
        return 1;
    }

    inline int L_Write(const Lua& lua)
    {
        int64_t address = lua.is_integer() ? lua.get_integer() : 0;
        std::string bytes;
        bool ok = address != 0 && lua.is_string() && FromHex(lua.get_string(), bytes) && !bytes.empty()
            && guarded::GuardedWrite(reinterpret_cast<void*>(address), bytes.data(), bytes.size());
        lua.set_bool(ok);
        return 1;
    }

    inline int L_Realloc(const Lua& lua)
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

    inline int L_Call(const Lua& lua)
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

    inline int L_Name(const Lua& lua)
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

    inline int L_Size(const Lua& lua)
    {
        int64_t address = lua.is_integer() ? lua.get_integer() : 0;
        int64_t kind = lua.is_integer() ? lua.get_integer() : 0;
        int size = 0;
        bool ok = address != 0 && (kind == 1 ? GuardedParmsSize(reinterpret_cast<UFunction*>(address), &size)
                                             : GuardedStructureSize(reinterpret_cast<UStruct*>(address), &size));
        if (ok) lua.set_integer(size); else lua.set_nil();
        return 1;
    }


    inline bool Allowed(RC::StringViewType name)
    {
        for (const wchar_t* m : ExcludedMods)
            if (name == m) return false;
        return true;
    }

    inline void Register(Lua& lua)
    {
        lua.register_function("NativeBridgeVersion", &L_Version);
        lua.register_function("NativeRead", &L_Read);
        lua.register_function("NativeWrite", &L_Write);
        lua.register_function("NativeCall", &L_Call);
        lua.register_function("NativeName", &L_Name);
        lua.register_function("NativeSize", &L_Size);
        lua.register_function("NativeRealloc", &L_Realloc);
        lua.register_function("NativeSharedFolder", &L_SharedFolder);
    }
}
