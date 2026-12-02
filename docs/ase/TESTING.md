# ASE testing

There are two layers.

1. **Automated runtime self-test.** `Tools/ase_selftest/run_selftest.ps1` packs the *current source* into a throw-away mod under `%TEMP%`, starts a local dedicated server with it and a test addon, runs the ASE assertions on the real engine and prints the PASS/FAIL lines.
   - It needs no player and writes no campaign save.
   - It never touches `build\`, so it can run while you play (a running client locks the built PBOs, D-25).
   - It cannot cover gameplay that needs a running campaign: AI, spawns, combat.
2. **In-game checklists**, one per phase, below. These need you, a campaign, and the debug console.

**RPT gate for every phase:** after loading a campaign with ASE **on** and again with ASE **off**, the server RPT (`%LOCALAPPDATA%\Arma 3\*.rpt`, or the dedicated server's `-profiles` folder) must contain no `Error in expression` / `File x\A3A\addons\ase\...` lines. The only accepted error is the vanilla `A3\modules_f\HC\data\scripts\hc.sqf` one, which comes from BIS.

## Before turning ASE on by default (D-13)

1. `Tools\ase_selftest\run_selftest.ps1` passes (204/204) and `cargo test` in `extensions\ase_llm` passes (6/6).
2. Build with `buildAddons.ps1` (Arma closed) and pass the RPT gate with ASE on and off.
3. Work through the in-game checklists of Phases 1 to 7. Phase 8 is only needed if you use the advisor.
4. Play one session with everything on and debug logging on, then read the `ASE` lines in the server RPT.
5. Then switch `A3U_ASE_enabled` to default true in `fn_settings.sqf`.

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

---

## Phase 3: HEAT, tiers, HQ narrowing, rung 5

### Automated (`run_selftest.ps1`), last result 111/111 PASS (Phases 1-3)
- Tier thresholds and the 5-point hysteresis.
- HEAT per incident (`KILL_VEH` sev 2 = +8), and `heatGain` scaling.
- Tier-rise events 1→2→3.
- The Lockdown marker list is published on entering tier 3 and withdrawn on leaving it.
- `debugSet heat` moves the tier at once.
- Decay: one half-life halves HEAT, and `dt` is capped at 120 s.
- HQ search: the centroid, the weight and the radius formula, the weighted move, and sides kept separate.
- Hunt: knowledge rises at about 0.0189 per minute with the HQ 200 m from the centre. It does not rise when the HQ is outside the circle, or below tier 4.
- Planner:
  - Tier 0 caps at rung 2 (`heat tier 0 caps at rung 2`).
  - HEAT off removes the cap.
  - Tier 2 multiplies the score by 1.25.
  - At Alert, a 0.06-score town gunfire still gets police.
- Rung 5:
  - It is offered first in Hunt with the HQ in the circle, and sets `A3A_curHQInfoOcc` to 1.
  - Its cooldown, an HQ outside the circle, or an HQ already known all block it.
- Save/load: HEAT 65 comes back as tier 3 and the lockdown list is republished. The HQ search survives.
- **Not covered automatically:** the client-side checkpoint roll, the player hint, and an upstream HQ attack actually following rung 5.

### In-game checklist
As for Phase 2: ASE enabled, debug logging, a scratch save, LOCAL EXEC snippets. `[] remoteExec ["A3U_ASE_fnc_debugDump", 2];` now shows `tier=`, the HQ knowledge, the `hqRaid` cooldown and the lockdown marker count. Region ids come from the dump.

| # | Do | Expect |
|---|---|---|
| 3.1 | Kill 3 or 4 enemy soldiers in one area | The region's `heat` rises by about 2 per kill (dump). Within the half-life it decays: about −2% per minute at 30 min. |
| 3.2 | Tiers. `["heat","<region>",65] call A3U_ASE_fnc_debugSet;` | RPT: `ASE HEAT: region <region> tier Routine -> Lockdown (heat 65.0)`. The dump shows `tier=3` and the lockdown markers rise from 0. |
| 3.3 | Checkpoint lockdown. With 3.2 active, drive undercover through a roadblock in that region several times, then compare with a Routine region | Detection at roadblocks is noticeably more frequent: the roll is `aggro + tierWar×10 + 20` instead of without the +20. On your client, `A3U_ASE_lockdownMarkers` lists the region's markers (debug console, local). |
| 3.4 | Tier 0 cap. `["heat","*",0] call A3U_ASE_fnc_debugSet; ["cooldowns","*",0] call A3U_ASE_fnc_debugSet;`, then run snippet 2.4 again | You get `rung 2` and not rung 4, with `rung 4: heat tier 0 caps at rung 2` in the debug log. *Note:* the snippet's own incidents add HEAT before planning, so the first couple of calls are at tier 0 and later ones may already be at a higher tier. |
| 3.5 | HQ narrowing. Near your HQ, run `for "_i" from 1 to 20 do { ["KILL_VEH", getPosATL player, Occupants, 2, "debug"] call A3U_ASE_fnc_reportIncident };` | The dump's `hqSearch occ` centre is near you, its radius shrinks, and the region reaches Hunt (tier 4). |
| 3.6 | Hunt gain. After 3.5, wait 2-3 minutes (the 60 s tick) | RPT: `ASE hunt: occ HQ knowledge a -> b`. The dump shows `HQ knowledge occ` rising, and only while `Synd_HQ` is inside the circle. Do 3.5 more than 6 km from the HQ and nothing rises. |
| 3.7 | Rung 5. Before 3.5, set `A3A_curHQInfoOcc = 0;` (SERVER EXEC) and enable the ladder | One incident in the burst logs `ASE response #N: rung 5 (HQ raid) ... HQ knowledge x -> 1`, alongside a normal rung 2-4 response. Later, upstream may launch an HQ attack (its own timing). Relocating the HQ resets knowledge as before. |
| 3.8 | Persistence. Set a region to 65 (3.2), save, reload | The region still has `heat≈65` (minus decay) and `tier=3`, and the lockdown list is republished. |
| 3.9 | HEAT off (Addon Options), then repeat 3.1 | HEAT doesn't change, and the ladder behaves exactly as in Phase 2 (no tier cap). |
| 3.10 | Notify on: Addon Options → Announce HEAT rises, then repeat 3.2 from 0 | Every player gets a hint: "Enemy security around <place> raised to Lockdown." |

