// Offline proof for guarded.hpp (build.sh test): run under the game's Proton Wine, every bad read or write must
// come back false, and none may kill the process. The key case is CopyUnderTry on a no-access page, which skips the
// VirtualQuery check: it reproduces how the game died on 2026-11-28 (a fault inside the copy), now inside our own
// loop instead of the C runtime's memcpy.
#include "guarded.hpp"
#include "folders.hpp"
#include <cstdio>
#include <cstring>

static int passed = 0, failed = 0;
static void check(const char* name, bool ok)
{
    std::printf("%s %s\n", ok ? "ok  " : "FAIL", name);
    (ok ? passed : failed)++;
}

int main()
{
    SYSTEM_INFO si;
    GetSystemInfo(&si);
    const size_t page = si.dwPageSize;
    unsigned char buffer[64] = {};
    unsigned char source[16];
    for (int i = 0; i < 16; ++i) source[i] = static_cast<unsigned char>(i + 1);

    // Two pages: the first readable and writable, the second no-access.
    auto* pages = static_cast<unsigned char*>(VirtualAlloc(nullptr, page * 2, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE));
    DWORD old;
    VirtualProtect(pages + page, page, PAGE_NOACCESS, &old);
    std::memcpy(pages, source, 16);
    // A released region: unmapped (checked at once, before another allocation can reuse the address).
    void* gone = VirtualAlloc(nullptr, page, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    VirtualFree(gone, 0, MEM_RELEASE);
    check("read of a released region refused", !guarded::GuardedRead(buffer, gone, 8));
    // A read-only page.
    auto* readonly = static_cast<unsigned char*>(VirtualAlloc(nullptr, page, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE));
    readonly[0] = 0x5a;
    VirtualProtect(readonly, page, PAGE_READONLY, &old);

    check("read of address 0x50 refused", !guarded::GuardedRead(buffer, reinterpret_cast<void*>(0x50), 8));
    check("read of a no-access page refused", !guarded::GuardedRead(buffer, pages + page, 8));
    check("read running into a no-access page refused", !guarded::GuardedRead(buffer, pages + page - 4, 8));
    check("valid read works", guarded::GuardedRead(buffer, pages, 16) && std::memcmp(buffer, source, 16) == 0);
    check("write to a read-only page refused", !guarded::GuardedWrite(readonly, source, 4) && readonly[0] == 0x5a);
    check("write to address 0x50 refused", !guarded::GuardedWrite(reinterpret_cast<void*>(0x50), source, 4));
    check("valid write works", guarded::GuardedWrite(pages + 32, source, 16) && std::memcmp(pages + 32, source, 16) == 0);
    // The last line of defence, without the VirtualQuery check: the fault must be caught.
    check("faulting copy from a no-access page caught", !guarded::CopyUnderTry(buffer, pages + page, 8));
    check("faulting copy from address 0x50 caught", !guarded::CopyUnderTry(buffer, reinterpret_cast<void*>(0x50), 8));
    check("faulting copy into a read-only page caught", !guarded::CopyUnderTry(readonly, source, 4) && readonly[0] == 0x5a);

    // NativeSharedFolder's path: the dlls folder as the game reports it (Wine path or not) -> Scripts/shared beside it
    check("shared folder from a Wine path", folders::SharedFolderOf(L"Z:\\home\\u\\Dune Launcher\\Mods\\WiseCore\\dlls\\") == L"Z:/home/u/Dune Launcher/Mods/WiseCore/Scripts/shared");
    check("shared folder from a path without a trailing slash", folders::SharedFolderOf(L"C:/Mods/WiseCore/dlls") == L"C:/Mods/WiseCore/Scripts/shared");
    check("shared folder of nothing is empty", folders::SharedFolderOf(L"").empty() && folders::SharedFolderOf(L"dlls").empty() && folders::SharedFolderOf(L"/").empty());

    std::printf("guarded_test: %d passed, %d failed\n", passed, failed);
    return failed == 0 ? 0 : 1;
}
