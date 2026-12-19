# Changelog

All notable changes to this project are documented here. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [0.7.1] - 2026-12-20

### Fixed
- Rebuilt pak for game update 2026-12-19: `pakchunk100-BlueprintUnit_P` was built against the previous game build and was stale after the update. Replaces the pak100 files in `paks/prebuilt/` (pak97 and pak102 unchanged).

## [0.7.0] - 2026-12-08

### Changed
- The restore-containers and probe options are stored in `Mods\BlueprintUnit\config.json`. The old marker files (`restore_off.txt`, `probe_on.txt`) are imported once and deleted after the verified write.

## [0.6.0] - 2026-12-06

### Added
- "Pick up crates" button between Import and Build: moves the refund crates from the ground into the unit. Status shows "picked up N crates (M items)", "no crates", or asks you to free a unit slot when crates are left.
- Automatic crate pickup after a successful Build: it waits up to 45 s for crates and gives up after 5 polls with no change (silent if no crates appear).

## [0.5.4] - 2026-12-03

### Fixed
- Port settings were ignored (all ports written on) for Advanced Assembler, Relic Synthesizer, Enrichment Chamber, Growth Chamber and Supercomputer. Their game port byte order is now verified from in-game probes: Advanced Assembler, Relic Synthesizer and Enrichment Chamber list the middle port first on each face; Growth Chamber and Supercomputer use the Assembler order on their 7x7 footprint. Re-export designs from the site (needs the matching site update).

## [0.5.3] - 2026-12-02

### Fixed
- Station Build after the game update: the game refuses to remove a station block while machines are attached to it, and dropped the whole removal batch. Machines attached to a block are now removed first, then the block; removals go one per apply.
- A block the game still refuses to remove is skipped and named in the Notes (with the number of adds skipped at its cell), instead of stalling the whole batch.

## [0.5.2] - 2026-12-02

### Added
- Removing the mod with MSCore Manager now converts the Blueprint Unit block and container in saves and designs to stock classes, so the game no longer crashes after removal (save_scrub lines in mscore.mod).

## [0.5.1] - 2026-12-01

### Fixed
- Undergrounds follow the file's Length: nested and crossing pairs keep their exits. An entrance with no exit at its expected cell gets a note; an exit already used by another machine is named in the note.
- Station Build no longer waits up to 120 s for removed machines: the wait reads the live station, so it ends as soon as they are gone.

## [0.5.0] - 2026-11-30

### Fixed
- Station Build placed nothing on big station files: block heights were measured at half size, so stacked blocks (solar panels, elevators) looked like they overlapped, and the wrong blocks were queued for removal.
- The unit crate and its ports could show again after a build: they are now hidden again on every pass, not once.

### Changed
- Station Build order is now: remove machines, remove station blocks, place station blocks, place machines. It waits (up to 2 minutes) for the removed machines to leave the station before touching the blocks.
- Station blocks that are not in the file are removed (the Blueprint Unit block is never removed, and nothing is removed when the file has no blocks).
- When a dock that the file replaces cannot be removed, the Notes say which one and ask you to undock the ships docked there.
- The Notes panel is split into STATUS, PLAN, REMOVED and NOTES with one item per line; a stalled block step says what was sent and what it is waiting for.
- The Station Build checkbox is ticked every time the window opens.


## [0.4.6] - 2026-11-20

### Fixed
- The game crashed at start after the 2026-11-20 game update ("Bad export index" on BP_BlueprintUnit). The Blueprint Unit block pak (pakchunk100) is rebuilt against the new game files.

## [0.4.5] - 2026-11-20

### Fixed
- Crate and ports hidden again after a game update: the unit crate is found through its machine interaction component (the actor is BP_BPUnitSto_2_C).

### Changed
- Compact fonts in the Blueprint Unit window (body 11, labels 10, headers 13, buttons 11). Needs the rebuilt pakchunk102-BPUnitUI_P from this release.

## [0.4.4] - 2026-11-19

### Changed
- Station, container and pause-menu lookups go through MSCore (widget and class names live only in MSCore), so a game update that renames them only needs an MSCore fix. Needs MSCore 0.8.10 or newer; with an older MSCore those features turn off with a message.

## [0.4.3] - 2026-11-18

### Added
- Pasting a station sets each dock's item filters (needs the MSCore build with set_dock_filter, 0.8.8; with an older MSCore the filters are skipped with a message and the rest works).

### Fixed
- Big Station Build pastes no longer stall: the station blocks are sent in batches of 20 (the game ignored one apply of 100 blocks).

## [0.4.2] - 2026-11-16

### Fixed
- The hidden container of the Blueprint Unit sits at the block centre (was in the corner), so its collision box no longer blocks a corner.
- Container ports no longer show a glow and cannot be edited (the hide step used the wrong actor class).