---

## Phase 4: regional budgets

### Automated (`run_selftest.ps1`), last result 130/130 PASS (Phases 1-4)
- Weights: 8/6/4/2 summed per side, and the nominal income mirroring `aggressionUpdateLoop`.
- Ledgers:
  - A fresh start sets `wStart` and puts every ledger at 70% of its cap.
  - Income × dt, with dt capped at 120 s, and the income multiplier.
  - Clamping to the cap, and a rebel capture lowering the cap and cutting the ledger.
- Charging:
  - A support spend is charged once, to its caller region and the right side.
  - The ledger floors at 0.
  - Init marks old spends without charging them.
- `spendMul`: 0.5 drained, 1.2 full, 0.99 at 70%, the minimum in a region with no infrastructure, and exactly 1 with budgets or the master switch off.
- **Real `A3A_fnc_maxDefenceSpend`:** drained ×0.5, full ×1.2, and the master switch off gives the unmodified value. The test stands in one support marker, because supports are only set up at campaign start.
- Planner:
  - A drained region refuses rungs with `region budget`.
  - A funded region gets rung 4.
  - With budgets off, the ledger is ignored.
  - A reserved response holds its cost until it is released.
- The tick accrues ledgers, and they freeze with the flag off.
- Save/load keeps ledgers and `wStart`; init does not cut a loaded ledger.
- **Not covered automatically:** real upstream supports being smaller in a drained region during play, and ASE dispatch releasing its hold.

### In-game checklist
Same setup as Phase 2. The dump's region line now shows `budget[occ inv]=[o,i] cap [..] inc/min [..] weight [..]`.

| # | Do | Expect |
|---|---|---|
| 4.1 | Start or load a campaign with ASE on, then run the dump | `wStart` is non-zero. Every region where the enemy holds bases has a cap above 0. On a new campaign the RPT has `ASE budgets: campaign start weight ...`. |
| 4.2 | Wait 2-3 minutes | The ledgers rise by about `inc/min` per minute, up to the cap. |
| 4.3 | Capture an outpost or airport | On the next tick, that region's `weight`, `inc/min` and `cap` drop: an airport removes 8 of the weight. |
| 4.4 | Drain a region: `["budget","<region>",[0,0]] call A3U_ASE_fnc_debugSet;`, then provoke an upstream support there by getting spotted and shooting | With debug logging on, the RPT has `ASE spendMul 0.50 ... region <region>`, and the response is visibly smaller or absent compared with 4.5. |
| 4.5 | Fill it: `["budget","<region>",[100000,0]] call A3U_ASE_fnc_debugSet;` (clamped to the cap on the next tick), then repeat | `spendMul` is about 1.20, and the response is at least as large as upstream's. |
| 4.6 | Ladder gate: drain a region, then run snippet 2.4 | No ASE response. The debug log has `rung 4: region budget`. |
| 4.7 | Charging: after any support is sent, run the dump | The caller region's ledger dropped by its cost. The RPT debug log has `ASE budget: spend N charged to region ...`. |
| 4.8 | Save, reload and dump | The ledgers and `wStart` are unchanged. |
| 4.9 | Turn budgets off (Addon Options), then repeat 4.4 | No `spendMul` lines appear, the ledgers freeze, and support behaves exactly as upstream. |

