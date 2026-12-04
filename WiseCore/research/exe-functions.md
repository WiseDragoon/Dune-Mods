# DataTable / CompositeDataTable functions in DuneSandbox-Win64-Shipping.exe

This is static analysis of the exe only. Nothing was executed.

- Build: 26983797. SHA-256: `d3433793a53359d0adb2f4402f1ae7f6633abe1253dfaef57516bac2e84c6d27`.
- Preferred base: 0x140000000.
- RVAs are relative to the image base. Runtime address = module base + RVA. File VA = 0x140000000 + RVA.
- Tools are in `WiseCore/research/re/`:
  - `relib.py`: PE, .pdata, string, xref and disassembly helpers (capstone, pefile, numpy).
  - `anchors.py`: re-resolves every function below from anchors, asserts that each anchor is unique, and prints byte patterns.
  - `probe_strings.py "<utf16 text>"`: finds the functions that reference a string.
  - `callers.py RVA`: finds direct call/jmp sites and vtable references.
  - `disasm.py RVA[:count]`
  - `vt.py vtA vtB lo hi`: compares two vtables.

  After a game patch, run `python3 anchors.py`. It takes about 12 s.

Evidence labels:
- **[proven]**: read directly from the disassembly.
- **[inferred]**: function names or meanings that come from matching the code to UE 5.2 source structure.

## Summary table

| What | RVA | Anchor |
|---|---|---|
| `UDataTable::CreateTableFromJSONString(const FString&)` | **0x7170cf0** | UDataTable vtable **slot 107** (shared by the composite). It is also the only direct caller of ReadTable. |
| `FDataTableImporterJSON::ReadTable()` | 0x7183250 | The only function that LEAs u"No RowStruct specified." (also u"Input data is empty."). |
| `FDataTableImporterJSON::ReadRow(...)` | 0x7180590 | The only LEA of u"Row '%d' missing key field '%s'." |
| `UDataTable::OnPostDataImported(TArray<FString>&)` | 0x7179e50 | Called by 0x7170cf0 right after ReadTable. |
| `UCompositeDataTable::OnParentTablesUpdated(EPropertyChangeType::Type)` | **0x7145460** | The only direct caller of UpdateCachedRowMap. It contains `lea rax,[rip-0x1c1]`, which points to itself (the delegate bind). Composite slot 31 calls it with `edx=1`. |
| `UCompositeDataTable::UpdateCachedRowMap(bool)` | **0x7153f00** | The only LEA of u"ParentsIncludesOtherRowStructError". |
| UDataTable vtable / UCompositeDataTable vtable | 0x900f700 / 0xa947898 | `*(void**)obj`. Both have 108 slots (0..107). |
| `UDataTable::EmptyTable` (slot 104) | 0x7172020 | DataTable slot 104. It is also the `jmp` target at the end of composite slot 104. |
| `UCompositeDataTable::EmptyTable` (slot 104) | 0x71359a0 | Composite slot 104. |
| `UDataTable::AddRowInternal(FName, uint8*)` (slot 99) | 0x716c700 | Slot 99 (not overridden by the composite). |
| `UDataTable::RemoveRowInternal(FName)` (slot 100) | 0x718c560 | Slot 100. |
| `UDataTable::RemoveRow(FName)` (slot 105) | 0x718c4c0 | DataTable slot 105. |
| `UDataTable::AddRow(FName, const FTableRowBase&)` (slot 106) | 0x716c5f0 | DataTable slot 106. |
| Composite slots 105/106 | 0xdd0490 | Shared `ret 0` empty function (a folded "do nothing" override). |
| `UCompositeDataTable::PostLoad` (slot 25) | 0x7146570 | Composite slot 25. |
| `UCompositeDataTable::Serialize(FArchive&)` (slot 31) / `Serialize(FStructuredArchive::FRecord)` (slot 30) | 0x714d6f0 / 0x714d7a0 | Composite slots 31 and 30. |
| `UCompositeDataTable::GetPreloadDependencies` (slot 46) | 0x713c140 | Composite slot 46. |
| FScopedDataTableChange constructor / destructor | 0x7169850 / 0x716a6a0 | Global `CRITICAL_SECTION` @0xc40afb0 plus a per-table counter map @0xbe033f0. |
| `UDataTable::HandleDataTableChanged`-like (broadcast) | 0x7175400 | Called by the scope destructor when the count reaches 0. |
| `RowMap` offset in UDataTable | **0x30** | Slots 98, 101 and 102 are all `lea rax,[rcx+0x30]; ret` (the GetRowMap variants). |

