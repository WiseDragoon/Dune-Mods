# Third-party material

The MIT license in [LICENSE](LICENSE) covers the code and documentation written for this repository. It does not
cover:

- **`*/Scripts/nbs_settings_client.lua`** (in DamageNumbers, Elevator, ModelViewer, PlacementSnap and StorageSorter):
  the NBS Settings client, Copyright (c) 2026 Null Boundary Studios. It is copied unchanged under the permission in
  its header (any mod author may copy that one file, unchanged, into their own mod), and its header's terms apply.
- **Dune: Awakening material quoted for interoperability research:** game data dumps (for example
  `DragBuild/research/building_rows_26983797.txt` and `WiseCore/research/*.out`), the names of the game's classes,
  tables and assets, and short excerpts of the game executable's disassembly in research notes. Dune: Awakening and
  its content belong to Funcom and its licensors. This project is not affiliated with or endorsed by Funcom.

Kept out of this repository on purpose: local patches to other authors' mods (WPS, SpiceVendor: all rights reserved),
and the MSVC CRT and Windows SDK used for cross builds.

## Credits

- DragBuild's one-click building follows FastBuild by NckDotCom (public domain, Unlicense).
- `shared/mod_settings_link.lua` connects our mods to Mod Settings by NckDotCom (public domain). It loads Mod
  Settings' API from Mod Settings' own folder and copies none of it.
- The mods run on [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) (MIT).