---

## Phase 5: stealth, bodies, town gunfire, police sweeps

### Automated (`run_selftest.ps1`), last result 150/150 PASS (Phases 1-5)
- **Quiet test:** a real MX with `muzzle_snds_H` (audibleFire 0.04) and no witness gives a quiet kill. It is not quiet with a witness within 6 m, with no suppressor, with an unarmed victim, or with a non-rebel killer.
- **Server kill pass:**
  - Stealth on: it is deferred by 2 s, a tagged body raises nothing, and an untagged body raises `KILL_INF` after the delay.
  - Stealth off: it runs immediately.
- **Real upstream `A3A_fnc_enemyUnitKilledEH`:** a quiet kill gives a tracked body, `QUIET_KILL` and the tag. The hook condition is false with the master switch off.
- **Body scan:**
  - A body nobody can see stays hidden.
  - A soldier 12 m away finds it, giving `BODY_FOUND` and resolving the body.
  - Timed-out and deleted bodies count as never found.
  - The 40-body cap holds.
- **Town gunfire:** `GUNFIRE_TOWN` for an Occupant town, throttled per town. Enemy firers are ignored, and so is everything with the police flag off.
- **Police judgement:**
  - Continue, then a quiet ending (HEAT −5), then closed.
  - Rebels found or police lost escalate (HEAT +5).
  - Evidence of 2 + 1 escalates.
  - Escalation with an empty defence pool is refused.
- **Not covered automatically:** the deferred aggression and city support, the finder's `AIreactOnKill`, and the police waypoints and driving (these need a running campaign).

### In-game checklist
Same setup as Phase 2. Use debug logging and dump with `[] remoteExec ["A3U_ASE_fnc_debugDump", 2];`. The dump now shows the tracked bodies and the judged police sweeps.

| # | Do | Expect |
|---|---|---|
| 5.1 | With a suppressed rifle, kill a lone sentry from cover (nobody else within 35 m can see you or him) | No support call or artillery follows, and you stay undercover if you were. The dump lists one tracked body, and the RPT has `ASE stealth: quiet kill`. |
| 5.2 | Same, but unsuppressed, or with his buddy watching | The normal upstream reaction, and the dump shows no body. |
| 5.3 | After 5.1, let a patrol walk within sight of the body, or wait for one | `ASE stealth: body found ... by <class>`. A `BODY_FOUND` incident follows. The finder's group calls support against you, and aggression rises a little. |
| 5.4 | After 5.1, hide nearby for 30+ min (or set `A3U_ASE_bodyTimeout` to 5) | The body drops as "never found". There is no aggression and no reaction. |
| 5.5 | Fire a few shots near civilians in an enemy-held town | `GUNFIRE_TOWN` appears in the dump, at most once a minute per town. With the ladder on, a police car comes (rung 1). |
| 5.6 | Let the police arrive | The RPT has `ASE police ...: sweeping for 360 s`, and the police search around the spot on foot and by car. |
| 5.7 | Stay hidden far away during the sweep | After about 6 min: `sweep found nothing ... standing down`. The police return to base, and the region's HEAT drops by 5. |
| 5.8 | Let the police see you, or shoot one | `sweep escalates (rebels found)` or `(police lost)`, then `ASE response #N: rung 3` (if affordable) and HEAT +5. |
| 5.9 | Evidence: make 2 quiet kills whose bodies are found near a town, then trigger police there | `sweep escalates (evidence N)`. |
| 5.10 | Turn stealth off (Addon Options), then repeat 5.1 | The normal upstream reaction, and no body is tracked. |

---

## Phase 6: domains and doctrine