### Notes
- Units placed before 0.4.2 keep the old container position (saved with the block). Dismantle (empty the unit first) and rebuild it to get the centred container.

## [0.4.1] - 2026-11-15

### Fixed
- Game crashed on loading a save after the Nov 13 game update (rebuilt block registry pak).

## [0.4.0] - 2026-11-12

Requires **MSCore 0.7.6 or newer** (dock names still need 0.8.3).

### Added
- **Forced build.** A station block build no longer refuses on item shortage, overlap or off-grid placement. Blocks are placed anyway; a block that cannot be placed stops the run before anything is sent.
- **Creative restore in rounds.** In creative mode, container items go to the player inventory in rounds sized to the free slots, then into the containers.

### Changed
- Station block waits are progress-based: batches of 100, a 30 s stall when nothing changes, and a 10 min cap. Replaces the fixed waits that gave up on large blueprints.
- Restore summary: "restored N of M items into K of J container(s)" with the count still short. More than 10 notes of one kind are grouped into one summary line.

### Fixed
- Plan index: the keep, diagnostic and overlap checks are indexed. Blueprints with about 28k machines no longer freeze the game while planning.

### Notes
- Known limitation: the restore summary "short" count can undercount in rare cases (a unit shortage in the "not restored" branch). The expected and delivered counts are still correct.
- In game (2026-11-11), a 28k-machine blueprint planned without a freeze; restore delivered 1,566,715 of 1,571,140 items (the rest is the known limitation above).

## [0.3.1] - 2026-11-10

Requires **MSCore 0.7.6 or newer** (dock names still need 0.8.3).

### Fixed
- A container that is already in place (kept) is now topped up to the blueprint's contents. Before, only newly placed containers were filled, so a running factory's half-empty containers were never refilled.

### Changed
- Missing container items come from the unit inventory first, then from your own inventory (partial fill; the notes show how much came from the unit, from you, and what is still short).

### Notes
- Tested in game (2026-11-10): a kept container filled from the unit, and the rest from the player inventory.

## [0.3.0] - 2026-11-10

Dock names need **MSCore 0.8.3 or newer**. Without it everything else works and the names are skipped with a message.

### Added
- **Dock names.** A blueprint JSON can name docks, industrial docks and shipyard cores (an optional `Name` on the block, written by the Factory Blueprint site). Check shows "dock names N". Build renames the docks that have a different name, for docks already on the station and for docks Station Build places in the same run.
- The status line says how many docks were renamed, and why some were not (for example "needs MSCore 0.8.3", "dock not found"). A dock is never renamed on a guess: no match or more than one match means it is skipped.
- A run that only renames docks (nothing else to build) now sends the names and finishes, instead of stopping at "nothing to build".

### Fixed
- Build no longer aborts in the middle of a Station Build run when a time value in a log line has decimals.

### Notes
- Tested in game (2026-11-10): docks on a real station renamed, including a dock placed by Station Build in the same run.
## [0.2.1] - 2026-11-09

Requires **MSCore 0.7.6 or newer**.

### Fixed
- Underground belts pair per floor (machine height): stacked floors no longer fail with "underground too long".
- Random Lua errors and crashes when importing large designs: the timers now run on the game thread.

### Changed
- **Enable container item restoration** unchecked: the cost list leaves out the container item costs, and toggling the box refreshes the cost list at once (no replan).

## [0.2.0] - 2026-11-08

Requires **MSCore 0.7.6 or newer** (the split native). Needs MSCore 0.7.6 for machine configs (splitters, refineries, enrichment, recipes): older MSCore truncated config bytes. Place a NEW unit for the bigger inventory: existing 1000-slot and 300-slot units keep their size. Station Build needs **MSCore 0.8.0 or newer**; the hand-deconstruction refund fix needs **MSCore 0.8.1**.

### Added
- **Station Build (place station blocks + factory)** checkbox (`Chk_StationBuild`, default unchecked). Ticked: the JSON's station blocks are placed first (one add sequence through MSCore), then the factory as before.
- Block rules: a class not in this game, a non-station block, a block whose research state is unknown, and a cell already occupied or overlapping another block of the file are skipped with a note. Locked (not researched) classes are listed as locked.
- Research state is read in Lua (`DMSWorld:GetResearchState():IsBlockUnlocked`); when it cannot be read the block is skipped, and one note says Station Build placed nothing when that holds for every class.
- Block costs are added to the cost list. If the unit and player together lack items for all blocks, Build is refused with the shortfall list and nothing is sent. Creative mode skips that refusal.
- Summary adds `blocks N` when the checkbox is ticked.
- A live block that stands in the way of a missing block of the file (and is not in the file itself) is **removed** first, then the block is placed, in one apply (reset, remove, add, apply). The unit block itself is never removed. The refund of the removed block is netted against the new block cost. Summary adds `removed M`.
- Notes are plain sentences ("Removed the Shipyard side that was in the way of a Station 1x1."), technical detail goes to `bpu_trace.log`, whose lines now carry the date.
- A splitter that already exists with different port settings is removed and placed again with the new config ("N splitters replaced").
- Ticked on an older MSCore: the hint under the box and the status line read "Station Build needs MSCore 0.8.0 or newer"; Import and Build stop.
- Trace (`bpu_trace.log`): every add, the poll of the station blocks, the research-state read per class.
- The refund redirect (MSCore) is switched on only while a Blueprint Unit build runs and off again afterwards, so deconstructing by hand refunds into your own inventory. Needs MSCore 0.8.1 for this (older MSCore keeps the redirect always on).