## A. JSON import

### `UDataTable::CreateTableFromJSONString`, RVA 0x7170cf0

How it was found:
- u"Failed to parse the JSON data. Error: %s" (@0xa94aff0) has 2 LEA xrefs:
  - 0x7183337 in 0x7183250: the DataTable importer.
  - 0x71429fd in 0x71427a0: a different function referenced from 4 other vtables (0xa944f80, 0xa945318, 0xa94b4f8, 0xa94beb0). It is very probably the CurveTable JSON importer. **Do not use it.**
- 0x7183250 also holds the only LEAs of u"Input data is empty.", u"No RowStruct specified." and u"Row '%d' is not a valid JSON object.". It is `FDataTableImporterJSON::ReadTable`.
- ReadTable has exactly one direct caller: 0x7170cf0.
- 0x7170cf0 is stored in the vtables at 0x900f700 (UDataTable) and 0xa947898 (UCompositeDataTable), both at **slot 107** (byte offset 0x358). It is also stored at the same slot of two more vtables, 0x9010c18 and 0xa884980. These are other UDataTable subclasses that were not identified. **[proven]**
- The only other direct caller, 0x230e820, calls it non-virtually. It appears to be Funcom code (it touches "tabledata"/"formulas" strings). This is not relevant to the mod.

```
7170cf0  mov [rsp+10h],rbx / mov [rsp+18h],rsi / push rdi / sub rsp,40h
7170cff  mov rdi,rcx                         ; this (UDataTable*)
7170d02  mov [rsp+50h],rcx
7170d07  lea rcx,[0xc40afb0] ; call [EnterCriticalSection]   -- FScopedDataTableChange ctor (inlined)
7170d1f  lea rcx,[0xbe033f0] ; hash(this) ; call 7167f20 ; inc dword [rax]   -- ChangeCount.FindOrAdd(this)++
7170d66  call [LeaveCriticalSection]
7170d6c  xor eax,eax ; mov [rsi],rax ; mov [rsi+8],rax      ; *ret = TArray<FString>{} (rsi = rdx)
7170d6e  mov [rsp+20h],rdi ; mov [rsp+28h],rbx ; mov [rsp+30h],rsi  ; importer {DataTable*, &InString(r8), &Problems}
7170d89  call 7183250                        ; FDataTableImporterJSON::ReadTable (bool result ignored)
7170d8e  mov rdx,rsi ; mov rcx,rdi ; call 7179e50   ; OnPostDataImported(Problems)
7170d99  lea rcx,[rsp+50h] ; call 716a6a0    ; ~FScopedDataTableChange -> broadcast if count hits 0
7170da8  mov rax,rsi ; ret                   ; returns pointer to the hidden return buffer
```

Calling convention (MSVC x64, member function returning a class by value) **[proven]**:

```cpp
// rcx = this, rdx = hidden return buffer (16 bytes; zeroed by the callee), r8 = const FString*
using CreateTableFromJSONString_t = TArray<FString>* (__fastcall*)(UDataTable* self,
                                                                 TArray<FString>* outProblems,
                                                                 const FString* json);
```

- `FString` = `{TCHAR* Data; int32 Num; int32 Max}`. `Num` includes the terminating zero.
- The returned `TArray<FString>` is allocated with the engine allocator (FMemory). Free it with the engine's FMemory, or use UE4SS's `TArray`/`FString`, which free through FMemory.

What ReadTable (0x7183250) does, in order **[proven]**:
1. `if (JSON.Num <= 1)`: adds the problem "Input data is empty." and returns false. The table is untouched.
2. `if (this->RowStruct (+0x28) == null)`: adds "No RowStruct specified." and returns false. The table is untouched.
3. Parses with the JSON reader (`call 1502c10` creates the reader; `call 17d8e70` deserializes into `TArray<TSharedPtr<FJsonValue>>`). On failure it adds "Failed to parse the JSON data. Error: %s" and returns false. The table is untouched.
4. **`DataTable->EmptyTable()` through the vtable, `call [rax+0x340]` = slot 104.** This runs only after a successful parse. This build has no "zero rows" error branch, so `[]` silently empties the table.
5. Then for each array element:
   - Not an object: adds "Row '%d' is not a valid JSON object." and continues.
   - Otherwise it calls ReadRow (0x7180590) with `(importer, TSharedRef<FJsonObject>, rowIdx, bool r9b)`.

