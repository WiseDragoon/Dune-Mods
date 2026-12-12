// Guarded copies to and from game memory, shared by bridge.cpp and guarded_test.cpp (build.sh test).
//
// Why this shape: a fault inside the C runtime's memcpy escaped __except under Proton/Wine and killed the game
// (2026-11-28 19:12, NativeRead of address 0x50). The unwinder could not get from memcpy back to our frame. So:
//   1. The range is checked first with VirtualQuery: every page committed, not a guard or no-access page, and
//      readable (or writable). This turns the usual bad pointers (null plus an offset, freed memory) into a refusal
//      without any fault.
//   2. The copy is a byte loop in a function of our own (volatile, so the compiler cannot turn it into a memcpy
//      call). A fault that still happens (memory freed between the check and the copy) is then in our code, and
//      unwinds to the __except in GuardedRead/GuardedWrite.
// No C++ objects with destructors live in the __try frames (SEH rules).
#pragma once
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstddef>
#include <cstdint>

namespace guarded
{
    constexpr uintptr_t LowestAddress = 0x10000; // the first 64 KB are never mapped on Windows

    inline bool RangeAllows(const void* address, size_t n, bool write)
    {
        uintptr_t at = reinterpret_cast<uintptr_t>(address);
        if (at < LowestAddress || n == 0 || at + n < at) return false;
        const uintptr_t end = at + n;
        const DWORD readable = PAGE_READONLY | PAGE_READWRITE | PAGE_WRITECOPY | PAGE_EXECUTE_READ
            | PAGE_EXECUTE_READWRITE | PAGE_EXECUTE_WRITECOPY;
        const DWORD writable = PAGE_READWRITE | PAGE_WRITECOPY | PAGE_EXECUTE_READWRITE | PAGE_EXECUTE_WRITECOPY;
        while (at < end)
        {
            MEMORY_BASIC_INFORMATION info{};
            if (VirtualQuery(reinterpret_cast<const void*>(at), &info, sizeof(info)) == 0) return false;
            if (info.State != MEM_COMMIT || (info.Protect & (PAGE_GUARD | PAGE_NOACCESS)) != 0) return false;
            if ((info.Protect & (write ? writable : readable)) == 0) return false;
            const uintptr_t regionEnd = reinterpret_cast<uintptr_t>(info.BaseAddress) + info.RegionSize;
            if (regionEnd <= at) return false;
            at = regionEnd;
        }
        return true;
    }

    __declspec(noinline) inline void CopyBytes(volatile unsigned char* to, const volatile unsigned char* from, size_t n)
    {
        for (size_t i = 0; i < n; ++i) to[i] = from[i];
    }

    // The copy alone, under __try: the last line of defence (tested directly by guarded_test.cpp).
    inline bool CopyUnderTry(void* to, const void* from, size_t n)
    {
        __try
        {
            CopyBytes(static_cast<volatile unsigned char*>(to), static_cast<const volatile unsigned char*>(from), n);
            return true;
        }
        __except (EXCEPTION_EXECUTE_HANDLER) { return false; }
    }

    // n bytes of game memory at `from` into our buffer `to`; false (nothing read) if any of it is not readable.
    inline bool GuardedRead(void* to, const void* from, size_t n)
    {
        return RangeAllows(from, n, false) && CopyUnderTry(to, from, n);
    }

    // n bytes from our buffer `from` into game memory at `to`; false if any of it is not writable.
    inline bool GuardedWrite(void* to, const void* from, size_t n)
    {
        return RangeAllows(to, n, true) && CopyUnderTry(to, from, n);
    }
}