### Changed
- Window: **Enable container item restoration** checkbox (`Chk_Restore`, checked by default) with a hint line (`Txt_Restore`, `Txt_RestoreHint`). Unchecked = Build does no container restoration.
- Restore sorts the unit inventory first, then splits the exact missing amount into a free unit slot and moves it with one TRANSFER (needs the MSCore 0.7.6 split native; older MSCore keeps the whole-stack rounding). The split step edits the inventory locally (not a game command; in co-op it may desync until the next refresh).
- `Mods\BlueprintUnit\restore_off.txt` also disables container restore. `restore_on.txt` is no longer needed.
- Rounding (whole unit stacks, a smaller remainder left out with a note) is kept in code for tests only. MSCore 0.7.6 is required, so the normal route is sort, split the exact missing amount, then TRANSFER.
- A container's stack room is respected: a partial move leaves the rest in the unit, and a full container is noted ("container id N full").
- A refused send is retried on the next tick (up to 5 times), then skipped and counted in the note ("N command(s) skipped (refused)"). The restore never aborts for it.
- Restore sends up to 1000 commands per tick. It stops only when nothing changes in the restored items for 8 s after the last send (no fixed wait).
- Progress line while building and restoring: "restoring [#####-----] 50%  (1,234 of 2,468 commands)" and "sending commands: n of m (x%)".
- Build button: while a build or restore runs it reads **Abort** and cancels the run. Closing the window also cancels it.
- Notes panel hides the "skipped (block-built ...)" and "ConfigHex ignored for paired underground ..." lines. They stay in `bpu_trace.log`.
- Notes: "plan reduced: unit has X of Y for Item (short Z)" when the unit lacks an item; "items on belts and in machines are not restored" line after restore.
- The unit stack list (item, count) is traced at restore start and end.
- Blueprint Unit inventory: 120 slots, +1,000,000% stack size (was +10,000%).
- `bpu_trace.log` is truncated at start when it is over 2 MB.
- F and Esc no longer write trace lines while the window is closed.
- Known limits: single-player oriented; the split step edits the inventory locally (not a game command), so co-op may desync after it; belts and machine contents are not restored.

### Fixed
- A restore whose verify timed out while the game was still applying commands ended with a short container and no retry. Now the verify waits as long as the restored items keep changing.
- Shortages inside a full container were dropped without a note. Every shortage now has a note.
- Removed the inventory-trace diagnostics hooks.
- Restore verify: a container drained by adjacent belts (all TRANSFERs acked, total not up) counts as confirmed; no false stall.
- Floor check: Dock_2 floor is 30x30 (no rotation swap); a footprint across two touching floors validates against their union.

### Known limits (Station Build)
- Tested in game (2026-11-08): research read, replace of a Shipyard side by a Station 1x1, the apply. Not tested: blocks of other classes and rotations, machines standing on a removed block (the game refunds as for the factory).
- Machines of a placed block show up in the game 20-30 s later (the existing overlay covers the wait).


## [0.1.0] - 2026-11-07

Requires **MSCore 0.7.5 or newer** (install or update with MSCoreManager).

### Added
- Blueprint Unit station block, cloned from the Command Module, researched under Computation Science.
- Blueprint Unit window (press F on the console): import a factory blueprint JSON from the ms-factory-blueprint site.
- Modification Cost list, shown before you build. Scroll bars are always visible on the Cost and Notes lists.
- Notes panel on the right, scrollable. Duplicate notes are folded, at most 8 lines shown.
- Build: places the factory on your station, keeps identical machines, changes only recipes.
- Build sends all removals, then all placements, back to back (MSCore 0.7.5 refund/charge redirect). Refunds land in the unit inventory. The charge takes unit items first.
- Machines outside the modeled floors are placed anyway, with a note ("N placed outside the modeled floors").
- Esc closes the Blueprint Unit window and the game pause menu with it.
- Blueprint Unit inventory: 120 slots, +10,000% stack size.

### Experimental (off by default)
- Container contents restore after Build. It runs only if `Mods\BlueprintUnit\restore_on.txt` exists. Leave it off for normal use.
