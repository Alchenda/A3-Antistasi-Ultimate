# ASE testing

There are two layers.

1. **Automated runtime self-test.** `Tools/ase_selftest/run_selftest.ps1` packs the *current source* into a throw-away mod under `%TEMP%`, starts a local dedicated server with it and a test addon, runs the ASE assertions on the real engine and prints the PASS/FAIL lines.
   - It needs no player and writes no campaign save.
   - It never touches `build\`, so it can run while you play (a running client locks the built PBOs, D-25).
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

---

## Phase 2: incidents and response ladder

### Automated (`run_selftest.ps1`), last result 85/85 PASS (Phase 1 and 2)
- Incident table, recording, region tagging, rejection of unknown types and rebel sides, the 50-entry ring buffer, severity clamp, and the incident event payload.
- Ambush heuristic:
  - 3 transit infantry losses fire on the 3rd.
  - The same cell is debounced.
  - Prior contact suppresses it.
  - 2 vehicle losses fire.
  - Other sides don't cluster.
- Base assault:
  - 3 garrison losses fire.
  - Repeats are debounced.
  - The wrong side and towns are ignored.
- Marker change: rebels taking an airport gives `INFRA_LOST` sev 1.5. An enemy retake gives nothing.
- Planner:
  - A lone kill in the wild gives rung 0.
  - Heavy pressure gives rung 4 with options [4, 3, 2].
  - Cooldown and region cap step it down.
  - The global cap, an upstream TROOPS strike nearby, and an empty defence pool each give rung 0, each with the right reason.
  - The tick expires slots.
  - A civilian killed in a town gives police. With the police flag off, no police.
  - Sensitivity ×3 escalates 2 kills to rung 2.
- Classification: soldier → `KILL_INF`, police → `KILL_POLICE`, non-rebel killer ignored, vehicle → `KILL_VEH`, convoy-tagged → `CONVOY_HIT`, non-Antistasi vehicle ignored, civilian → `KILL_CIV` for the town owner.
- **The real engine path:** `setDamage [1, true, rebel]` → server `EntityKilled` → `KILL_INF` incident.
- **Not covered automatically:** actual dispatch (spawning police and QRFs needs a running campaign), and `EntityKilled` for units local to a headless client.

### In-game checklist
Enable ASE (it needs a restart) and **Debug logging**. Mission `LogLevel` must be Info or higher. Use a scratch save: the ladder spends enemy defence resources. All snippets go in the debug console as **LOCAL EXEC** (they forward themselves to the server). After each step, `[] remoteExec ["A3U_ASE_fnc_debugDump", 2];` shows `incidents` and `active responses`.

| # | Do | Expect |
|---|---|---|
| 2.1 | Kill one enemy soldier more than 1 km from any town or enemy base | RPT: `ASE incident KILL_INF … source kill`, then `ASE ladder: KILL_INF -> no response (score 0.6x; below threshold)`. |
| 2.2 | Police. Stand in an enemy-held town:<br>`["KILL_CIV", getPosATL player, Occupants, 1, "debug"] call A3U_ASE_fnc_reportIncident;` | RPT: `ASE response #N: rung 1 (ASEPOLICEn)`, then on the HC or server `ASE police ASEPOLICEn: <car> from <base>`. A police car drives to you and its crew dismount and search. After about 15 min, or if they are beaten, they return to base. |
| 2.3 | Light patrol. In open country more than 1 km from towns and enemy bases (near a base the location multiplier pushes the same snippet to rung 3):<br>`for "_i" from 1 to 3 do { ["KILL_VEH", getPosATL player, Occupants, 1, "debug"] call A3U_ASE_fnc_reportIncident };` | One `ASE response #N: rung 2 (QRFLANDn)`. A 1-vehicle land QRF arrives. Further snippets within 500 m log `rung 2: upstream QRF already near` (dedupe). |
| 2.4 | Heavy and combined. First `["cooldowns","*",0] call A3U_ASE_fnc_debugSet;`, then move more than 600 m from 2.3 and:<br>`for "_i" from 1 to 9 do { ["KILL_VEH", getPosATL player, Occupants, 2, "debug"] call A3U_ASE_fnc_reportIncident };` | `rung 4 (QRFLANDn+MORTARn)` (or `+ARTILLERYn`/`+HOWITZERn`, or just `QRFLANDn` when friendlies or civilians are within 150 m or you are in a town). A 3-vehicle QRF plus shelling near you. |
| 2.5 | Ambush. Ambush an enemy patrol or convoy and kill 3 or more of them within 60 s, with no earlier contact | RPT: `ASE incident AMBUSH`. A convoy mission vehicle kill shows `CONVOY_HIT`. |
| 2.6 | Base assault. Kill 3 garrison soldiers at an outpost within 2 min | RPT: `ASE incident BASE_ASSAULT … source baseAssault`. |
| 2.7 | Capture an outpost | RPT: `ASE incident INFRA_LOST … source markerChange`, and no ASE response (upstream counter-attacks as usual). |
| 2.8 | Ladder off: Addon Options → Response ladder off, then repeat 2.3 | Incidents are still logged and nothing is dispatched. |
| 2.9 | ASE master off (restart) and play normally | No `ASE incident` lines at all. Convoy vehicles have no `A3U_ASE_convoy` variable. |
| 2.10 | With a headless client: repeat 2.1 and 2.2 | The kill of an HC-owned soldier still logs `ASE incident KILL_INF` on the server. The police routine runs on the HC (its RPT has `ASE police`). No ASE errors on either RPT. |
