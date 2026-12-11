// Declarations matching UE4SS 3.0.1-1140-gf58e8f84's exported ABI, for a mod that links against UE4SS.dll without
// its private headers (UE4SS's UEPseudo submodule is private). Only what the bridge uses:
// - CppUserModBase: copied from ConsoleHookDeferral/src/ue4ss_abi.hpp (virtuals in UE4SS order).
// - LuaMadeSimple::Lua: the public, MIT LuaMadeSimple API (deps/first/LuaMadeSimple in RE-UE4SS), exported from
//   UE4SS.dll. Its get_* functions read the value at force_index and remove it, so successive calls read arguments in
//   order; get_string stops at the first zero byte (binary data travels as hex).
// - RC::Unreal: UE4SS's own wrappers over engine objects (exported members, no data members declared here).
// Every name below was checked against UE4SS.dll's export table (build/UE4SS.def).
#pragma once
#include <windows.h>
#include <cstdint>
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

    namespace LuaMadeSimple
    {
        class Lua
        {
          public:
            using LuaFunction = int (*)(const Lua&);
            RC_UE4SS_API auto register_function(const std::string& name, const LuaFunction&) const -> void;
            RC_UE4SS_API auto is_integer(int32_t force_index = 1) const -> bool;
            RC_UE4SS_API auto get_integer(int32_t force_index = 1) const -> int64_t;
            RC_UE4SS_API auto is_string(int32_t force_index = 1) const -> bool;
            RC_UE4SS_API auto get_string(int32_t force_index = 1) const -> std::string_view;
            RC_UE4SS_API auto is_nil(int32_t force_index = 1) const -> bool;
            RC_UE4SS_API auto get_stack_size() const -> int32_t; // arguments still unread (get_* remove them)
            RC_UE4SS_API auto set_string(const char* str, size_t len) const -> void;
            RC_UE4SS_API auto set_integer(int64_t number) const -> void;
            RC_UE4SS_API auto set_bool(bool value) const -> void;
            RC_UE4SS_API auto set_nil() const -> void;
        };
    }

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

        using Lua = LuaMadeSimple::Lua;
        RC_UE4SS_API CppUserModBase();
        RC_UE4SS_API virtual ~CppUserModBase();
        RC_UE4SS_API virtual auto on_update() -> void;
        RC_UE4SS_API virtual auto on_unreal_init() -> void;
        RC_UE4SS_API virtual auto on_ui_init() -> void;
        RC_UE4SS_API virtual auto on_program_start() -> void;
        RC_UE4SS_API virtual auto on_lua_start(StringViewType, Lua&, Lua&, Lua&, std::vector<Lua*>&) -> void;
        RC_UE4SS_API virtual auto on_lua_start(Lua&, Lua&, Lua&, std::vector<Lua*>&) -> void;
        RC_UE4SS_API virtual auto on_lua_stop(StringViewType, Lua&, Lua&, Lua&, std::vector<Lua*>&) -> void;
        RC_UE4SS_API virtual auto on_lua_stop(Lua&, Lua&, Lua&, std::vector<Lua*>&) -> void;
        RC_UE4SS_API virtual auto on_dll_load(StringViewType) -> void;
        RC_UE4SS_API virtual auto render_tab() -> void;
        RC_UE4SS_API virtual auto on_lua_start(StringViewType, Lua&, Lua&, Lua&, Lua*) -> void;
        RC_UE4SS_API virtual auto on_lua_start(Lua&, Lua&, Lua&, Lua*) -> void;
        RC_UE4SS_API virtual auto on_lua_stop(StringViewType, Lua&, Lua&, Lua&, Lua*) -> void;
        RC_UE4SS_API virtual auto on_lua_stop(Lua&, Lua&, Lua&, Lua*) -> void;
        RC_UE4SS_API virtual auto on_cpp_mods_loaded() -> void;
    };

    namespace Unreal
    {
        class UFunction;

        class UObject
        {
          public:
            // Calls the game's UObject::ProcessEvent (UE4SS resolves it at start-up).
            RC_UE4SS_API auto ProcessEvent(UFunction* function, void* params) -> void;
            // The object's RootSet flag in GUObjectArray (non-virtual; UE4SS knows the item layout): a rooted object is
            // never garbage collected (WiseCore keeps its run-time textures alive this way).
            RC_UE4SS_API auto SetRootSet() -> void;
            RC_UE4SS_API auto ClearRootSet() -> void;
        };

        // The game's own allocator (UE4SS finds GMalloc at start-up: "Found GMalloc" in UE4SS.log; FMemory forwards to it).
        // What the engine's containers use: memory from here can be handed to them, and they may free or grow it later.
        struct FMemory
        {
            RC_UE4SS_API static void* Realloc(void* Original, size_t Count, uint32_t Alignment); // ?Realloc@FMemory@Unreal@RC@@SAPEAXPEAX_KI@Z
        };

        // Only member reads here. NEVER declare UStruct/UField virtual wrappers (InitializeStruct, DestroyStruct...):
        // this game's VTableLayout.ini lists 89 UObject slots (more than stock) and nothing for UField or UStruct,
        // so UE4SS calls those through stock slots, which are other functions in this game. A call to
        // InitializeStruct corrupted a UFunction and crashed the game on 2026-11-28 (MODDING-NOTES).
        class UStruct : public UObject
        {
          public:
            RC_UE4SS_API auto GetStructureSize() const -> int32_t;
        };

        class UFunction : public UStruct
        {
          public:
            RC_UE4SS_API auto GetParmsSize() -> uint16_t&;
        };

        // The engine's FName: a name-table index and a number (UE5, 8 bytes; room is left for a display index).
        class FName
        {
          public:
            RC_UE4SS_API auto ToString() const -> const std::wstring;
            uint32_t ComparisonIndex{};
            uint32_t Number{};
            uint32_t Spare[2]{};
        };
    }
}