ReadRow, 0x7180590 **[proven]**:
- Key field = `ImportKeyField` (FString @0x98) if its `Num > 1`, otherwise the literal **u"RowName"** (@0x98b26e0).
  - Note: stock UE uses "Name". This build's importer reads **`"RowName"`**.
  - The key value is cleaned by DataTableUtils::MakeValidName (0x7178d10, strips `"' ,\n\r\t`).
  - A missing or None key adds "Row '%d' missing key field '%s'.".
- If `bIgnoreExtraFields` (bit 1 of byte @0x90) is clear, unknown JSON fields add "Property '%s' on row '%s' cannot be found in struct '%s'.".
- Duplicate name: it looks up RowMap @0x30. If the row exists and `vtbl[103]()` (AllowDuplicateRowsOnImport) returns false, it adds "Duplicate row name '%s'.". Slot 103 is `xor al,al; ret` for both classes.
- New row:
  1. `FMemory::Malloc(RowStruct->GetStructureSize aligned)`
  2. `RowStruct->vtbl[0x348/8](row, 1)` (InitializeStruct)
  3. `this->vtbl[99](RowName, row)` (**AddRowInternal**, `call [r9+318h]`)
  4. `0x7180d80` (ReadStruct, fills the row from JSON)

Side effects of CreateTableFromJSONString as a whole:
- Empties the table (only if the parse succeeds).
- Fills the rows.
- Calls `OnPostDataImported` (the per-row FTableRowBase hook).
- On scope exit, broadcasts the table's native `OnDataTableChanged` multicast (+0xb8).

**Never call it on the composite.** It would run the composite's EmptyTable override (see B), which **clears ParentTables**.

Other notes:
- It is not thread-safe beyond the change-count lock. It touches UObjects and broadcasts delegates. Call it on the game thread **[inferred]**.
- The `UDataTable::Modify()` call that the stock source makes is absent in shipping. No editor transaction occurs.

## B. Composite rebuild

### `UCompositeDataTable::OnParentTablesUpdated(EPropertyChangeType::Type)`, RVA 0x7145460

Arguments: `rcx = this`, `edx = ChangeType`. Pass **1** (Unspecified), which is what the engine passes.

```
714547b  movzx eax,byte [rcx+0F0h] ; test al,2 ; jne exit       ; recursion guard bit1
7145493  or al,2 ; mov [rcx+0F0h],al
71454af  lea r15,[rcx+0E0h]                                     ; OldParentTables
         for each old parent not found in ParentTables(+0D0h):
7145504     lea rcx,[parent+0B8h] ; mov rdx,rdi ; call de8f80   ;   parent->OnDataTableChanged().RemoveAll(this)
714551c  lea eax,[rbp-10h] ; test eax,0FFFFFFEFh ; sete dl      ; bool = (ChangeType==0x10 || ChangeType==0x20)
7145527  mov rcx,rdi ; call 7153f00                             ; UpdateCachedRowMap(bool)
         for each parent in ParentTables, parent!=null, parent!=this, not in OldParentTables:
71455ef     delegate instance {vtbl 0xa94c690, payload dword=1 @+8, weak this @+10h, method @+18h}
761a        lea rax,[rip-1C1h]  -> 0x7145460 (itself)           ; AddUObject(this,&OnParentTablesUpdated, Unspecified)
7145632     lea rcx,[parent+0B8h] ; call dd9640                 ;   parent->OnDataTableChanged().Add(...)
71456c8  OldParentTables = ParentTables  (resize dfl9f0 + memcpy)
7145703  and byte [rdi+0F0h],0FDh ; ret
```

**[proven]** The delegate executor (vtable 0xa94c690 slot 10 = 0x7136270) calls `[inst+18h](obj, edx=[inst+8])`, so `ChangeType = 1`. Consequences:
- Once a table is a parent, any later change to it rebuilds the composite automatically. That includes another CreateTableFromJSONString, AddRow, RemoveRow and EmptyTable.
- A rebuild triggered by a parent change calls UpdateCachedRowMap(false).

### `UCompositeDataTable::UpdateCachedRowMap(bool bWarn)`, RVA 0x7153f00

`rcx = this`, `dl = bool`.
- When the bool is false, mismatched RowStructs and loops are skipped silently.
- When it is true, an FText message/notification is built from "CompositeDataTables"/"FoundLoopError"/"ParentsIncludesOtherRowStructError".

