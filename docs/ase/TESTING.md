# ASE testing

There are two layers.

1. **Automated runtime self-test.** `Tools/ase_selftest/run_selftest.ps1` starts a local dedicated server with the built mod and a throw-away test addon, runs the ASE assertions on the real engine and prints the PASS/FAIL lines.
   - It needs no player and writes no campaign save.
   - Run it after every `buildAddons.ps1`.
   - It cannot cover gameplay that needs a running campaign: AI, spawns, combat.
2. **In-game checklists**, one per phase, below. These need you, a campaign, and the debug console.

**RPT gate for every phase:** after loading a campaign with ASE **on** and again with ASE **off**, the server RPT (`%LOCALAPPDATA%\Arma 3\*.rpt`, or the dedicated server's `-profiles` folder) must contain no `Error in expression` / `File x\A3A\addons\ase\...` lines. The only accepted error is the vanilla `A3\modules_f\HC\data\scripts\hc.sqf` one, which comes from BIS.

---

## Phase 1: core framework

### Automated (`run_selftest.ps1`), last result 49/49 PASS
- Master off by default, no state, settings registered, raising events is a no-op.
- Init: at least 2 regions (Altis gives 11: 6 airports and 5 military bases), every marker mapped, `regionOf` for marker, position and object.
- Save → load round trip through the real `GAME_SAVE`/`GAME_LOAD` handlers, including `compileFinal` and a `missionProfileNamespace` write. All saved fields come back and cooldowns are reset.
- The live state stays mutable after the save map is finalised, and the stashed blob is never a final hashmap.
- Migration: nil → fresh, wrong type → invalid, schemaVersion 99 → newer, string or missing version → invalid.
- Pre-ASE save gives defaults. A newer-schema save runs on defaults and writes its blob back verbatim. Garbage fields are reset one field at a time, and unknown regions are dropped.
- Master off passes a loaded blob through and writes nothing when there's no blob.
- The event bus delivers. `debugDump` produces output.

### In-game checklist
Load with CBA plus `@A3A-Plus`, then turn on **Addon Options → [Antistasi Ultimate] ASE → Enable** (restart the mission after).

| # | Do | Expect |
|---|---|---|
| 1.1 | Start or load a campaign with ASE **off** | RPT has `ASE disabled (A3U_ASE_enabled = false) - upstream behaviour`. Play is unchanged. |
| 1.2 | Enable ASE, restart, load the same campaign | RPT has `ASE regions built: N regions over M markers` and then `ASE initialised in … ms`. A save from before ASE logs `ASE: save contains no ASE data`. |
| 1.3 | Debug console, **LOCAL EXEC**: `[] remoteExec ["A3U_ASE_fnc_debugDump", 2];` | A hint with the dump, plus `[ASE dump]` lines in the server RPT. Note one region id, for example `airport`. |
| 1.4 | **Round trip.** LOCAL EXEC:<br>`["heat","airport",80] call A3U_ASE_fnc_debugSet;`<br>`["budget","airport",[500,25]] call A3U_ASE_fnc_debugSet;`<br>`["doctrine","airport",[1,2,3,0,1]] call A3U_ASE_fnc_debugSet;`<br>`["hqSearch","occ",[[4000,5000],900,3.5]] call A3U_ASE_fnc_debugSet;`<br>then save via the commander menu, exit to the lobby, restart and load | After loading, run the dump again. `airport` shows `heat=80.0 budget[occ inv]=[500,25] doctrine=[1,2,3,0,1]` and `hqSearch occ: centre=[4000,5000] radius=900`. RPT has `ASE load: restored N of N saved regions (schema 1)`. |
| 1.5 | Disable ASE, restart, load, save, re-enable, restart, load | After the final load the values from 1.4 are still there. The disabled session logs `ASE disabled: passed saved ASE data through unchanged`. |
| 1.6 | Dedicated server with a headless client: repeat 1.2 | No ASE errors on the HC RPT. Phase 1 runs nothing on HCs. |
| 1.7 | Host→LAN listing / campaign auto-start on a dedicated server | Not blocked. The RPT shows `No extenders loaded/found` and **not** `Auto start disabled; we found extenders`. |

**Newer/corrupt-save test (optional).** On a scratch campaign only, SERVER EXEC `A3U_ASE_preservedBlob = createHashMapFromArray [["schemaVersion",99]];` then save. On the next load the RPT shows `saved schemaVersion 99 is newer than this build` and `running on defaults`, and the mission keeps running.
