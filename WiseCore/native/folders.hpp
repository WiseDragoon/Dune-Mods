// Where WiseCore's shared Lua files are, for NativeSharedFolder (bridge.hpp). Pure text work, so guarded_test.cpp can check it under Wine.
#pragma once
#include <string>

namespace folders
{
    // WiseCore's dlls folder (as GetModuleFileName gives it, "...\WiseCore\dlls\") -> the folder of the Lua files beside it, with forward
    // slashes and no trailing slash: ".../WiseCore/Scripts/shared". Empty when the folder has no parent.
    inline std::wstring SharedFolderOf(std::wstring dlls)
    {
        for (wchar_t& c : dlls)
            if (c == L'\\') c = L'/';
        while (!dlls.empty() && dlls.back() == L'/') dlls.pop_back();
        size_t cut = dlls.find_last_of(L'/');
        if (cut == std::wstring::npos || cut == 0) return {};
        return dlls.substr(0, cut) + L"/Scripts/shared";
    }
}