The bool's name and meaning are **[inferred]**.

```
7153f5b  call 7137100                ; FindLoops -> if a loop exists: (warn if bool) and leave the table EMPTY
7154296  lea rcx,[rbp-30h] ; call 7169850    ; FScopedDataTableChange(this)
715429f  mov rcx,rdi ; call 7172020          ; Super::EmptyTable()  (non-virtual, keeps ParentTables)
71542af  mov rsi,[rdi+0D0h] ...              ; for each parent in ParentTables:
71542ec  mov rax,[rdi+28h] ; cmp [rbx+28h],rax ; je copy   ; parent->RowStruct must == this->RowStruct (pointer equality)
71545a6  call [rax+330h]                     ;   parent->GetRowMap() (slot 102)
71546c2  mov rdx,key ; mov r8,value ; mov rcx,rdi ; call 716c5f0   ; Super::AddRow(name, row) for every row
         ... ~FScopedDataTableChange -> broadcast this composite's OnDataTableChanged
```

Side effects **[proven]**:
- **Every row of the composite is destroyed and reallocated.** Any `uint8*` row pointer that game code cached from the composite before the rebuild becomes dangling. Lookups by name (FDataTableRowHandle, FindRow) are fine.
- `UDataTable::AddRow` (0x716c5f0) calls RemoveRowInternal (slot 100) before AddRowInternal (slot 99). So the **last** parent in ParentTables wins for duplicate row names. Append our table at the end to override vanilla rows, or use new unique names to add rows only.
- Parents whose RowStruct differs from the composite's are skipped. Our table must use the **exact same UScriptStruct pointer** as `composite->RowStruct` (@0x28).

### Where the engine calls the rebuild (PostLoad question)

The hypothesis that PostLoad calls OnParentTablesUpdated does **not** match this build. In this exe the call is in **Serialize** **[proven]**:

- **Slot 31, `Serialize(FArchive&)`, 0x714d6f0.**
  1. `test byte [rdx+28h],1` (Ar.IsLoading) then sets bit0 of +0xF0 (bIsLoading).
  2. `call 7192930` (UDataTable::Serialize).
  3. If bIsLoading: for each parent with RF_NeedLoad (`[obj+8]` bit 10), call `GetLinker()->Preload(parent)` (0x53b7c70, 0x5320a20).
  4. Then `mov edx,1 ; mov rcx,rbp ; call 7145460`, i.e. OnParentTablesUpdated(Unspecified).