### Automated (`run_selftest.ps1`), last result 170/170 PASS (Phases 1-6)
- **Feeding:** `AMBUSH`, `KILL_POLICE`, `INFRA_LOST` of a factory and of an outpost feed Asymmetric 8, COIN 4, Logistics 10 and Base 10. `A3U_ASE_domainGain` 2 doubles a feed.
- **Levels:** the 25 / 50 / 75 thresholds with hysteresis 10.
- **Tick:** a 90 min half-life decay, the level change, the `A3U_ASE_doctrine` event, the published map read back by `fn_doctrineAt`, the minimum dwell holding a level, and the global score as the mean of the top three regions.
- **COIN:** L2 turns a below-threshold town incident into police; L3 puts the region into the checkpoint list with HEAT off, and the list is withdrawn with the level.
- **Asymmetric L3:** an ambush adds the nearest marker to the `killZones` of the 4 nearby bases.
- **Air L2:** fires on an aircraft loss with a known origin (the record carries the origin) and arms its cooldown.
- **Kill pass:** the explosive watch installs on a local vehicle; a tagged vehicle gives `EXPLOSIVE`, a tagged convoy vehicle `CONVOY_HIT` + `EXPLOSIVE`; a dead detachment soldier counts as base assault.
- **Persistence and the flag:** doctrine survives save and load and is republished at init. With the flag off nothing is fed, nothing decays, nothing is published and `fn_doctrineAt` returns zeros.
- **Skipped at the setup screen:** the detachment spawn (T530-T532) needs the faction data, which only exists in a running campaign.
- **Not covered automatically:** the actual spawns and AI behaviour of every effect: detachments, escorts, snipers, SEAD and indirect fire, aircraft height, the `Dammaged` tag from a real mine.

### In-game checklist
Same setup as Phase 2. Doctrine levels are set directly with `debugSet`; `regionId` is a region from the dump (an airport or military base marker), and the five numbers are `[air, logistics, base, coin, asym]`.

```sqf
["doctrine", "<regionId>", [0, 0, 3, 0, 0]] remoteExec ["A3U_ASE_fnc_debugSet", 2];
["globalDoctrine", "", [1, 0, 0, 0, 0]] remoteExec ["A3U_ASE_fnc_debugSet", 2];
[] remoteExec ["A3U_ASE_fnc_debugDump", 2];
```

| # | Do | Expect |
|---|---|---|
| 6.1 | Base 3 in a region, then approach one of its outposts until it spawns | `ASE doctrine: 3 detachment group(s) added at <outpost>`; three extra groups patrol it. Leave until it despawns: the groups are gone (dump: no detachments). |
| 6.2 | Base 3, with a headless client connected | Same as 6.1; the RPT line is in the HC's log. |
| 6.3 | Logistics 3, approach a roadblock in that region | One extra fireteam at the roadblock. |
| 6.4 | Logistics 2 in the origin region of a convoy mission | The convoy has 2 more escort vehicles than usual. |
| 6.5 | Global Air 1, then watch an enemy helicopter spawn | It flies noticeably higher (about 150 m). |
| 6.6 | Air 3 in a region, then shoot down an aircraft there | `ASE doctrine Air L3: SEAD at ...`: CAS or mortar comes to your firing position within a few minutes. |
| 6.7 | COIN 1, shoot near civilians in an enemy town | `COIN L1: sniper pair from ... to overwatch ...`; a sniper pair moves to high ground near the town. |
| 6.8 | Asym 1, ambush a convoy or patrol (or kill a vehicle with a mine) | `Asym L1: indirect fire at ...`. |
| 6.9 | Destroy an enemy car with a mine or satchel | The dump's last incident is `EXPLOSIVE`, not `KILL_VEH`. |
| 6.10 | Asym 2, fly a rebel UAV over that region | `Asym L2: rebel UAV ... revealed to N groups`; enemy AA engages it. |
| 6.11 | Asym 3, ambush in that region | `Asym L3: ... added to the killZones`; later convoys avoid that base pair. |
| 6.12 | Real play: lose an outpost, then wait 10+ min | The region's Base domain is 10+ and the dump shows it decaying. |
| 6.13 | Turn the domains flag off | Nothing above happens, and the convoy escort count is normal. |

---

## Phase 7: FPS-scaled patrols and auto-QRF

### Automated (`run_selftest.ps1`), last result 186/186 PASS (Phases 1-7)
- **Tiers:** thresholds 35 / 25 with hysteresis 3, both directions.
- **Update:** low FPS gives DYNAMIC, publishes 0.3 and raises the event; a tier holds 60 s, then recovers to FULL (1); the worst headless client sets the effective FPS; a report older than 60 s is dropped.
- **Scaling:** ×0.3 with a minimum of 1 (0 stays 0); the road patrol hard cap of 8; counts unchanged with the flag off.
- **Auto-QRF decisions:** a despawned base never calls; an empty garrison makes the nearest site critical and stores lossFrac 1; a full garrison is not critical; the cooldown, the TROOPS dedupe, an empty ledger, and a loss far from any site all refuse; nothing runs with the flag off.
- **Not covered automatically:** the dispatched QRF itself (`createSupport` needs a running campaign), the recent-damage test, the two upstream hooks spawning fewer patrols, and real FPS from a headless client.

