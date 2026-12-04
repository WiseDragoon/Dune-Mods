// Declarations matching UE4SS 3.0.1-1140-gf58e8f84's exported ABI (UE4SS/include/Mod/CppUserModBase.hpp and the
// RC::Unreal::Hook exports of UE4SS.dll), written for mods that link against UE4SS.dll without its private headers.
#pragma once
#include <windows.h>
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