- **Slot 30, `Serialize(FStructuredArchive::FRecord)`, 0x714d7a0.** Same body. It gets the archive via `[[rdx]+8]`.
- **Slot 25, 0x7146570.** `and byte [rcx+0F0h],0FEh ; jmp 5337c90`, which clears bIsLoading and tail-calls the base function. 0x5337c90 is at slot 25 of 3927 vtables, so it is a UObject base method. This is **PostLoad [inferred]**. It does not rebuild.
- **Slot 46, 0x713c140.** `call 71748f0` (UDataTable's slot-46 override), then appends every ParentTables entry to the out-array. This is **GetPreloadDependencies** (strongly inferred).
- **Slot 0** is the destructor.

Composite flag byte @0xF0:
- bit0 = bIsLoading
- bit1 = bUpdatingParentTables (recursion guard)
- bit2 = unknown (only tested in EmptyTable; no writer found in the composite code range)

### Recommended mod sequence (game thread)

1. Create a UDataTable, e.g. `StaticConstructObject`/NewObject with the transient package. Set `RowStruct` (@0x28) = `composite->RowStruct`. Optionally set `ImportKeyField` (@0x98).
2. Call `vtbl[107](dt, &problems, &json)` and check the problems. JSON format: `[{"RowName":"X", <struct fields>...}, ...]`.
3. Append `dt` to `composite->ParentTables` (TArray @0xD0: data, num, max). Grow it with the engine allocator.
4. Call `OnParentTablesUpdated(composite, 1)` (0x7145460). It binds the composite to `dt->OnDataTableChanged`, rebuilds, and sets `OldParentTables = ParentTables`.

   Calling UpdateCachedRowMap(composite, false) directly would also rebuild, but it would not bind the delegate or update OldParentTables. Prefer OnParentTablesUpdated.
5. Keep `dt` alive. The composite's `ParentTables` is a UPROPERTY and references it, but AddToRoot is safer if the composite can be unloaded or reloaded.

   On a reload, Serialize rebuilds from the on-disk ParentTables, so our entry disappears. Re-apply after load.

## C. Other slots, RowMap, the stub

### UDataTable vtable, slots 95–107 **[proven]**

Semantic names are **[inferred]** from code and UE source.

| slot | DataTable | Composite | Meaning / evidence |
|---|---|---|---|
| 98, 101, 102 | 0xe1b3a0 | same | `lea rax,[rcx+30h]; ret`: GetRowMap variants, so **RowMap @0x30** |
| 99 | 0x716c700 | same | AddRowInternal(FName, uint8*): called by ReadRow `call [r9+318h]` and by AddRow |
| 100 | 0x718c560 | same | RemoveRowInternal(FName): called by RemoveRow `call [rax+320h]` and by AddRow before adding |
| 103 | 0xdd45b0 | same | `xor al,al; ret`: AllowDuplicateRowsOnImport() = false |
| 104 | 0x7172020 | **0x71359a0** | EmptyTable (see below) |
| 105 | 0x718c4c0 | **0xdd0490** | RemoveRow(FName): scope ctor, `call [rax+320h]`, scope dtor |
| 106 | 0x716c5f0 | **0xdd0490** | AddRow(FName, const FTableRowBase&). Steps: scope; 0x7173e80 (RowStruct check); RemoveRowInternal; Malloc; InitializeStruct; CopyScriptStruct (0x5279ba0); AddRowInternal(slot 99); scope dtor |
| 107 | 0x7170cf0 | same | CreateTableFromJSONString |

- **The stub 0xdd0490** is `C2 00 00` (`ret 0`), an empty void function. Identical-COMDAT folding shared it among many classes (it is also slots 1, 96 and 97). In the composite, slots 105/106 are **RemoveRow/AddRow overridden as "do nothing"**. Rows cannot be added to a composite directly. They only come from parents.
- **UDataTable::EmptyTable**, 0x7172020:
  1. FScopedDataTableChange.
  2. RowStruct check 0x7173e80 (logs a missing RowStruct).
  3. For each row: `RowStruct->vtbl[0x350/8]` (DestroyStruct) and Free.
  4. RowMap.Empty.
  5. Scope dtor, which broadcasts.
- **UCompositeDataTable::EmptyTable**, 0x71359a0: `if (!(flags@0xF0 & 5)) ParentTables.Empty();` then tail-jumps to UDataTable::EmptyTable. **It clears ParentTables** when the composite is not loading.

### RowMap layout `TMap<FName, uint8*>` @0x30 (size 0x50) **[proven]**

From ReadRow's inlined Find at 0x7180b97 to 0x7180bde:

| Offset | Member |
|---|---|
| 0x30 | Elements data pointer |
| 0x38 | Num |
| 0x3C | Max |
| 0x40–0x5F | AllocationFlags TBitArray (inline 0x40, heap pointer 0x50, NumBits 0x58, MaxBits 0x5C) |
| 0x60 | FirstFreeIndex |
| 0x64 | NumFreeIndices |
| 0x68 | Hash inline |
| 0x70 | Hash heap pointer |
| 0x78 | HashSize |

- Element stride is 24 bytes: `{FName Key (8 bytes); uint8* Value; int32 HashNextId; int32 HashIndex}`.
- Row count = `[+0x38] - [+0x64]`.

Other offsets seen:
- `OnDataTableChanged` native multicast @**0xB8** (used by the composite bind and by the broadcast at 0x71756bb).
- `ImportKeyField` @0x98/0xA0.
- Import flags byte @0x90.

## D. Runtime anchors (how a native mod resolves these at start-up)

Read the in-memory image. Section RVAs equal the file's, since nothing is relocated except absolute pointers.

1. **Find UTF-16 strings** in `.rdata` (0x8a66000..). Search for the exact bytes including the `00 00` terminator.
2. **Xref scan.** In `.text`, find every `p` where `p + 4 + *(int32*)p == strRVA` and the bytes before `p` decode as a RIP-relative LEA:
   - `[p-3] ∈ {48, 4C}`, `[p-2] == 8D`, `([p-1] & C7) == 05`.
3. **Function start.** Look up the RUNTIME_FUNCTION covering the xref: binary search .pdata, or use `RtlLookupFunctionEntry`. **Follow chained unwind info** (`UNWIND_INFO.Flags & UNW_FLAG_CHAININFO`): many of these functions are split into chained fragments. For example, .pdata gives 0x7145460–0x714548f for the head of OnParentTablesUpdated, and the rest is in chained entries. `relib.Image.func_of` shows the algorithm.
4. **Sole caller.** Scan `.text` for `E8 rel32` whose target is the function. Exactly one site is expected.

Resolution plan, with the uniqueness each step requires:

| Target | Primary anchor | Cross-check |
|---|---|---|
| ReadTable 0x7183250 | function containing the LEA of u"No RowStruct specified." (1 xref) | u"Input data is empty." is in the same function |
| CreateTableFromJSONString 0x7170cf0 | sole `E8` caller of ReadTable | `== *(void**)(vtbl(anyDataTable) + 107*8)`. Easiest: just use vtable slot 107 of a live UDataTable, and verify with the string chain |
| UpdateCachedRowMap 0x7153f00 | function containing the LEA of u"ParentsIncludesOtherRowStructError" (1 xref) | It also LEAs u"Cyclic dependency found. Table {0} depends on itself…". Note that u"FoundLoopError" has 2 xrefs, so it is not unique |
| OnParentTablesUpdated 0x7145460 | sole `E8` caller of UpdateCachedRowMap | (a) contains a `48 8D 05 rel32` whose target is its own start; (b) composite `vtbl[31]` contains `BA 01 00 00 00 48 8B CD E8 <rel32→it>` |
| UDataTable::EmptyTable | DataTable `vtbl[104]` | composite `vtbl[104]` ends with `E9 rel32` to it |
| AddRowInternal / RemoveRowInternal / RemoveRow / AddRow | DataTable `vtbl[99]`, `[100]`, `[105]`, `[106]` | AddRow is called directly from UpdateCachedRowMap |
| RowMap offset | `vtbl[98]` bytes `48 8D 41 30 C3` → disp8 = offset | |

Vtable slot numbers changed only if Funcom or Epic add virtuals. Before trusting a slot, verify it with the string chain (step 2 of the table) or with the byte shapes above.

`anchors.py` re-checks all of the above offline. On this build every anchor is unique. Byte patterns (`??` = rip-relative or rel32, all 1 hit in .text; use them only as a fallback):

```
CreateTableFromJSONString 48 89 5C 24 10 48 89 74 24 18 57 48 83 EC 40 48 8B F9 48 89 4C 24 50 48 8D 0D ?? ?? ?? ??
ReadTable                 40 55 53 56 57 41 54 48 8B EC 48 83 EC 50 48 8B 51 08 4C 8B E1 83 7A 08 01
OnParentTablesUpdated     4C 8B DC 55 57 48 81 EC 98 00 00 00 48 8B 05 ?? ?? ?? ?? 48 33 C4 48 89 44 24 70
UpdateCachedRowMap        48 89 5C 24 10 48 89 74 24 18 48 89 7C 24 20 55 41 54 41 55 41 56 41 57 48 8D 6C 24 A0
                          48 81 EC 60 01 00 00 48 8B 05 ?? ?? ?? ?? 48 33 C4 48 89 45 58 45 33 F6 88 54 24 30
                          44 89 74 24 60 44 0F B6 E2
Composite EmptyTable      40 53 48 83 EC 20 F6 81 F0 00 00 00 05 48 8B D9 75 1B 48 81 C1 D0 00 00 00
```

Patterns contain stack-frame sizes and member offsets, so they are less patch-robust than the string and xref chain.

## Risks / unknowns

- **[inferred]** Funcom systems (e.g. placeable/building subsystems) may copy rows or cache row pointers from the composite at start-up. Rows added later might not appear in such caches, and cached `uint8*` become dangling after a rebuild. This needs a runtime test: inject before the consumers initialise, or check whether they re-read on `OnDataTableChanged`.
- The scope destructor broadcasts while holding the global DataTable critical section (re-entrant on the same thread). Broadcast listeners run synchronously inside our call.
- ReadRow's last parameter (`r9b`, passed as 0 by ReadTable) and composite flag bit2 were not identified.
- The JSON key is `"RowName"` when ImportKeyField is empty. This was observed from the literal, not tested at runtime.
- 0x71427a0 (the second "Failed to parse the JSON data" user) belongs to another table class (likely UCurveTable). Do not confuse the two.