### In-game checklist
Same setup as Phase 2. The dump's `perf:` line shows the tier, the effective FPS, each HC's FPS, the multiplier and the auto-QRF cooldowns.

| # | Do | Expect |
|---|---|---|
| 7.1 | Server console: `A3U_ASE_fpsForce = 20;` and wait about 1 min | `ASE perf: tier FULL -> DYNAMIC`; the dump shows multiplier 0.3. |
| 7.2 | Then approach an enemy outpost until it spawns | Noticeably fewer patrol groups than usual (about a third, at least one). |
| 7.3 | `A3U_ASE_fpsForce = 30;`, later `A3U_ASE_fpsForce = nil;` | `DYNAMIC -> REDUCED` after the 60 s minimum (30 is above 25 + 3), multiplier 0.6. With `nil`, back to FULL once the smoothed FPS is above 38. |
| 7.4 | With a headless client, check the dump | The HC appears in `HCs` with its FPS; the effective FPS is the lower of the two. |
| 7.5 | Over an hour at DYNAMIC | At most `round(3 × playerScale × 0.3)` road patrols (watch `AAFpatrols`). |
| 7.6 | Assault an outpost and kill about half its garrison | `ASE auto-QRF: <outpost> critical (loss 0.4x ...) -> <support>`; a 2-vehicle QRF arrives at your position. |
| 7.7 | Keep fighting there | No second auto-QRF for 15 min (`cooldown` in the log), and none while another QRF is already coming (`already coming`). |
| 7.8 | Destroy a roadblock's vehicles and static | The roadblock calls an auto-QRF once its recent damage reaches 60. |
| 7.9 | Turn `perfPatrols` and `autoQRF` off | Patrol counts as upstream; no auto-QRF lines. |

---

## Phase 8: LLM advisor

### Automated
- **`cargo test`** in `extensions/ase_llm` (6/6): the answer parser (valid, fenced, invalid shapes, invented or odd ids, bad confidence or rank), the key file reader, key scrubbing, and the commands without a key.
- **`run_selftest.ps1`**, last result 204/204 PASS (Phases 1-8). The runner copies the built DLL into the test server mod and runs it in test mode.
  - The prompt lists the options and the default.
  - Validation: another offered option is taken (rung, hold and duration updated); an option that was not offered, or is no longer affordable, is refused; a timeout gives the default and a later reply is dropped; malformed or unknown callbacks change nothing.
  - Without a key the advisor declines and the plan is dispatched at once.
  - The real asynchronous loop through `ExtensionCallback`: a choice is applied in about 0.4 s; an extension error, invalid output, an invented option and no answer (timeout) each give the default.
  - The per-region interval, the hourly limit, a single option, and the flag off each skip the advisor.
- **Not covered automatically:** a real OpenRouter call, and a dedicated server with BattlEye on.

### In-game checklist
Only once the advisor is unlocked (`A3U_ASE_llmUnlocked = true`, LLM.md). Build the DLL (`extensions\ase_llm\build.ps1`) and put `ase_llm_x64.dll` in the server's mod folder. Set the key (LLM.md), turn on `A3U_ASE_llm`, the ladder and debug logging.

| # | Do | Expect |
|---|---|---|
| 8.1 | Start without the DLL, advisor on | One `Warning`: `the ase_llm extension is not loaded`; responses as before. |
| 8.2 | With the DLL, without a key | One `Warning`: `has no API key`; responses as before. |
| 8.3 | With DLL and key: provoke a response with two options (for example kill two vehicles near an outpost) | `ASE LLM: ase<N> asked for region ...`, then within a few seconds `ASE LLM: ase<N> KILL_VEH in <region> -> r<k> (default r<m>; chosen 0.xx)` or `agrees`, then `ASE response #N: rung k`. |
| 8.4 | Search the RPT and `%LOCALAPPDATA%\Arma 3` logs for your key | Not found anywhere. |
| 8.5 | Set the model to a nonexistent id | `error: "http 400 ..."`, the default is dispatched. |
| 8.6 | Unplug the network (or set `A3U_ASE_llmTimeout` to 2 with a slow model) | `timeout`, the default is dispatched; the game never stalls. |
| 8.7 | Several incidents in one region within 10 min | Only the first asks; the others dispatch at once. |
| 8.8 | Dedicated server with BattlEye on | `ASE LLM: extension 0.1.0 ready` in the server RPT (if not, note it in LLM.md). |
