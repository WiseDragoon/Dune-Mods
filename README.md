# Dune Mods

UE4SS mods for **Dune: Awakening**, with the tools, tests and research behind them. They are for single-player worlds,
with the game started without BattlEye (UE4SS mods need that). They are developed and played on Linux under Proton,
and packaged for the [WPS Launcher](https://www.nexusmods.com/duneawakening/mods/18). Tested on Steam build 27415414 (December 2026).

Unofficial fan work, not affiliated with or endorsed by Funcom.

## The mods

| Mod | What it does | Needs |
|---|---|---|
| [WiseCore](WiseCore) | An open-source core for new buildable pieces, as an alternative to NBS Core. It adds the pieces of every enabled mod (`<Mod>/WiseCore/pieces.lua`) to the build menu, in a WiseCore tab. A world loaded without it keeps working: its pieces load as the game pieces they are built on. | |
| [StorageSorter](StorageSorter) | Keeps a base's storage sorted by the names you give your storages (an item or a category), and unloads parked vehicles. Adds a Trash Bin, which recycles what you leave in it, and a Storage Terminal that shows every base's storage, with a search box. Building and crafting can draw on every base's storage. | WiseCore |
| [Better Building](DragBuild) | One click builds a piece. Hold and drag to fill an area with foundations and floors, walls, doors, railings, roofs, stairs, ramps or pillars. F7 flies inside your own claims. | |
| [Elevator](Elevator) | Elevator platforms (1x1 up to 5x9, 1, 2 and 4 triangles, or one that takes the shape of its shaft) ride it between floors, and call consoles name and call each floor. Vehicles ride along, and railings stand round a moving car. | WiseCore |
| [MorePlots](MorePlots) | More plots per base (6 to 49, 12 unless changed) and more vertical levels (10 unless changed), still claimed with Staking Units. Building limits keep growing with the claims. | |
| [GameTweaks](GameTweaks) | Small changes to the game's rules, each a setting (beta, Nexus 126). So far: the vehicle limit, from the game's 10 up to 50 (20 unless changed); learning schematics anywhere, not only in a watersealed shelter, when your world loses nothing on death; and dungeon difficulty unlocks by clear time (10 levels above the difficulty you ran for a clear within 15 minutes, then one level less for every further 2 minutes or part of them, at least 5); and the Stilltent's water gather rate, from 1 to 5 times the game's own (1 unless changed); and looting the enemies you kill, their contents and their corpses (both off unless changed). | |
| [PlacementSnap](PlacementSnap) | Placeables turn in 45-degree steps of the building grid, snap flush beside one of the same kind, and can go onto a point of the tile under the crosshair. | |
| [ATM](ATM) | A buildable ATM with the bankers' options: deposit, withdraw and the bank storage. Pick from nine models. | WiseCore |
| [BloodTanks](BloodTanks) | 100,000 ml blood tanks, pooled per base, that feed the base's blood purifiers. | WiseCore |
| [DamageNumbers](DamageNumbers) | The game's own floating damage numbers, which it ships switched off, placed right on any screen shape. Adds Training Dummies to hit. | WiseCore |
| [Portals](Portals) | Build portals from pillars and arcs, link them with a console, and walk or drive through the pentashield to come out of another portal, in the same map or in another one (Hagga Basin, Polar Sink, Deep Desert). Every trip costs Spice Residue. | WiseCore |
| [ImprovedMovement](ImprovedMovement) | Run at a railing and the character vaults it, at a half wall and it climbs it; two taps of crouch roll, a fall of a wall's height ends in a roll, and crouch in the air beside a wall kicks off it. Needs [SigBypass](https://www.nexusmods.com/duneawakening/mods/140). | |
| [RegisTank](RegisTank) | Puts the Regis Tank, which the game ships but hides, back in the tech tree, with its flamethrower, dart gun, shield, turbo boost, inventory and three unique parts. Keep it and WiseCore on while you own a tank, or the game deletes the tank. | WiseCore |
| [LandsraadHotline](LandsraadHotline) | A station that calls the representative of any of the 25 Landsraad houses, or one of the 6 Landsraad vendors, to your base as a hologram, with their own conversation, rewards and shops. | WiseCore |
| [ModelViewer](ModelViewer) | A modding tool: shows the game's models one by one beside a console in your base. | WiseCore |
| [SinglePlayerPause](SinglePlayerPause) | Freezes the world while the Escape menu is open; the Pause key toggles a freeze. | |
| [HitchMeter](HitchMeter) | Diagnostics: logs every long frame, with a summary each minute. | |
| [ConsoleHookDeferral](ConsoleHookDeferral) | A Linux/Proton workaround for a start-up crash when a C++ mod registers a console command during start-up. No longer needed with NBS Core 1.6.17 and later. | |
| [DevBridge](DevBridge) | Development only: runs Lua sent from files in the running game. | |

Each mod's folder has a README with the details: how it works, its settings and its history.

## Installing

There are no prebuilt releases yet: build a mod's zip (below), then import it in the WPS launcher (2.1.1 or newer,
with its UE4SS 3.0.1-1140-gf58e8f84). Mods that need WiseCore need it installed and enabled too. Settings appear in the
launcher, in the game's Settings menu (with Mod Settings installed) and in the NBS Settings menu (with NBS Settings
installed).

## Building

- **Lua mods:** `tools/package.sh <Id>...` runs the mod's tests and writes `~/Downloads/Mods/Dune/<Name>-<version>.zip`, with the LICENSE. ATM and
  BloodTanks have their own `package.sh`.
- **Mods with a DLL** (WiseCore, DragBuild, ConsoleHookDeferral; the Storage Sorter and Portals use WiseCore's): `<Mod>/build.sh` cross-compiles the
  DLL on Linux, and `build.sh package` also writes the zip (all but ConsoleHookDeferral). The build needs clang-cl,
  llvm-dlltool, rust-lld, the MSVC CRT and Windows SDK splatted by [xwin](https://github.com/Jake-Shadle/xwin) in
  `.xwin/` (not in the repository), and the launcher's `UE4SS.dll` to link against. The memory guards' tests run
  under Proton's Wine. Paths can be overridden: see each `build.sh`.

## Tests

The offline tests run with Lua 5.4 against a fake UE4SS and game, from the repository root:
`lua5.4 Elevator/tests/main_test.lua`, and so on for every `<Mod>/tests/*_test.lua`.

## Documentation

- [MODDING-NOTES.md](MODDING-NOTES.md): what was learned about modding the game. It covers UE4SS and the launcher,
  the game's classes, tables and save, its building, inventories and land claims, and the debugging tools.
- [CORE-PLAN.md](CORE-PLAN.md): the plan and research behind WiseCore.
- `<Mod>/research/`: each mod's probes and findings.
- `tools/`: packaging, the DevBridge client (`bridge.sh`), and log and save analysis scripts.

## License

[MIT](LICENSE), except the third-party files listed in [NOTICE.md](NOTICE.md).
