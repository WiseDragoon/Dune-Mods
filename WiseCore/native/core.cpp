// WiseCore native core: adds rows to the game's data tables, so mods can add buildable pieces without NBS Core.
// Open source (MIT), part of https://github.com/WiseDragoon/Dune-Mods. Clean room: written from the game's
// reflection, its exe (WiseCore/research/exe-functions.md) and Unreal Engine 5.2's public source. No NBS code.
//
// Also carries the native helper for Lua mods (bridge.hpp: NativeRead, NativeWrite, NativeCall...), for the mods in bridge::AllowedMods.
//
// Lua functions, registered into the Lua states of the mods in AllowedMods before their main.lua runs:
//   WC_Version()                                     -> the API version (integer)
//   WC_FindRow(table, nameIndex, nameNumber)         -> the row's address, or nil
//   WC_RowCount(table)                               -> the number of rows, or nil
//   WC_AddRow(table, nameIndex, nameNumber, sourceRow, donorTable)
//                                                    -> true, or false and a reason
//       Copies the row at sourceRow (a row of a table with the same row struct) into `table` under the new name, with
//       the engine's own UDataTable::AddRow (the struct's copy: arrays, strings, maps are deep-copied). The function
//       is taken from slot 106 of `donorTable`'s vtable, a *plain* DataTable: a CompositeDataTable's own slot 106 does
//       nothing. Existing rows are never touched, so pointers the game keeps to them stay valid (a composite rebuild
//       would free and reallocate them all). Refuses a name that already exists.
//   WC_ImportJSON(table, json)                       -> the importer's problem lines (a string, may be empty), or nil
//       UDataTable::CreateTableFromJSONString (vtable slot 107): EMPTIES `table`, then fills it from the JSON. Only
//       for tables of our own, never for the game's (and never a composite: its EmptyTable clears ParentTables).
//   WC_Root(object)                                  -> true: never garbage collected (run-time textures)
//   WC_SetSoftObject(fieldAddress, object)           -> true: a soft object reference (an icon field) now names
//       `object`, which must sit directly in a package (/Engine/Transient.Texture2D_N). Never assign objects to soft
//       properties from UE4SS Lua: that crashed the game (2026-12-01).
//
// Tables are passed as object addresses (obj:GetAddress()); names as FName comparison index and number (Lua:
// FName(text, EFindName.FNAME_Add):GetComparisonIndex(), number 0: row names must not end in _<digits>).
//
// Safety: every read of game memory is checked (guarded.hpp); a table's layout is checked before use (its vtable
// slot 98 must be GetRowMap, `lea rax,[rcx+30h]; ret`, so RowMap is at +0x30); every call into the game runs under
// SEH, and after the first fault no further call is made until the game restarts. Logs: WiseCore/dlls/core.log.
#include "ue4ss_abi.hpp"
#include "guarded.hpp"
#include "bridge.hpp"
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

using RC::LuaMadeSimple::Lua;

namespace
{
    constexpr int Version = 2; // 2: WC_Root, WC_SetSoftObject
    const wchar_t* AllowedMods[] = { L"WiseCore", L"DevBridge" };
    bool Faulted = false; // set by the first faulting call into the game; game thread only

    // UDataTable layout and vtable slots in this engine build (exe-functions.md, proven by disassembly)
    constexpr size_t RowMapOffset = 0x30;     // TMap<FName, uint8*> RowMap
    constexpr size_t RowStructOffset = 0x28;  // UScriptStruct* RowStruct (reflected @40)
    constexpr int SlotGetRowMap = 98;
    constexpr int SlotAddRow = 106;           // AddRow(FName, const FTableRowBase&)
    constexpr int SlotCreateFromJSON = 107;   // TArray<FString> CreateTableFromJSONString(const FString&)
    const unsigned char GetRowMapCode[] = { 0x48, 0x8D, 0x41, 0x30, 0xC3 }; // lea rax,[rcx+30h]; ret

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
        if (FILE* f = _wfopen((Folder() + L"core.log").c_str(), L"a"))
        {
            SYSTEMTIME t;
            GetLocalTime(&t);
            fprintf(f, "%02d:%02d:%02d %s\n", t.wHour, t.wMinute, t.wSecond, text.c_str());
            fclose(f);
        }
    }

    template <typename T> bool Read(uintptr_t address, T* out)
    {
        return guarded::GuardedRead(out, reinterpret_cast<const void*>(address), sizeof(T));
    }

    // The function in `object`'s vtable slot, after checking the vtable is a DataTable's (slot 98 is GetRowMap).
    bool TableSlot(uintptr_t object, int slot, uintptr_t* function)
    {
        uintptr_t vtable = 0, getRowMap = 0;
        unsigned char code[sizeof(GetRowMapCode)];
        if (!object || !Read(object, &vtable) || !Read(vtable + 8 * SlotGetRowMap, &getRowMap)) return false;
        if (!guarded::GuardedRead(code, reinterpret_cast<const void*>(getRowMap), sizeof(code))) return false;
        if (memcmp(code, GetRowMapCode, sizeof(code)) != 0) return false;
        return Read(vtable + 8 * slot, function) && *function != 0;
    }

    bool IsTable(uintptr_t object)
    {
        uintptr_t unused = 0;
        return TableSlot(object, SlotGetRowMap, &unused);
    }

    // RowMap is a TSet of 24-byte elements { FName key (8); uint8* row (8); hash links (8) } in a TSparseArray:
    // data @+0, Num @+8, allocation flags (TBitArray, 4 inline words @+0x10, secondary pointer @+0x20, NumBits @+0x28,
    // MaxBits @+0x2C), FirstFreeIndex @+0x30, NumFreeIndices @+0x34 (all relative to RowMap).
    struct Rows
    {
        uintptr_t data = 0;
        int32_t num = 0, numFree = 0;
        std::vector<uint32_t> bits;
    };

    bool ReadRows(uintptr_t table, Rows* rows)
    {
        const uintptr_t map = table + RowMapOffset;
        int32_t maxBits = 0;
        uintptr_t secondary = 0;
        if (!Read(map, &rows->data) || !Read(map + 8, &rows->num) || !Read(map + 0x2C, &maxBits)
            || !Read(map + 0x20, &secondary) || !Read(map + 0x34, &rows->numFree))
            return false;
        if (rows->num < 0 || rows->num > 1000000 || maxBits < 0 || rows->numFree < 0 || rows->numFree > rows->num) return false;
        const size_t words = (static_cast<size_t>(rows->num) + 31) / 32;
        rows->bits.assign(words, 0);
        if (words == 0) return true;
        // inline storage holds 4 words (128 bits); beyond that the bits live in the secondary allocation
        const uintptr_t from = maxBits > 128 ? secondary : map + 0x10;
        if (maxBits <= 128 && words > 4) return false;
        return guarded::GuardedRead(rows->bits.data(), reinterpret_cast<const void*>(from), words * 4);
    }

    // Finds a row by name: its address, or 0.
    uintptr_t FindRow(uintptr_t table, uint32_t nameIndex, uint32_t nameNumber)
    {
        Rows rows;
        if (!IsTable(table) || !ReadRows(table, &rows)) return 0;
        for (int32_t i = 0; i < rows.num; ++i)
        {
            if (((rows.bits[i / 32] >> (i % 32)) & 1u) == 0) continue; // a free slot
            uint32_t key[2] = {};
            uintptr_t row = 0;
            const uintptr_t element = rows.data + static_cast<uintptr_t>(i) * 24;
            if (!Read(element, &key) || !Read(element + 8, &row)) return 0;
            if (key[0] == nameIndex && key[1] == nameNumber) return row;
        }
        return 0;
    }

    // ---- calls into the game: no C++ objects with destructors in these frames (SEH rules) ---------------------------
    using AddRowFn = void (*)(void* table, uint64_t name, const void* row);
    bool GuardedAddRow(uintptr_t fn, uintptr_t table, uint64_t name, uintptr_t row)
    {
        __try { reinterpret_cast<AddRowFn>(fn)(reinterpret_cast<void*>(table), name, reinterpret_cast<const void*>(row)); return true; }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    struct FString { wchar_t* data; int32_t num; int32_t max; };
    struct FStringArray { FString* data; int32_t num; int32_t max; };
    using ImportFn = FStringArray* (*)(void* table, FStringArray* problems, const FString* json);
    bool GuardedImport(uintptr_t fn, uintptr_t table, FStringArray* problems, const FString* json)
    {
        __try { reinterpret_cast<ImportFn>(fn)(reinterpret_cast<void*>(table), problems, json); return true; }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    std::string Utf8(const wchar_t* text, int n)
    {
        if (!text || n <= 0) return {};
        int size = WideCharToMultiByte(CP_UTF8, 0, text, n, nullptr, 0, nullptr, nullptr);
        std::string out(size, '\0');
        WideCharToMultiByte(CP_UTF8, 0, text, n, out.data(), size, nullptr, nullptr);
        return out;
    }

    // false and a reason, to Lua: returns the number of results
    int Refused(const Lua& lua, const char* why)
    {
        lua.set_bool(false);
        lua.set_string(why, strlen(why));
        Log(std::string("refused: ") + why);
        return 2;
    }

    // ---- the Lua functions -------------------------------------------------------------------------------------------
    int L_Version(const Lua& lua)
    {
        lua.set_integer(Version);
        return 1;
    }

    int L_FindRow(const Lua& lua)
    {
        uintptr_t table = lua.is_integer() ? static_cast<uintptr_t>(lua.get_integer()) : 0;
        uint32_t index = lua.is_integer() ? static_cast<uint32_t>(lua.get_integer()) : 0;
        uint32_t number = lua.is_integer() ? static_cast<uint32_t>(lua.get_integer()) : 0;
        uintptr_t row = FindRow(table, index, number);
        if (row) lua.set_integer(static_cast<int64_t>(row)); else lua.set_nil();
        return 1;
    }

    int L_RowCount(const Lua& lua)
    {
        uintptr_t table = lua.is_integer() ? static_cast<uintptr_t>(lua.get_integer()) : 0;
        Rows rows;
        if (IsTable(table) && ReadRows(table, &rows)) lua.set_integer(rows.num - rows.numFree); else lua.set_nil();
        return 1;
    }

    int L_AddRow(const Lua& lua)
    {
        uintptr_t table = lua.is_integer() ? static_cast<uintptr_t>(lua.get_integer()) : 0;
        uint32_t index = lua.is_integer() ? static_cast<uint32_t>(lua.get_integer()) : 0;
        uint32_t number = lua.is_integer() ? static_cast<uint32_t>(lua.get_integer()) : 0;
        uintptr_t source = lua.is_integer() ? static_cast<uintptr_t>(lua.get_integer()) : 0;
        uintptr_t donor = lua.is_integer() ? static_cast<uintptr_t>(lua.get_integer()) : 0;
        if (Faulted) return Refused(lua, "an earlier call faulted; restart the game");
        if (!index || !source) return Refused(lua, "no name or no source row");
        if (!IsTable(table)) return Refused(lua, "not a data table (layout check failed)");
        uintptr_t addRow = 0;
        if (!TableSlot(donor, SlotAddRow, &addRow)) return Refused(lua, "donor is not a data table");
        uintptr_t tableStruct = 0, donorStruct = 0;
        if (!Read(table + RowStructOffset, &tableStruct) || !Read(donor + RowStructOffset, &donorStruct) || !tableStruct)
            return Refused(lua, "cannot read the row structs");
        if (FindRow(table, index, number)) return Refused(lua, "a row with that name exists");
        char probe;
        if (!guarded::GuardedRead(&probe, reinterpret_cast<const void*>(source), 1)) return Refused(lua, "source row unreadable");
        const uint64_t name = static_cast<uint64_t>(index) | (static_cast<uint64_t>(number) << 32);
        if (!GuardedAddRow(addRow, table, name, source))
        {
            Faulted = true;
            Log("AddRow faulted; native calls are off until the game restarts");
            return Refused(lua, "the engine call faulted");
        }
        if (!FindRow(table, index, number)) return Refused(lua, "the engine call returned but the row is missing");
        Log("row added (name index " + std::to_string(index) + ")");
        lua.set_bool(true);
        return 1;
    }

    int L_ImportJSON(const Lua& lua)
    {
        uintptr_t table = lua.is_integer() ? static_cast<uintptr_t>(lua.get_integer()) : 0;
        std::string json = lua.is_string() ? std::string(lua.get_string()) : std::string();
        uintptr_t import = 0;
        if (Faulted || json.empty() || !TableSlot(table, SlotCreateFromJSON, &import)) { lua.set_nil(); return 1; }
        int n = MultiByteToWideChar(CP_UTF8, 0, json.data(), static_cast<int>(json.size()), nullptr, 0);
        std::vector<wchar_t> wide(static_cast<size_t>(n) + 1, L'\0');
        MultiByteToWideChar(CP_UTF8, 0, json.data(), static_cast<int>(json.size()), wide.data(), n);
        FString text{ wide.data(), n + 1, n + 1 }; // Num counts the terminating zero; read-only for the importer
        FStringArray problems{};                   // filled by the engine; its memory is the engine's (left alone)
        if (!GuardedImport(import, table, &problems, &text))
        {
            Faulted = true;
            Log("CreateTableFromJSONString faulted; native calls are off until the game restarts");
            lua.set_nil();
            return 1;
        }
        std::string out;
        for (int32_t i = 0; i < problems.num && i < 200; ++i)
        {
            FString s{};
            if (!Read(reinterpret_cast<uintptr_t>(problems.data + i), &s) || s.num <= 0 || s.num > 4096) continue;
            std::vector<wchar_t> chars(static_cast<size_t>(s.num), L'\0');
            if (!guarded::GuardedRead(chars.data(), s.data, chars.size() * sizeof(wchar_t))) continue;
            out += Utf8(chars.data(), s.num - 1) + "\n";
        }
        Log("JSON imported (" + std::to_string(problems.num) + " problem lines)");
        lua.set_string(out.data(), out.size());
        return 1;
    }

    bool GuardedSetRootSet(uintptr_t object)
    {
        __try { reinterpret_cast<RC::Unreal::UObject*>(object)->SetRootSet(); return true; }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    // UObject layout (UE5): vtable +0, ObjectFlags +8, InternalIndex +0xC, ClassPrivate +0x10, NamePrivate +0x18
    // (FName: index, number), OuterPrivate +0x20.
    bool LooksLikeObject(uintptr_t object)
    {
        uintptr_t vtable = 0, cls = 0;
        return object && Read(object, &vtable) && vtable && Read(object + 0x10, &cls) && cls;
    }

    // WC_Root(object) -> true: the object is never garbage collected (until the game exits).
    int L_Root(const Lua& lua)
    {
        uintptr_t object = lua.is_integer() ? static_cast<uintptr_t>(lua.get_integer()) : 0;
        if (Faulted) return Refused(lua, "an earlier call faulted; restart the game");
        if (!LooksLikeObject(object)) return Refused(lua, "not an object");
        if (!GuardedSetRootSet(object))
        {
            Faulted = true;
            Log("SetRootSet faulted; native calls are off until the game restarts");
            return Refused(lua, "the call faulted");
        }
        Log("object rooted");
        lua.set_bool(true);
        return 1;
    }

    // WC_SetSoftObject(fieldAddress, object) -> true: points a soft object reference (FSoftObjectPtr, 48 bytes) at an
    // object that lives in a top-level package (a run-time texture: /Engine/Transient.Texture2D_N). Written by hand,
    // not through UE4SS (assigning an object to a soft property from UE4SS Lua crashed the game, 2026-12-01):
    //   +0  FWeakObjectPtr   { index 0, serial 0 } (empty: the engine resolves the path on first use)
    //   +8  TagAtLastTest    -1 (never equal to the engine's tag, so the first Get() resolves the path)
    //   +16 FSoftObjectPath  { FTopLevelAssetPath { PackageName FName, AssetName FName }, SubPathString FString }
    // The old SubPathString's memory (if any) is left alone; game rows have none.
    int L_SetSoftObject(const Lua& lua)
    {
        uintptr_t field = lua.is_integer() ? static_cast<uintptr_t>(lua.get_integer()) : 0;
        uintptr_t object = lua.is_integer() ? static_cast<uintptr_t>(lua.get_integer()) : 0;
        if (!LooksLikeObject(object)) return Refused(lua, "not an object");
        uintptr_t outer = 0, outerOuter = 0;
        uint32_t assetName[2] = {}, packageName[2] = {};
        if (!Read(object + 0x18, &assetName) || !Read(object + 0x20, &outer) || !LooksLikeObject(outer)
            || !Read(outer + 0x18, &packageName) || !Read(outer + 0x20, &outerOuter))
            return Refused(lua, "cannot read the object's name and package");
        if (outerOuter != 0) return Refused(lua, "the object is not directly in a package");
        struct { int32_t s[2]; int32_t subLen[2]; } check{};
        if (!Read(field + 32, &check)) return Refused(lua, "field unreadable");
        if (check.subLen[0] < 0 || check.subLen[1] < check.subLen[0]) return Refused(lua, "field does not look like a soft reference");
        unsigned char value[48] = {};
        const int32_t tag = -1;
        memcpy(value + 8, &tag, 4);
        memcpy(value + 16, packageName, 8);
        memcpy(value + 24, assetName, 8);
        if (!guarded::GuardedWrite(reinterpret_cast<void*>(field), value, sizeof(value))) return Refused(lua, "field not writable");
        Log("soft reference set");
        lua.set_bool(true);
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
        lua.register_function("WC_Version", &L_Version);
        lua.register_function("WC_FindRow", &L_FindRow);
        lua.register_function("WC_RowCount", &L_RowCount);
        lua.register_function("WC_AddRow", &L_AddRow);
        lua.register_function("WC_ImportJSON", &L_ImportJSON);
        lua.register_function("WC_Root", &L_Root);
        lua.register_function("WC_SetSoftObject", &L_SetSoftObject);
    }

    class WiseCoreMod final : public RC::CppUserModBase
    {
      public:
        WiseCoreMod()
        {
            ModName = L"WiseCore";
            ModVersion = L"0.2.2";
            ModDescription = L"WiseCore: data-table rows for buildable pieces (open source, no NBS code).";
            ModAuthors = L"WiseDragoon";
            if (FILE* f = _wfopen((Folder() + L"core.log").c_str(), L"w")) fclose(f); // one launch per log
            Log("loaded (API " + std::to_string(Version) + ")");
        }

        // UE4SS calls both forms for every Lua mod that starts, before its main.lua; registering twice is harmless.
        auto on_lua_start(RC::StringViewType mod, Lua& lua, Lua& main, Lua&, Lua* hook) -> void override
        {
            if (Allowed(mod))
            {
                Register(lua);
                Register(main);
                if (hook) Register(*hook);
                Log("functions registered for " + Utf8(mod.data(), static_cast<int>(mod.size())));
            }
            if (bridge::Allowed(mod))
            {
                bridge::Register(lua);
                bridge::Register(main);
                if (hook) bridge::Register(*hook);
                bridge::Log("native helper registered for " + Utf8(mod.data(), static_cast<int>(mod.size())));
            }
        }

        auto on_lua_start(RC::StringViewType mod, Lua& lua, Lua& main, Lua&, std::vector<Lua*>& hooks) -> void override
        {
            if (Allowed(mod))
            {
                Register(lua);
                Register(main);
                for (Lua* hook : hooks)
                    if (hook) Register(*hook);
            }
            if (bridge::Allowed(mod))
            {
                bridge::Register(lua);
                bridge::Register(main);
                for (Lua* hook : hooks)
                    if (hook) bridge::Register(*hook);
            }
        }
    };
}

extern "C" __declspec(dllexport) RC::CppUserModBase* start_mod() { return new WiseCoreMod(); }
extern "C" __declspec(dllexport) void uninstall_mod(RC::CppUserModBase* mod) { delete mod; }
