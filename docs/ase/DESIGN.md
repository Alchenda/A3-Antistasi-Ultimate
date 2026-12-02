# Adaptive Strategy Engine (ASE): Design

Status: Phase 0 approved 2026-12-01 (Q1 = a, Q2 = yes, Q3 = yes). **Phases 1 (core framework), 2 (incidents and response ladder), 3 (HEAT, tiers, HQ narrowing, rung 5), 4 (regional budgets), 5 (stealth, bodies, police sweeps), 6 (domains and doctrine), 7 (FPS-scaled patrols, auto-QRF) and 8 (LLM advisor extension and bridge) are implemented, and Phase 9 (documentation) is done.** The runtime self-test passes 204/204 on a local dedicated server, and the extension's `cargo test` 6/6. The in-game checklists are in `TESTING.md` and still pending; until they pass, the master switch stays off by default (D-13). `README.md` is the entry point.
Branch: `feature/ase`, cut from `feature/ai-audit-implementation` because the fork's 12.4.x AI work lives there.

Paths are relative to `A3A/addons/`. Line numbers are as of commit `a6212ef39`.

---

## 1. Recon summary (what exists today)

| Area | Where | Key facts for ASE |
|---|---|---|
| Addon layout | `<addon>/{$PBOPREFIX$,config.cpp,script_component.hpp,CfgFunctions.hpp}` | `buildAddons.ps1` packs every folder in `addons/` automatically. Function files are `fn_<name>.sqf`. The CfgFunctions tag decides the prefix: core uses `A3A`, ultimate uses `A3U`. |
| Init order | `maps/*/initServer.sqf` → `core/functions/init/fn_initServer.sqf` | initVarCommon (which calls initVarUltimate) → initZones → wait for save data → initVarServer → loadServer → `CBA_EVENT_SERVER_INIT_DONE` (l.~320) → loop block (l.~324-335) |
| CBA settings | `ultimate/functions/cba/fn_settings.sqf`, called at preInit via `A3U_fnc_init` | Style is `["A3U_setting_x","SLIDER",title,["[Antistasi Ultimate]","Gameplay"],[min,max,def,dec],true,{...}] call CBA_fnc_addSetting` |
| Tunables | `core/functions/init/fn_initVarUltimate.sqf` | About 123 `A3U_*` constants. This is the maintainer's single-file tuning convention. |
| Event bus | `core/functions/Events/*` and `core/Includes/cba_events.hpp` | Wrappers: `A3A_fnc_addEventHandler` and `triggerLocal/Server/GlobalEvent`. Useful events: `SERVER_MARKER_CHANGE`, `SERVER_ENTITY_POSTMORTEM`, `SERVER_AGGROUPDATE_DONE` (every 60 s), `SERVER_SPAWN_LOCATION` (**local to the spawning machine, often an HC**), `SERVER_GAME_SAVE/LOAD`, `SERVER_GARBAGECLEAN_DONE`, `SERVER_INIT_AI_VEHICLE` |
| Save | `core/functions/Save/fn_saveLoop.sqf:19-20,594` and `fn_loadServer.sqf:10-27` | **Plugin channel**: `SERVER_GAME_SAVE` passes a hashmap that plugins write tagged keys into. It is stored as `saveDataPlugins`. On load, `SERVER_GAME_LOAD` hands it back. A pre-plugin save yields an empty map. No upstream save code needs editing. |
| Logging | `core/Includes/LogMacros.inc` | `Error/Warning/Info/Debug/Verbose_N` macros, gated by `LogLevel`. |
| Aggression | `core/functions/Base/fn_addAggression.sqf` and `fn_aggressionUpdateLoop.sqf` | Global per side. A decaying `[value, rate]` stack produces a 0-100 value and a level 1-5. |
| Enemy economy | `fn_aggressionUpdateLoop.sqf:57-110` and `fn_addEnemyResources.sqf` | Global attack and defence pools per side, filled once every 60 s. Every spend and refund goes through `A3A_fnc_addEnemyResources`. Income depends on aggression, `tierWar`, player count and whether the side holds an airport. It does **not** depend on regional infrastructure. |
| Supports and QRF | `core/functions/Supports/fn_requestSupport.sqf`, `fn_createSupport.sqf`, `fn_maxDefenceSpend.sqf` | 18 support types, falling into TARGET, TROOPS and AREA classes. Spend falls off over 1 h and 500 m. Groups have a per-group cooldown `A3A_canCallSupportAt`. There is no hard concurrency cap. |
| Incident input | `fn_addRecentDamage.sqf` and `fn_getRecentDamage.sqf` | Records short-lived positional damage (about 20 min, 300 m reads). This is the closest existing thing to "local heat". |
| HQ knowledge | `fn_requestSupport.sqf:34-46`, `fn_resourcecheck.sqf:219-222`, `fn_findAttackTargets.sqf:29` | `A3A_curHQInfoOcc/Inv` runs 0..1 and grows from support calls near the HQ. At ≥1 the HQ becomes a target for `chooseAttack`. |
| Kill handlers | `fn_enemyUnitKilledEH.sqf` (owner-local, server or HC) and `EntityKilled` at `fn_initServer.sqf:295` → `fn_vehKilledOrCaptured.sqf` (server) | The infantry kill handler always calls `AIreactOnKill`, which triggers support calls, artillery and recent damage. It has the victim, the killer and the victim's `markerX`, but no weapon or projectile. |
| Suppressor | `core/functions/init/fn_initClient.sqf:207-230` | Muzzle `ItemInfo type == 101` shortens the undercover break distance only. `A3U_suppressorRevealMul` is declared but never used. |
| Markers | `core/functions/init/fn_prepareMarkerArrays.sqf`, `fn_initZones.sqf:58-74` | `airportsX, milbases, outposts, seaports, factories, resourcesX, controlsX, citiesX`. Owner is `sidesX getVariable m`. **There is no existing region concept.** |
| Per-map config | `maps/*/mapInfo.hpp`, read through `A3A_fnc_getMapInfo` | Mission config overrides addon config. A new `ase_regions[]` array fits here. |
| Garrisons | `garrison getVariable m` (class strings that embed the tier), `fn_reinforcementsAI.sqf` (10 min), `scrt/Unit/fn_unit_getTiered.sqf` (already accepts `_forceTier`) | Tier follows the global `tierWar` only. |
| Patrols | `fn_AAFroadPatrol.sqf` (road, sea or air; cap `3*A3A_balancePlayerScale` at `fn_reinforcementsAI.sqf:133`), `scrt/Location/fn_location_createPatrols.sqf` (off-road base patrols), PATCOM | No FPS feedback anywhere. `diag_fps` is only logged. No dynamic simulation. |
| HC distribution | `core/functions/Base/fn_scheduler.sqf` | Runs a whole creator function on the least-loaded HC, so the groups it creates are local to that HC. Server code must `remoteExec` to `leader _group`. |
| Police | Templates `groupPolice*`, `unitPolice*`, `vehiclesPolice` | `createAttackForceLand` already supports `_troopType "Police"` and `"Specops"` (`fn_createAttackVehicle.sqf:47-48`). |
| Templates | `FactionGet`/`getOrDefault` | A missing key returns nil, so ASE must use `getOrDefault [k, []]`. Support types whose required key is `[]` are skipped (`fn_initSupports.sqf:69`). |
| GC | `core/functions/Base/fn_garbageCleaner.sqf` | Deletes `allDead` wholesale with no exclusions, then raises `SERVER_GARBAGECLEAN_DONE`. |
| Extensions | none | No `callExtension` anywhere. Rust `cargo 1.96` is installed on this machine. |
| Lint | `Tools/sqfvalidator/sqflint.py -d <dir>` | `sqf_validate.py` is a disabled stub. `buildAddons.ps1` packs but **does not compile SQF**. In 12.4.5 a clean build shipped broken SQF, so the RPT log is the real gate. |

---

## 2. Gap matrix

Legend: **E** = exists, **P** = partial, **M** = missing.

| # | Spec bullet | E/P/M | Existing refs | Notes and ASE plan |
|---|---|---|---|---|
| 1.0 | 5-domain engine: time-decayed score per domain (per region and global), doctrine shifts on thresholds, hysteresis | M | (aggression's hysteresis at `fn_calculateAggression.sqf:38-77` is the model) | New `domains` module (Phase 6). |
| 1.1 | Air: aircraft losses and rebel ground strikes → flight doctrine, UAV, SEAD | P | `A3A_airKills` (`fn_addRecentDamage.sqf:21`), SAM weighting (`fn_SUP_SAMAvailable.sqf`), `airspaceControl` | L1 raises flight altitude via an `INIT_AI_VEHICLE` listener. L2 adds a UAV recon support on incidents. L3 runs SEAD (CAS, then AIRSTRIKE, then artillery) against rebel AA. |
| 1.2 | Logistics: supply-line attacks and factory raids → heavier convoy armor, air escort, reinforced roadblocks | P | `killZones` route avoidance (`fn_findBasesForConvoy.sqf:17`); escort fixed by tier (`Missions/fn_convoy.sqf:117-137`) | L1 adds +1 escort vehicle (convoy mission hook). L2 adds an air escort (`AAFroadPatrol` AIR). L3 adds an extra group at roadblocks on spawn. |
| 1.3 | Base defense: assault intensity → garrison tier upgrade up to spec ops | P | Tier by global `tierWar` only (`fn_unit_getTiered.sqf`) | The regional doctrine level forces a tier via `_forceTier` on refill and spawn. L3 adds a `groupSpecOpsRandom` squad. |
| 1.4 | Patrols & COIN: town actions and tension → counter-snipers, search sweeps | P | Search state for QRF groups only (`fn_attackDrillAI.sqf`, `A3U_tacticalAI_searchSweep`) | L1 counter-sniper team (`groupTierSniper`, then `groupTierPatrolSniper`, then none). L2 sweep groups. L3 stricter checkpoint undercover rolls in the region. |
| 1.5 | Asymmetric: IEDs and ambushes → counter-drone, indirect fire. Concrete ambush heuristic | M | `mineSweep` is player-side only | Explosive-kill detection uses CfgAmmo `simulation`. The ambush heuristic is in §5.4. L1 indirect fire, L2 counter-drone (§5.6), L3 `killZones` injection. |
| 2.0 | Regional commands derived from markers, optional per-map override | M | — | §4.2. Anchors are airports and milbases with a nearest-anchor assignment. The override is a `mapInfo.hpp` `ase_regions[]`. |
| 2.1 | Per-region budget, income from airports, factories, bases and seaports it controls; captures reduce income | M | Global pools only | §4.4 regional ledger over the global defence pool. It stays inside the existing economy. |
| 2.2 | Threat-proportional responses: police → light patrol → heavy QRF → combined arms → HQ raid; each rung has a cost, cooldown and cap | P | `requestSupport` already scales spend by threat and location | §5.3 ladder. Rungs 3-5 call the existing `createSupport`/`requestSupport`/`attackHQ`. |
| 2.3 | LLM strategic integration (OpenRouter), deterministic fallback | M | No extension exists | Phase 8, `LLM.md`. |
| 3.0 | HEAT 0-100 per region, configurable decay | M | `recentDamage` is a 300 m, 20 min value. Aggression is global. | §4.3. |
| 3.1 | Escalation tiers: routine → targeted ambushes → lockdowns → HQ discovery | M | — | §5.5. |
| 3.2 | HQ discovery narrowing, linked to the existing HQ-knowledge mechanic | P | `A3A_curHQInfoOcc/Inv` | ASE keeps a search centroid and radius per side and **feeds** `A3A_curHQInfo*` (§5.5). It does not replace it. |
| 3.3 | Persist HEAT, budgets, base casualty state | M | Plugin save channel exists | §6. |
| 4.1 | Suppressed kills raise no map-wide alert until the body is found. Detection by muzzle and config audibility. | M | Undercover-only suppressor check (`fn_initClient.sqf:218`) | §5.2. The hook gates `AIreactOnKill` and the aggression bump. |
| 4.2 | Enemies within a configurable radius may still notice | M | — | Notice radius plus a `checkVisibility` test. |
| 4.3 | Track bodies of undetected kills, capped and integrated with the GC | M | GC deletes `allDead` | Ring buffer capped at `A3U_ASE_bodyCap` (30). Purged on `GARBAGECLEAN_DONE` and on despawn. The GC is not edited (D-12). |
| 4.4 | Patrol line of sight to a body raises an incident at its position | M | — | Throttled discovery loop (10 s, at most 30 bodies). |
| 4.5 | Gunfire in civilian areas brings local police first | M | Civilians only panic (`patcom/.../fn_civilianFiredNearEH.sqf`) | Town-gunfire incident; ladder rung 1 is police. |
| 4.6 | Time-boxed forensic sweep | M | — | §5.7. |
| 4.7 | Escalate to military on rebels found, casualties or evidence | M | — | §5.7. |
| 5.1 | Ambient ground, wilderness and air patrol density scales with smoothed server and HC FPS | M | `diag_fps` is only logged (`fn_logPerformance.sqf:34`) | §5.8. "Wilderness" means the existing off-road base patrols (D-9). |
| 5.2 | Three-tier simulation distance | M | Manual `enableSimulationGlobal` in `fn_distance.sqf` | FULL / REDUCED / DYNAMIC (§5.8). |
| 5.3 | Hysteresis and hard caps | M | `A3U_maxActiveAISoft` soft cap (off) | §5.8. |
| 5.4 | Bases and checkpoints at critical damage auto-dispatch a QRF (cooldown, budget) | P | `fn_garrisonMutualSupport.sqf` moves existing squads. Kill-driven `requestSupport` exists. | §5.9. Roadblock units have no `markerX`, so ASE uses `getRecentDamage` at the marker. |
| 6 | Everything configurable via CBA | P | ~20 A3U CBA settings exist | `SETTINGS.md`. See **Q1**. |
| X1 | Feature flag per system; all off means upstream behaviour | — | — | §7. |
| X2 | Debug toggle and server state dump | P | Log macros only | `A3U_ASE_fnc_debugDump` (Phase 1). |

**Outcome (Phases 1-8).** Every row is implemented. These are the deviations from the plan above, each with its decision:
- **1.1 Air L2** reveals the shooters to nearby groups; upstream has no UAV support (D-53).
- **1.2 Logistics L2** is a second ground escort, not an air escort (D-59).
- **1.3 Base** adds detachment groups at a spawning base instead of a garrison tier floor (D-50).
- **1.5 Asymmetric L2** counter-drone is reveal-only (D-54). Explosive detection covers vehicles only (D-55).
- **4.3 Bodies:** the cap is 40 (`ASE_BODY_CAP`). A body the GC deletes counts as never found, so the GC needs no hook (D-12, D-45).
- **5.2 Simulation:** the DYNAMIC tier lowers patrol counts but does not switch on the engine's dynamic simulation (D-60).
- **2.3 LLM:** the key file sits in the server's working directory, not next to the DLL (D-67).

---

## 3. Architecture

```
A3A/addons/ase/                       new addon, CfgPatches A3A_ase, requires A3A_core + A3A_ultimate
  config.cpp  CfgFunctions.hpp  CfgEventHandlers.hpp  script_component.hpp  $PBOPREFIX$
  XEH_preInit.sqf        registers the CBA settings
  XEH_postInit.sqf       server: init core; HC: start the FPS reporter and SPAWN_LOCATION relay
  functions/
    core/      fn_preInit, fn_postInit, fn_settings, fn_init, fn_startSystems, fn_tick, fn_regionBuild, fn_regionOf, fn_regionDefaults,
               fn_raise, fn_onGameLoad, fn_onGameSave, fn_migrate, fn_applySaved, fn_serialize        (debug/: fn_debugDump, fn_debugSet)
    incident/  fn_reportIncident (the single entry point), fn_incidentTypes, fn_onEntityKilled (classifier), fn_onMarkerChange,
               fn_ambushCheck, fn_baseAssaultCheck
    heat/      fn_heatAdd, fn_heatTick, fn_heatTierOf, fn_heatSetTier, fn_publishLockdown
    budget/    fn_budgetWeights, fn_budgetIncome, fn_budgetTick, fn_budgetSync, fn_budgetAvailable, fn_spendMul
    response/  fn_planResponse (deterministic), fn_reserveResponse, fn_dispatch, fn_rungPolice + fn_policeRoutine (HC),
               fn_rungQRF (rungs 2-4), fn_rungArea (rung 4)        fn_rungHQRaid (rung 5)
    stealth/   fn_isQuietKill, fn_onQuietKill, fn_bodyScan, fn_bodyResolve, fn_onCivFiredNear
               (police sweep: response/fn_policeRoutine, fn_policeEvaluate, fn_policeEscalate)
    domains/   fn_domainAdd, fn_domainTick, fn_doctrineLevelOf, fn_doctrinePublish, fn_doctrineAt (any machine), fn_doctrineReact,
               fn_doctrineSEAD, fn_counterDrone, fn_coinSniper + fn_coinSniperRoutine (HC), fn_onLocationSpawn + fn_spawnExtras (server/HC),
               fn_onAIVehicle, fn_watchExplosive (vehicle owner)
    perf/      fn_fpsSample (server + HC), fn_fpsReport, fn_perfTierOf, fn_perfUpdate, fn_perfPublish, fn_patrolScale (any machine),
               fn_baseCritCheck (auto-QRF)
    llm/       fn_llmInit (probe once), fn_llmPrompt, fn_llmRequest, fn_llmCallback (ExtensionCallback), fn_llmResolve (validate + dispatch)
extensions/ase_llm/                   Rust arma-rs crate (Phase 8), built separately with build.ps1 (LLM.md)
```

- **Function prefix:** `A3U_ASE_fnc_*` (CfgFunctions `class A3U_ASE`). Globals use `A3U_ASE_*`, matching the fork's `A3U_` namespace.
- **State:** a single server-only hashmap `A3U_ASE_state`. It is never `publicVariable`d. Clients only ever receive notifications (hints for HEAT tier changes, behind a setting) and three derived values: `A3U_ASE_lockdownMarkers` (D-32), the doctrine map `A3U_ASE_doctrinePub` (D-52) and the patrol multiplier `A3U_ASE_patrolMul` (D-61).
- **Event bus:** ASE-internal CBA *local* server events: `A3U_ASE_incident`, `A3U_ASE_heatTier`, `A3U_ASE_doctrine`, `A3U_ASE_response`. They are raised with `A3A_fnc_triggerLocalEvent` and subscribed with `A3A_fnc_addEventHandler`. HCs forward to the server with `A3A_fnc_triggerServerEvent`.
- **Ticks:** only one ASE loop owns time. It subscribes to `CBA_EVENT_SERVER_AGGROUPDATE_DONE`, which already runs every 60 s and pauses when no players are present. The HEAT, budget and domain decay run there. Faster work uses `CBA_fnc_waitAndExecute` chains with explicit periods: the body scan every 10 s and the FPS sample every 5 s. There are no per-frame handlers.

---

## 4. Data model

All state is server-only. "Saved" means it is written under the `A3U_ASE_state` plugin key.

| State | Shape | Owner | Saved? | Bound |
|---|---|---|---|---|
| `regions` | hashmap regionId → region hashmap | server | yes (per-region values, §6) | number of anchors (≈4-12) |
| `markerRegion` | hashmap marker → regionId | server | **no**, rebuilt at init. A fingerprint is saved. | number of markers |
| region.`heat` | number 0..100 | server | yes | clamped |
| region.`budget` | `[occ, inv]` numbers | server | yes | 0 to its cap (4.4). `budgetCap`, `budgetIncome` and `budgetWeight` are transient and recomputed every tick |
| region.`domains` | 5 numbers ≥0 | server | yes | exponential decay, clamped at 100 |
| region.`doctrine` | 5 ints 0..3 | server | yes | — |
| region.`baseDamage` | hashmap marker → `[lossFrac, lastTime]` | server | yes, only for unspawned markers. Entries with `lossFrac` ≥ 0.05 are saved. | number of markers |
| region.`cooldowns` | hashmap rung → serverTime | server | **no**, reset on load (D-7) | 6 |
| `globalDomains` / `globalDoctrine` | 5 numbers / 5 ints | server | yes | — |
| `hqSearch` | per side `[centroidXY, radius, weight]` | server | yes | fixed size |
| `incidents` | ring buffer of incident records (4.1) | server | **no** (D-8) | `ASE_INCIDENT_CAP` = 50 |
| `bodies` | ring buffer of `[body, side, pos, t, killer, deferred]` | server | **no**: bodies are not saved by Antistasi either | `ASE_BODY_CAP` = 40 |
| `activeResponses` | array of `[id, rung, regionId, side, pos, ref, endTime, budgetHold]` | server | **no**: in-flight responses are discarded, as upstream supports are | `A3U_ASE_maxConcurrent` (global) and per region |
| `fps` | `[serverEMA, hcOwner → [EMA, t], tier, tierSince, effectiveFps]` | server | no | number of HCs |
| `baseQRF` / `lastCrit` | marker → cooldown end / last auto-QRF decision `[site, reason]` | server | no | number of markers |
| `llm` | hashmap: `pending` id → `[entry, record, options, default]`, `calls` (times in the last hour), `last` region → time, `lastDecision` | server | no | pending ≤ 4 (extension limit) |

### 4.1 Incident record (event payload)
As implemented (Phase 2, index 8 added in Phase 6): `[serverTime, type, pos2D, enemySide, severity 0..5, value, regionId, source, origin2D]`. `origin2D` is where the rebel fired from (the killer's position for kills, `[]` otherwise); Air doctrine aims at it. For `INFRA_LOST` the `source` is the captured marker. `value` comes from the type table in `fn_incidentTypes.sqf`, which also holds each type's HEAT base (used from Phase 3) and whether it is town/policing business. `ASE_EVENT_INCIDENT` carries `[record]`.

Types: `KILL_INF`, `KILL_VEH`, `KILL_AIR`, `KILL_CIV`, `KILL_POLICE`, `QUIET_KILL`, `BODY_FOUND`, `GUNFIRE_TOWN`, `CONVOY_HIT`, `INFRA_LOST` (marker change), `BASE_ASSAULT`, `EXPLOSIVE`, `AMBUSH`, `AIR_STRIKE`.

### 4.2 Region model
- **Anchors:** every `airportsX` + `milbases` marker. If there are fewer than 2, outposts are added, picking the ones farthest apart, so every map gets at least 2 regions.
- **Assignment:** every marker in `markersX` and `citiesX` goes to the nearest anchor by 2D distance. Roadblocks created later (`fn_generateRoadblock.sqf`, rebel posts) are looked up lazily with the same rule.
- **Region ID:** the anchor marker name. Ownership changes do not move boundaries. A captured airport still anchors its region, and the region is then "held by rebels" with zero income.
- **Override:** optional `ase_regions[] = {{"Name", {"marker1", ...}}, ...};` in `maps/<map>/mapInfo.hpp`, also accepted from the mission `description.ext`. Markers it leaves unassigned fall back to nearest-anchor assignment.
- **Fingerprint:** the save stores the sorted list of region IDs. On load, IDs that no longer exist are dropped and logged, and new IDs start at defaults.

### 4.3 HEAT
As implemented in Phase 3 (`functions/heat/`):

- **Incident:** `heat += heatBase(type) × sev × A3U_ASE_heatGain`, clamped to 0-100. This is applied in `reportIncident` *before* the response is planned, so a burst of incidents raises the tier the planner sees. The heat bases live in `fn_incidentTypes.sqf`: a soldier kill gives 2, a vehicle 4, an ambush or captured infrastructure 10.
- **Decay:** in the 60 s tick, `heat *= 2^(-dt / halfLife)`. The half-life is `A3U_ASE_heatHalfLife`, 30 min by default.
  - `dt` is capped at 120 s, because the upstream tick pauses while no players are on, and that time should not count as decay (D-33).
- **Relation to aggression:** HEAT complements aggression rather than replacing it, and upstream aggression is untouched. With `A3U_ASE_heatFeedsAggression` on (default **off**), a region *rising* into tier 3 or 4 adds `[side, +5, 45 min]` aggression to the side whose incident caused it.
- **Persistence:** HEAT is saved. Tiers are not: they are re-derived from the saved HEAT at load.
- **HEAT flag off:** with `A3U_ASE_heat` off, no HEAT is added or decayed. The planner treats HEAT as 0 and ignores every tier rule, which is exactly the Phase 2 behaviour (D-29).

### 4.4 Regional budget (D-3)
As implemented in Phase 4 (`functions/budget/`). The **global defence pool remains the only real money.** Each region keeps a ledger per enemy side, which throttles spending in that region but never creates resources.

- **Weights:** `fn_budgetWeights` gives a region's weight for a side as `w = Σ weight(marker type)` over the infrastructure markers that side holds there. The weights reuse `fn_tierCheck.sqf`: airport 8, military base 6, seaport 4, and factory, resource or outpost 2. Towns and roadblocks count 0.
- **Campaign start:** `wStart` (saved) is the side's total weight the first time ASE sees the campaign. That is the real start for a new campaign; for an older save it is the moment ASE was first enabled.
  - At that moment every ledger of the side is set to 70% of its cap, where `spendMul` is about 1.0 (D-39).
  - `wStart` is set at init even while budgets are off, so it stays a true start value.
- **Relative share:** `rel = min(2, w × regionCount / wStart)`. A value of 1 means the average region at campaign start (D-36).
- **Income:** each 60 s tick adds `income_side × rel × A3U_ASE_budgetIncomeMul × dt/60`.
  - `income_side` is the side's nominal defence income per minute, mirroring the `_resRateDef` lines of upstream `fn_aggressionUpdateLoop` (D-35).
  - `dt` is capped at 120 s, as for HEAT (D-33).
- **Cap:** `A3U_ASE_budgetCapMul × income_side × rel × 100`, the same shape as upstream `_maxDef`. The average region can therefore bank about one full upstream defence pool.
  - A rebel capture lowers the region's `w`, so its income and its cap drop at once. A ledger above the new cap is cut to it.
- **Charging:** `fn_budgetSync` charges every real defence spend to the ledger of the region holding its caller position. It reads upstream `A3A_supportSpends`, which records every `createSupport` defence spend, the `markerChange` counterattack and ASE police.
  - Each entry is marked once by appending a 6th element (D-37).
  - Ledgers floor at 0 (D-38).
  - Sync runs in the tick, before each plan, and right after each ASE dispatch.
  - At init, existing entries are marked without being charged.
- **ASE responses:** a response must be affordable in **both** the global pool and the region ledger, the latter less the holds of reserved but not yet dispatched responses (`fn_budgetAvailable`, D-41). A refused rung reports `region budget`.
- **Upstream hook:** `fn_maxDefenceSpend` multiplies the ground location spend cap `_maxSpendLoc` by `A3U_ASE_fnc_spendMul [side, callerPos]`.
  - The multiplier is `linearConversion [0, cap, ledger, A3U_ASE_budgetMulMin (0.5), A3U_ASE_budgetMulMax (1.2), clamped]`. A region with no infrastructure of the side (cap 0) gets the minimum.
  - It applies to `requestSupport` and the `markerChange` counterattack. The `chooseAttack` defence estimate goes through the same function, so it applies there too.
  - The anti-air branch is untouched (D-40). The multiplier is exactly 1 while ASE or budgets are off.

---

## 5. Event flow and behaviours

### 5.1 Incident to response
```
[kill EH / EntityKilled / markerChange / civ FiredNear / body scan / ambush detector]
        │ (HC → server via triggerServerEvent)
        ▼
A3U_ASE_fnc_reportIncident ──► classify (type, severity, value, region)
        │                     ├─ push to incidents ring buffer
        │                     ├─ HEAT += f(type, sev)
        │                     ├─ domain scores += map(type)
        │                     ├─ hqSearch update
        │                     └─ ambushCheck / baseDamage update
        ▼
planResponse (deterministic) ─► legal, affordable option list + default
        │                       (optional LLM rank, async; default if late or invalid)
        ▼
dispatch(rung) ─► existing functions (createAttackForceLand "Police", createSupport QRFLAND/QRFAIR/MORTAR/CAS, attackHQ)
        ▼
activeResponses (+cooldown, +ledger charge) ─► completion: group dead, timeout, or support ended
```

### 5.2 Stealth: quiet kill (D-4, D-5)
As implemented in Phase 5 (`functions/stealth/`, flag `A3U_ASE_stealth`).

**Suppressed kill test** (`fn_isQuietKill`). It runs on the victim's owner (server or HC), inside the `fn_enemyUnitKilledEH` ASE hook. A kill is quiet when all of these hold:
1. **Victim:** an armed Occupant or Invader soldier, not a rival. Unarmed or surrendered victims are never quiet, so executions keep the upstream reaction (D-42).
2. **Killer:** a rebel on foot.
3. **Suppressor:** the killer's current weapon has a muzzle device whose `CfgWeapons >> muzzle >> ItemInfo >> AmmoCoef >> audibleFire` is ≤ `A3U_ASE_suppressedAudible` (0.3; vanilla suppressors are about 0.04). When `AmmoCoef` is missing, the fork's `ItemInfo type == 101` test (from `fn_initClient`) is used instead.
4. **No witness:** no other living, conscious unit of the victim's side within `A3U_ASE_noticeRadius` (35 m) has `checkVisibility` > 0.3 from its eyes to the victim or to the killer.

**What a quiet kill skips:**
- The hook skips `AIreactOnKill`, the captive strip, and, for armed victims, the city-support change and the aggression bump.
- It does **not** skip score, rating, garrison bookkeeping, resource accounting or `postmortem`.
- The owner sends `A3U_ASE_fnc_onQuietKill` to the server. That tags the body, tracks it as `[body, side, pos, killTime, killer, deferred]`, and raises `QUIET_KILL` (HEAT base 0.4, which is ×0.2 of a normal kill; value 0; not dispatched).

**Server-side kill pass:** while stealth is on, ASE's own `EntityKilled` handling of infantry killed by someone on foot runs `ASE_QUIET_DEFER` (2 s) late. A body tagged by then is ignored, so there is no `KILL_INF`, no ambush count and no base-assault count (D-43).

**Body scan** (`fn_bodyScan`, every 10 s, server). A tracked body is found when a living, conscious unit of its side within `A3U_ASE_bodySpotRadius` (120 m) has `checkVisibility` > 0.3 to the corpse's torso (`spine3`, D-44). The find (`fn_bodyResolve`):
- raises `BODY_FOUND` at the body (dispatched, and policing business, so a town gets police);
- applies the deferred upstream reaction: aggression `[side, 0.5, 45 min]` and city support `[-1, 1]`;
- runs upstream `A3A_fnc_AIreactOnKill` for the finder's group on its owner, giving recent damage, a support call against the killer, and local artillery (D-46).

**Cleanup:** bodies that are deleted (GC, despawn), older than `A3U_ASE_bodyTimeout` (30 min), or pushed out by the 40-body cap count as "never found". Nothing is applied for them (D-45). Tracked bodies are transient and are not saved (D-8).

### 5.3 Response ladder
As implemented in Phase 2 (`functions/response/`). Costs are multiples of `A3A_balanceVehicleCost` (V, about 110-200 depending on war tier) so they scale with upstream's economy (D-22). The numbers are macros in `ase/script_component.hpp`.

| Rung | Name | Mechanism (existing fn) | Threshold | Cost | Cooldown | Cap per region | Slot held |
|---|---|---|---|---|---|---|---|
| 0 | Log only | — | — | 0 | — | — | — |
| 1 | Police | `fn_rungPolice`: base from `availableBasesLand`, then `fn_policeRoutine` on the least-loaded HC via `A3A_fnc_scheduler`. It spawns one car with upstream `createAttackVehicle` (upstream QRF drive, dismount and search behaviour). Town context only, and needs `A3U_ASE_police`. Forensic sweep and escalation: 5.7. | 0.8 | 0.25 V | 5 min | 1 | 15 min |
| 2 | Light patrol | `createSupport "QRFLAND"` sized to 1 vehicle | 3 | 1 V | 8 min | 2 | 30 min |
| 3 | Heavy QRF | `createSupport "QRFLAND"` sized to 2 vehicles, falling back to `QRFAIR` | 6 | 2 V | 15 min | 1 | 45 min |
| 4 | Combined arms | 3-vehicle QRF (as rung 3) plus one AREA support: `MORTAR`, then `ARTILLERY`, then `HOWITZER` | 10 | 3.5 V | 25 min | 1 | 45 min |
| 5 | HQ raid | `fn_rungHQRaid`: sets `A3A_curHQInfo` to 1 so upstream `chooseAttack` may pick the HQ. ASE never spawns it (D-6). Tier 4 only, and additive (5.5, D-30) | 10 | 0 | 60 min | 1 per side | — |

- **Score:** `score = pressure × locMul × (1 + heat/100) × A3U_ASE_responseSensitivity`.
  - `pressure` is Σ `sev × value` over the same side's incidents within 500 m in the last 300 s, including the new one. Several kills escalate; a lone kill rarely does.
  - `locMul` is `0.6 +` the best friendly `A3A_supportMarkerTypes` defence multiplier within 1 km, falling off with distance. That is the same data and shape as upstream `maxDefenceSpend`, giving a range of 0.6-1.75.
  - Worked examples from the self-test: a lone infantry kill in the wild scores 0.6 (rung 0). A civilian killed in an occupant town scores 0.9 (rung 1). Nine vehicle kills score 22 (rung 4).
- **Town context:** the incident type is policing business (`KILL_CIV`, `KILL_POLICE`, `GUNFIRE_TOWN`, `BODY_FOUND`), or the position is inside a town not held by rebels.
- **Rung choice:** the highest rung that meets its threshold and is also off cooldown, under the region and global caps, affordable from the side's defence pool, and (for rungs ≥ 2) not deduped. A slot is reserved synchronously (cooldown plus an `activeResponses` placeholder) before the scheduled dispatch, so two incidents in one frame cannot both pass. If a mechanism fails, ASE steps down one rung (4 → 3 → 2; 2 never steps down to police). If nothing can be sent the slot is freed, but the cooldown stays (D-26).
- **Spending:** rungs 2-4 go through upstream `createSupport`, so the defence pool, `A3A_supportSpends` and `A3A_supportStrikes` are updated exactly as for upstream supports. The police rung does the same three updates itself, refunding if the spawn fails.
- **Dedupe:** rungs 2 and up are skipped when an upstream `TROOPS` strike of that side is already active within 500 m. ASE's own QRFs register such strikes too, so they also dedupe each other and upstream `requestSupport` QRFs.
- **Area-fire safety (rung 4):** this mirrors upstream `requestSupport`. There is no area fire with any friendly unit within 150 m, and Occupants never shell inside a town or near civilians. Without the area support, rung 4 still sends its QRF.
- **Global cap:** `A3U_ASE_maxConcurrent` (4). Slots expire at the 60 s tick once their hold time is up.
- **Not dispatched:** `INFRA_LOST` is recorded but never dispatched, because upstream `markerChange` owns the counter-attack (D-23).

### 5.4 Ambush heuristic (testable)
An `AMBUSH` incident fires when **all** of the following hold:
1. Within a `A3U_ASE_ambushWindow` (60 s) window, there are ≥ `A3U_ASE_ambushMinLosses` (3) enemy infantry casualties, or ≥ 2 vehicle losses, within 200 m of each other.
2. The victims were **not** garrison units: they have no `markerX`, or they died outside their marker's area. In other words they were convoy, patrol or QRF units in transit.
3. There was no prior incident within 300 m in the previous `A3U_ASE_ambushQuiet` (180 s). The first shot came without prior contact.

The ambush incident is raised once per cluster. It is debounced per 300 m cell for 5 min.

**Explosive kill:** the vehicle's HandleDamage records the last `_projectile`. The kill is explosive if that ammo's `CfgAmmo` `simulation` is `shotMine` or `shotDirectionalBomb`, or if it inherits `MineBase`, `PipeBombBase` or `TimeBombCore`. This is config-based, not classname-based.

### 5.5 HEAT escalation tiers
A tier is entered at its threshold and left only when HEAT falls 5 below it (hysteresis, D-28). A change raises `ASE_EVENT_HEATTIER [regionId, old, new]` and, with `A3U_ASE_heatNotify` on, a hint to players on a rise.

| Tier | HEAT | Behaviour (implemented in Phase 3 unless marked) |
|---|---|---|
| 0 Routine | <20 | Ladder at most rung 2 (rungs 3 and 4 refused). |
| 1 Alert | 20-40 | A town incident always gets at least police: rung 1's score threshold is waived. Police sweeps last ×1.5 (5.7). |
| 2 Targeted | 40-60 | The response score is ×1.25. (Police sweeps already come with every rung 1 response, 5.7; COIN L2 waives the rung 1 threshold the same way Alert does.) |
| 3 Lockdown | 60-80 | Undercover checkpoint rolls in the region get +20 points. `A3U_ASE_lockdownMarkers` lists every marker of every Lockdown-or-higher region, and is broadcast only when it changes; the `fn_goUndercover` hook reads it (D-32). COIN doctrine L3 adds its regions to the same list. The extra roadblock group comes from Logistics L3, not from the HEAT tier (D-58). |
| 4 Hunt | ≥80 | HQ discovery is active and rung 5 becomes legal. |

**HQ narrowing** (`fn_heatAdd`, `fn_heatTick`, D-31):
- **Search update:** every incident with heat flag on updates `hqSearch[side]`, a weight-accumulated centroid of incident positions.
  - Each incident's weight is `w_i = heatBase × sev / 4`.
  - The radius is `max(A3U_ASE_hqMinRadius, 6000 / sqrt(weight))`. Example: 4 soldier kills give a weight of 2 and a radius of about 4.2 km; a weight of 36 gives 1 km.
- **Memory:** weights decay at half the HEAT rate, because the enemy remembers longer than it worries. The radius widens again as the weight decays.
- **Hunt:** each tick, a side gains knowledge when the region holding its search centre is at tier 4 and `Synd_HQ` lies inside its circle.
  - The gain goes to `A3A_curHQInfoOcc/Inv`, the upstream variable, at `A3U_ASE_hqInfoGain × (1 − dist/radius)` per minute, up to 1.
  - The default gain is 0.02 per minute: about 50 minutes at the centre of the circle, against upstream's own −0.01 per resource check.
  - The existing HQ-attack choice (`fn_findAttackTargets`, at ≥ 1), upstream's decay, and its reset on HQ relocation (`fn_relocateHQObjects.sqf`) are all unchanged.

**Rung 5, HQ raid** (`fn_rungHQRaid`, D-30):
- **When it is legal:** the region is at tier 4, the score is at least 10, `Synd_HQ` is inside the side's search circle, the side doesn't already know the HQ (`A3A_curHQInfo` < 1), and the side's 60-minute cooldown is over.
- **What it does:** it sets `A3A_curHQInfo` to 1. Upstream then decides whether and when to attack the HQ, paying from its *attack* pool, so rung 5 costs no defence resources.
- **It adds, it doesn't replace:** it is applied instantly, the planner runs again, and the normal local response (rungs 1-4) is still dispatched.

### 5.6 Domain doctrine
As implemented in Phase 6 (flag `A3U_ASE_domains`).

- **Feeding** (`fn_domainAdd`, from `fn_reportIncident`): `score_d += weight × sev × A3U_ASE_domainGain`, clamped to 0..100.

  | Domain | Incident → weight |
  |---|---|
  | Air | `KILL_AIR` 8, `AIR_STRIKE` 5 |
  | Logistics | `CONVOY_HIT` 8, `INFRA_LOST` of a factory, resource or seaport 10 |
  | Base | `BASE_ASSAULT` 6, `INFRA_LOST` of an airport, military base or outpost 10 |
  | COIN | `GUNFIRE_TOWN` 2, `KILL_CIV` 4, `KILL_POLICE` 4, `BODY_FOUND` 3 |
  | Asymmetric | `AMBUSH` 8, `EXPLOSIVE` 6, `QUIET_KILL` 1 |

- **Decay and levels** (`fn_domainTick`, in the 60 s tick): scores halve every `A3U_ASE_domainHalfLife` (90 min), with dt capped at 120 s. Levels go up at `[25, 50, 75]` and come back down at the threshold minus `A3U_ASE_doctrineHyst` (10). A region keeps a level for at least `A3U_ASE_doctrineMinDwell` (10 min) before it changes again. Each change is logged and raises `ASE_EVENT_DOCTRINE [regionId or "global", domain, old, new]`.
- **Global doctrine:** per domain, the mean of the three highest region scores (D-51). It drives the effects that have no natural region (aircraft height) and the Air incident effects together with the region's own level.
- **Publishing** (`fn_doctrinePublish`, D-52): locations and convoys also spawn on headless clients, so the levels those spawns need are broadcast as `A3U_ASE_doctrinePub` (marker → levels, for regions with any level, plus `"#global"`). It is sent only on a change, and at init after a load. `fn_doctrineAt` reads it on any machine and returns zeros while the flag is off.
- **Application:** event-driven, at the spawn or incident it concerns. There is no doctrine loop apart from the counter-drone reveal in the tick.

| Domain | L1 | L2 | L3 |
|---|---|---|---|
| Air | Enemy aircraft fly higher: helicopters 150 m, planes 375 m, set on the owner at `INIT_AI_VEHICLE` (global level, D-56) | When an aircraft is lost, the rebels within 60 m of the firing position are revealed to the side's groups within 3 km; cooldown 5 min per side (D-53) | SEAD at the firing position: CAS, then AIRSTRIKE, then MORTAR via `createSupport`; cooldown 15 min per side; skipped with friendlies within 150 m |
| Logistics | +1 convoy escort vehicle (`fn_convoy` hook, origin's region) | +2 escort vehicles in total (D-59) | +1 fireteam at a spawning roadblock (`Control`) |
| Base | +1 military fireteam (forced tier 1) at a spawning airport, military base or outpost | +1 elite fireteam (forced tier 2) | +1 `groupSpecOpsRandom` group, else another elite fireteam |
| COIN | Counter-sniper pair (`groupTierSniper` → `groupTierPatrolSniper` → skip) from the nearest base within 2.5 km to `BIS_fnc_findOverwatch` ground near a town incident, for 15 min; cooldown 15 min per region; costs 0.3 × vehicle cost from the defence pool | A town incident always gets at least police (rung 1 threshold waived, as HEAT Alert) | Checkpoint strictness: the region joins `A3U_ASE_lockdownMarkers` |
| Asymmetric | Indirect fire on an `AMBUSH` or `EXPLOSIVE` spot through `fn_rungArea` (its friendly and town checks apply); cooldown 10 min per region | Counter-drone: each rebel UAV in the region is revealed to enemy groups within 2 km, every tick (reveal-only, D-54) | An `AMBUSH` adds the nearest marker to the upstream `killZones` of the side's bases within 5 km, so `fn_findBasesForConvoy` avoids the route |

- **Detachments** (`fn_onLocationSpawn` + `fn_spawnExtras`, D-50): the Base and Logistics L3 groups are spawned by ASE's own `SPAWN_LOCATION` handler on the machine that spawns the location (server or HC). They get the upstream unit init and a `Patrol_Defend` patrol, carry `A3U_ASE_extraMarker` instead of `markerX`, and are deleted when the location despawns. Their deaths count towards ASE's base-assault check, not towards the garrison.
- **Explosive detection** (`fn_onAIVehicle` + `fn_watchExplosive`, D-55): every enemy ground vehicle or boat gets a `Dammaged` handler on its owner. A hit by a mine, IED or charge (ammo simulation `shotMine`, `shotDirectionalBomb`, `shotBoundingMine`) tags it `A3U_ASE_explosive`. Its loss is then `EXPLOSIVE` instead of `KILL_VEH`; a mined convoy vehicle raises `CONVOY_HIT` plus a non-dispatching `EXPLOSIVE`.

### 5.7 Law enforcement (police phase)
As implemented in Phase 5 (flag `A3U_ASE_police`).

1. **Trigger:** policing incidents.
   - **`GUNFIRE_TOWN`:** comes from the ASE hook in patcom `fn_civilianFiredNearEH`, on the civilian's owner. The two `FiredNear` registrations now pass the firer (D-47). Only rebel firers are sent to the server. The server reports when the civilian stands in a town not held by rebels, at most once per town per `A3U_ASE_townGunfireCooldown` (60 s).
   - **Other policing types:** `KILL_CIV`, `KILL_POLICE` and `BODY_FOUND`, plus any incident inside an enemy-held town.
2. **Police:** ladder rung 1 (`fn_rungPolice`) sends one police car through upstream `createAttackVehicle`, with the cargo being `groupPoliceOfficers` if the faction has them, else the vehicle's normal crew. With no police, militia or light vehicle at all, the rung is unavailable and the planner's next legal rung applies.
3. **Sweep:** `fn_policeRoutine` runs on the police group's owner. Once a police unit is within 200 m of the incident, both groups get a cycle of 3 `SAD` waypoints within 150 m of it, for `A3U_ASE_sweepTime` (6 min). The sweep is ×1.5 in a region at HEAT Alert or higher, and capped at the response duration minus 2 min (D-49).
4. **Evaluation:** every 20 s the owner checks for rebels found (a police `knowsAbout` > 1.5 on a rebel within 200 m) and for police lost. It reports to the server's `fn_policeEvaluate`, which adds the **evidence** check (D-48): `2 × (BODY_FOUND + QUIET_KILL) + other incidents` of the side within 300 m in the last 30 min, against `A3U_ASE_evidenceThreshold` (3). Incident count stands in for shell casings.
5. **Outcome:** each sweep is judged once.
   - **Any hit:** escalates via `fn_policeEscalate` and adds HEAT +5. Escalation sends a rung 3 heavy QRF at the sweep position, or rung 2 if rung 3 cannot be afforded. The planner is bypassed, but the global cap, the defence pool and the region ledger still apply. The TROOPS dedupe is skipped, because the police's own strike would always match.
   - **Sweep ends with nothing found:** HEAT −5, and the police return to base.

### 5.8 FPS-scaled patrols
As implemented in Phase 7 (flag `A3U_ASE_perfPatrols`).

- **Samples** (`fn_fpsSample`): the server and every headless client sample `diag_fps` every 5 s into an EMA (α 0.2). A headless client reports its EMA to the server every 15 s (`fn_fpsReport`, keyed by client owner). `A3U_ASE_fpsForce` on the server replaces the sample, for testing.
- **Effective FPS** (`fn_perfUpdate`): `min(server EMA, worst HC EMA)`; HC reports older than 60 s are dropped.
- **Tiers** (`fn_perfTierOf`), with hysteresis `A3U_ASE_fpsHyst` (3) around each threshold and a 60 s minimum per tier:

  | Tier | Effective FPS | Patrol multiplier |
  |---|---|---|
  | FULL | ≥ `A3U_ASE_fpsReduced` (35) | 1.0 |
  | REDUCED | 25-35 | 0.6 |
  | DYNAMIC | < `A3U_ASE_fpsDynamic` (25) | 0.3 |

  A change is logged, raises `A3U_ASE_perfTier [old, new, fps]` and publishes `A3U_ASE_patrolMul` (D-61). DYNAMIC does not switch on the engine's dynamic simulation (D-60).
- **Applied at** (`fn_patrolScale`: `round(count × multiplier)`, at least 1 when the count was at least 1):
  - the road patrol cap `round(3 × playerScale)` in `fn_reinforcementsAI.sqf`, which is also capped at `A3U_ASE_maxAmbientPatrols` (8) while the flag is on (D-62);
  - the base patrol count in `fn_location_createPatrols.sqf`, on whichever machine spawns the location;
  - ASE's doctrine detachments (D-66).
- **Garrisons are not touched**: `fn_distance` keeps owning them.

### 5.9 Base and roadblock auto-QRF
As implemented in Phase 7 (flag `A3U_ASE_autoQRF`, `fn_baseCritCheck`).

- **When it is checked:** 2 s after every enemy loss caused by rebels (from ASE's kill pass), so upstream's garrison update and recent-damage entry for that kill have landed (D-64). There is no polling loop.
- **Site:** the victim's garrison marker if it is a military site (airport, military base, outpost, seaport, factory, resource), else the nearest such site or roadblock of the side within 300 m. It must be held by the side and spawned.
- **Critical:** `lossFrac ≥ A3U_ASE_baseCritLoss` (0.4) or `A3A_fnc_getRecentDamage(side, site, 300 m) ≥ A3U_ASE_baseCritDamage` (60).
  - `lossFrac = 1 − garrison units left / full garrison size` (`A3A_fnc_garrisonSize`, frontline bonus ignored, D-63). It is stored in the region's `baseDamage`.
  - Roadblocks have no counted garrison, so only the damage test applies to them.
- **Dispatch:** a 2-vehicle `QRFLAND`, else `QRFAIR`, through `createSupport` with the site as caller, so upstream spend tracking and the regional ledger see it. It is aimed at the attacker's position when that is within 600 m, else the site (D-65).
- **Refused when:** the per-site cooldown `A3U_ASE_baseQRFCooldown` (15 min) runs; an upstream TROOPS strike of the side is active within 500 m (the ladder, `requestSupport` or `markerChange` already sent troops); or, with budgets on, the region's ledger cannot pay. Every decision is recorded as `lastCrit [site, reason]` and logged.

---

## 6. Persistence

- **Channel:** `CBA_EVENT_SERVER_GAME_SAVE` writes `_saveData set ["A3U_ASE_state", <hashmap>]`. On load, `CBA_EVENT_SERVER_GAME_LOAD` stashes the blob, and ASE applies it after region build on `SERVER_INIT_DONE`. Zero upstream save files are touched.
- **Payload:** `{schemaVersion: 1, aseVersion, worldName, regionIds[], wStart[occ,inv], regions{id → {heat, budget, domains, doctrine, baseDamage}}, globalDomains, globalDoctrine, hqSearch}`.
- **Migration:** `fn_migrate` behaves as follows:
  - nil, or a pre-ASE save: defaults.
  - Older version: step functions `v1→v2→…`.
  - **Newer or unknown version, or a wrong type:** `Error` log, run on defaults, **and keep the raw blob untouched**. It is written back verbatim on the next save, so a downgrade-then-upgrade does not destroy the newer data (D-11).
  - Invalid individual fields are reset one by one with a `Warning`.
- **Discarded:** cooldowns, incidents, bodies, active responses, LLM state and FPS state.
- **Round-trip test:** in `TESTING.md` (Phase 1). Set known values with debug snippets, save, restart the mission, load, then `call A3U_ASE_fnc_debugDump` and diff. Also load an untouched 12.4.6 save and a hand-crafted `schemaVersion = 99` save.

---

## 7. Feature flags and settings plan

The master flag `A3U_ASE_enabled` and the per-system flags are listed below. With every flag off, the following holds:
- On the server, only the save and load handlers exist (they pass saved ASE data through untouched, D-11). No other ASE event handler, loop or tick starts.
- On a headless client, a `SPAWN_LOCATION` handler and the 5 s FPS timer are registered; both return at once while the master switch is off.
- Every upstream hook collapses to `if (A3U_ASE_x) then {...}`. That is a variable read with no side effects.
- `spendMul` returns 1.

| Flag | Default |
|---|---|
| `A3U_ASE_enabled` (master) | **false** until the in-game smoke test passes (D-13) |
| `_domains`, `_budgets`, `_heat`, `_stealth`, `_police`, `_perfPatrols`, `_autoQRF` | true (only effective while the master flag is on) |
| `_llm` | false |
| `_debug` | false |

CBA category: `["[Antistasi Ultimate] ASE", "<System>"]`. All settings are `isGlobal = true`, except that the API key is **not** a CBA setting (D-14). The full table is in `SETTINGS.md`. See **Q1** for how this interacts with the `fn_initVarUltimate.sqf` convention.

---

## 8. LLM integration (as implemented in Phase 8; full detail in LLM.md)

- **Extension:** `extensions/ase_llm`, Rust + `arma-rs` 1.13, `ureq` 2 (rustls), `serde_json`. Commands: `version`, `status` (`ok`/`nokey`), and `request [id, model, timeoutMs, maxTokens, promptJson]`, which returns `queued` at once. A worker thread calls OpenRouter and answers through `ExtensionCallback` (`ase_llm`, `result` `[id, choice, confidence, rank]` or `error` `[id, reason]`). At most 4 requests in flight.
- **Key:** read by the extension only, from `ASE_OPENROUTER_API_KEY`, the file named by `ASE_LLM_CONFIG`, or `ase_llm.toml` in the server's working directory (D-67). It never passes through SQF, a callback, the network to clients or the RPT; error texts are scrubbed of it.
- **Flow** (`fn_reportIncident` → `fn_llmRequest` → `fn_llmCallback` → `fn_llmResolve`): the planner's default is reserved first; the advisor is asked only when there are at least two legal options among rungs 1-4 (D-68, D-73). The response then waits for the reply or `A3U_ASE_llmTimeout` (8 s).
- **Prompt** (`fn_llmPrompt`): region, side, HEAT and tier, doctrine levels, region budget, defence pool, the incident and recent ones nearby, the options `{id: "r<rung>", rung, action, cost}` and the default id. The system prompt (in the extension) demands `{"choice","rank","confidence"}`.
- **Validation** (D-69): the extension checks the JSON schema strictly; SQF accepts the choice only if it is an offered id and still affordable now. A different rung updates the reserved entry (rung, duration, hold) and sets that rung's cooldown (D-72). Anything else dispatches the default and logs the reason. A reply after the timeout is dropped.
- **Limits:** one call per region per `A3U_ASE_llmInterval` (10 min), `A3U_ASE_llmMaxPerHour` (12), `A3U_ASE_llmMaxTokens` (200).
- **Missing pieces:** the DLL is probed once, on first use. No DLL (`""`) or no key (`nokey`) turns the advisor off for the session with one `Warning`.
- **BattlEye and signing:** server-only, unsigned DLL. The BattlEye client blocks it on a listen-server host; a dedicated server should load it (unverified, LLM.md).
- **Self-test mode** (D-70): with `ASE_LLM_TEST=1` in the server's environment, models `ase-test/...` answer locally, so the whole asynchronous loop is tested without network or key.

---

## 9. Upstream files touched (each hook marked `// ASE hook: <reason>`)

| File | Hook |
|---|---|
| `core/functions/EventHandler/fn_enemyUnitKilledEH.sqf` | Quiet-kill gate: `_aseQuiet` (false unless master + stealth + `fn_isQuietKill`) skips `AIreactOnKill`, the captive strip, and the armed-victim city-support/aggression; sends `onQuietKill`. Incident reporting does **not** need it (D-20). **Done, Phase 5.** |
| ~~`core/functions/CREATE/fn_vehKilledOrCaptured.sqf`~~ | Not needed: vehicle incidents come from ASE's own server `EntityKilled` EH (D-20). |
| ~~`core/functions/CREATE/fn_AIVEHinit.sqf`~~ | Not needed: explosive detection adds its own `Dammaged` handler from the `INIT_AI_VEHICLE` event (D-55). |
| `core/functions/Supports/fn_maxDefenceSpend.sqf` | `_maxSpendLoc *= A3U_ASE_fnc_spendMul`, ground branch only. Not called at all while the master switch is off. **Done, Phase 4.** |
| `core/functions/CREATE/fn_reinforcementsAI.sqf` | Road patrol cap through `A3U_ASE_fnc_patrolScale` (multiplier and hard cap; unchanged while ASE or `perfPatrols` is off). Base doctrine needs no hook here (D-50). **Done, Phase 7.** |
| `scrt/Location/fn_location_createPatrols.sqf` | `_patrolCount` through `A3U_ASE_fnc_patrolScale` (unchanged while ASE or `perfPatrols` is off). **Done, Phase 7.** |
| `patcom/functions/Civilian/fn_civilianFiredNearEH.sqf` + `fn_civilianInitEH.sqf` | The `FiredNear` lambdas pass the firer (optional 4th param). Rebel fire is sent to `A3U_ASE_fnc_onCivFiredNear` only while ASE is on. **Done, Phase 5.** |
| `core/functions/Undercover/fn_goUndercover.sqf` | Lockdown checkpoint roll: +20 when the base is in `A3U_ASE_lockdownMarkers`, which is never set while ASE is off. **Done, Phase 3.** |
| `core/functions/Missions/fn_convoy.sqf` | Tag convoy vehicles `A3U_ASE_convoy` (only while ASE is on) so a kill is `CONVOY_HIT`. **Done, Phase 2.** Logistics doctrine escorts: `_countX` + min(2, level) of the origin's region, read from the published doctrine map. **Done, Phase 6.** |
| `core/functions/init/fn_initVarUltimate.sqf` | Pointer comment only (Q1 = a). **Done, Phase 1.** |
| `core/functions/init/fn_initExtenderDetection.sqf` | `A3A_ase` added to the first-party ignore list (D-16). **Done, Phase 1.** |
| `How to build.md` | `A3A/addons/ase` added to `clientDirs`. **Done, Phase 1.** |

**Not touched:** save/load, GC, `requestSupport`, `markerChange`, location spawning. These are observed via events.

---

## 10. Phase plan (revised)

| Phase | Content | Exit gate |
|---|---|---|
| 1 | Addon skeleton, settings, state, region build, persistence + migration, event bus, debug dump | Build, sqflint, **RPT clean on load** with ASE on and off, save → load round trip |
| 2 | Incident detection and classification, response ladder (rungs 0-4), dedupe. **Done** (self-test 85/85; in-game checklist pending) | Debug snippets fake incidents; the expected rung is dispatched through upstream functions |
| 3 | HEAT, tiers, HQ search narrowing, rung 5. **Done** (self-test 111/111; in-game checklist pending) | `setHeat 80` snippet → tier 4 → `A3A_curHQInfo` rises only near the HQ |
| 4 | Regional budgets + `spendMul` hook. **Done** (self-test 130/130; in-game checklist pending) | Capture an airport (debug) → region income drops; drained ledger → smaller upstream spend |
| 5 | Stealth + police. **Done** (self-test 150/150; in-game checklist pending) | Suppressed kill near no witnesses → no support call; patrol sees body → `BODY_FOUND` |
| 6 | 5 domains + doctrine effects. **Done** (self-test 170/170; in-game checklist pending) | Each level reachable via snippet; each fallback exercised on a minimal faction |
| 7 | FPS tiers, patrol scaling, base and roadblock auto-QRF. **Done** (self-test 186/186; in-game checklist pending) | Forced-FPS snippet switches tiers with hysteresis |
| 8 | Rust extension + SQF bridge. **Done** (cargo tests 6/6; self-test 204/204 with the real DLL in test mode; a real OpenRouter call is pending) | Game playable without the DLL; timeout and invalid-JSON fallbacks |
| 9 | Docs: SETTINGS, TESTING, LLM, README (final summary). **Done** | — |

The order is the prompt's order, except that the domains (6) come after stealth and police (5). Two domain effects (COIN L2 sweeps and the explosive detector) reuse Phase 5 machinery.

**Verification limit:** Arma 3 is installed but I cannot drive it. Each phase therefore ships with debug-console snippets, and the RPT check is yours. Given the 12.4.5 lesson (a clean build with broken SQF), each phase also gets a "load with ASE on and ASE off, grep the RPT for `Error`" gate before the next phase starts.

---

## 11. Decisions log

| ID | Decision | Why |
|---|---|---|
| D-1 | New addon `A3A/addons/ase`, prefix `A3U_ASE_fnc_` / `A3U_ASE_*` | Own folder for mergeability, inside the fork's `A3U_` namespace. `buildAddons.ps1` picks it up automatically. |
| D-2 | Persistence via the existing `saveDataPlugins` channel, one key `A3U_ASE_state` | Upstream's designed extension point. No save or load edits; old saves come back as an empty map. |
| D-3 | Regional budgets are a ledger that partitions the global defence pool, plus a `spendMul` hook in `maxDefenceSpend` | It is not a second economy. Captured infrastructure lowers regional income, and a drained region dampens upstream responses. |
| D-4 | Suppressor detection reads `AmmoCoef >> audibleFire` of the muzzle item, with `ItemInfo type 101` as fallback | Config-based, as the spec requires, and consistent with the fork's D1 check |
| D-5 | A quiet kill skips only the *alerting* side effects. Garrison and resource bookkeeping always run. | Keeps the economy and zone capture correct. |
| D-6 | Rung 5 (HQ raid) raises HQ knowledge rather than calling `attackHQ` directly | `chooseAttack` owns `bigAttackInProgress` and the attack-resource accounting. Calling it directly would bypass both. |
| D-7 | Cooldowns are not saved | Cheap, and a reload giving a fresh response window matches upstream supports, which are not saved either. |
| D-8 | Incident history and tracked bodies are not saved; HQ search and HEAT aggregates are | The bodies themselves aren't saved by Antistasi, and the aggregates carry the meaning. |
| D-9 | "Wilderness patrols" means the existing off-road base `Patrol_Area` patrols. No new patrol type. | Closest to existing behaviour, and avoids adding AI load in a perf feature. |
| D-10 | Any `knowsAbout` read for HC-owned groups is evaluated on the group owner and returned | The fork's memory notes a known server-side under-read for HC groups (morale-contagion fix). |
| D-11 | An unknown or newer schema is preserved verbatim and the game runs on defaults | No crash, and no silent data loss on downgrade. |
| D-12 | The GC is not edited. Tracked bodies the GC removes are dropped as "never found". | The cap keeps it bounded, and it avoids changing GC semantics or keeping bodies alive. |
| D-13 | Master flag defaults **off** until the first in-game smoke test passes, then flips on | 12.4.5 shipped a load-breaking SQF error past a clean build. |
| D-14 | The OpenRouter key is never a CBA setting. It lives in an env var or a server-side TOML read by the extension. | CBA `isGlobal` settings are synchronised to clients. Even server-priority values live in a public namespace and are visible in the client Addon Options. The prompt's fallback clause applies. |
| D-15 | No `Co-Authored-By` trailers on ASE commits | User CLAUDE.md and the repo's `AI_POLICY.md`. |
| D-16 | `A3A_ase` goes on the first-party ignore list in `fn_initExtenderDetection.sqf` | Found by the dedicated-server run. A new `A3A_*` addon that requires core is classed as a third-party "extender" without `A3A_compatibility`, which **disables campaign auto-start** and warns admins, even with ASE off. ASE is part of this mod, not an extender. |
| D-17 | ASE never holds or hands out a reference to plugin save data. It stores and writes deep copies (`ASE_COPY`). | Found by the self-test. `fn_saveLoop` runs `compileFinal` on the plugin hashmap, and a global holding a final hashmap can never be reassigned ("Attempt to override final function"). |
| D-18 | All nil checks test globals directly or use `in`/`isNil {code}`. ASE never builds an array literal from a possibly undefined local. | Found by the self-test. `[_blob]` with `_blob` undefined raised "Undefined variable in expression" on every new campaign. |
| D-19 | The runtime self-test lives in `Tools/ase_selftest/`, outside `A3A/addons`, so it is never built into the mod | `sqflint.py` predates hashmaps and misreports every hashmap command, and the bundled HEMTT 0.6 / armake2 cannot preprocess the core includes. The engine is the only trustworthy checker. |
| D-20 | Incidents are captured by ASE's own server `EntityKilled` mission EH, not by editing `fn_enemyUnitKilledEH`/`fn_vehKilledOrCaptured` | `EntityKilled` fires on the server for every entity, including HC-local units, and carries the instigator. That means zero upstream edits for detection. Phase 5 still needs the owner-side hook, because only there can a quiet kill *suppress* upstream reactions. |
| D-21 | The response ladder gets its own system flag `A3U_ASE_ladder` (default on). Rung 1 also needs `A3U_ASE_police`. | The ladder adds enemy activity on top of upstream, so it must be switchable on its own (feature flag per system, X1). |
| D-22 | Rung costs are multiples of `A3A_balanceVehicleCost` (0.25 / 1 / 2 / 3.5). Rungs 2-4 are vehicle-count-sized `QRFLAND` calls. | Fixed 20/60/150/300 would drift against upstream's tier-scaled economy. A 1-vehicle `QRFLAND` is the closest upstream "light patrol" and keeps base selection, spawning and spend tracking upstream's. |
| D-23 | `INFRA_LOST` is recorded (for HEAT and doctrine) but never dispatched | Upstream `markerChange` already registers a TROOPS strike and runs the counter-attack. A ladder response would double it. |
| D-24 | Explosive-kill detection (`EXPLOSIVE`, the `AIVEHinit` HandleDamage hook) moves to Phase 6 | Its only consumer is the Asymmetric domain. Shipping an upstream HandleDamage edit three phases before anything reads it adds risk for nothing. |
| D-25 | The self-test packs the current source into its own `%TEMP%` mod and never touches `build\` | Found in Phase 2: a running Arma 3 client locks the built PBOs, so `buildAddons.ps1` left a stale `ase.pbo` in place and the test silently ran old code. |
| D-26 | A failed dispatch frees its slot but keeps the rung's cooldown | Otherwise every following kill would retry a mechanism that just failed (no base, no vehicles), spamming spawn attempts. |
| D-27 | The response score uses local *pressure* (incidents within 500 m over 300 s), not the single incident | It matches the "threat-proportional" intent: one kill gets police at most, a firefight escalates, and the deterministic score stays testable. |
| D-28 | HEAT tiers use 5-point hysteresis | The design gave thresholds only. Without hysteresis a region at 59-61 would flap between Targeted and Lockdown, re-broadcasting the lockdown list and spamming tier events. |
| D-29 | With `A3U_ASE_heat` off, the planner treats HEAT as 0 and ignores all tier rules | Otherwise turning HEAT off would leave every region at tier 0, permanently capping the ladder at rung 2. HEAT off must mean "the Phase 2 ladder", not "a crippled ladder". |
| D-30 | Rung 5 is instantaneous and additive, costs no defence resources, and needs the HQ inside the side's search circle | It only raises upstream knowledge, and upstream's HQ attack pays from the attack pool. Without the circle test the enemy would "discover" an HQ it has no lead on. |
| D-31 | HQ search: `w_i = heatBase × sev / 4`, `K = 6000`, weights decay at half the HEAT rate, Hunt is judged on the tier of the region holding the search centre, and the gain only applies while knowledge is below 1 | These are the design's formula with its free constants pinned down. Gaining toward 1 and then stopping leaves upstream's decay and its attack trigger in charge. |
| D-32 | Lockdown checkpoint strictness ships in Phase 3, as a published marker list read by a `fn_goUndercover` hook. The tier 2 sweeps and the tier 3 extra roadblock group wait for Phases 5 and 6. | The checkpoint roll is HEAT's own effect. Sweeps and roadblock groups reuse COIN and Logistics machinery that does not exist yet, and building it twice would be waste. |
| D-33 | HEAT decay uses the real tick interval, capped at 120 s | The upstream tick pauses with no players, and a server left empty overnight should not come back with all regions cold. |
| D-34 | HEAT tier hints are off by default and in English | Off is closest to upstream. Stringtable entries can follow if the maintainer wants the hints on by default. |
| D-35 | Regional income mirrors upstream's nominal `_resRateDef`, rather than measuring the pool delta | Measuring "delta net of spends" needs a hook in `addEnemyResources`, and is distorted by the player-count rescale and the pool cap. The mirrored formula is deterministic, needs no hook, and tracks aggression and airport ownership exactly as upstream does. |
| D-36 | Region shares are normalised to the average region (`w × regionCount / wStart`, at most 2), instead of a strict partition (`w / wStart`) | A strict partition caps every region at its share of the pool. With about 10 regions, no region could ever bank a heavy QRF (220) or combined arms (385) at normal player counts, so the ladder above rung 2 would be dead. The ledger still never creates resources, because the global pool must also pay, so it stays a throttle on the one economy and not a second economy. |
| D-37 | Spends are read from `A3A_supportSpends` and marked by appending a 6th element | It records every defence spend, upstream and ASE, without a new hook. Upstream reads only the first five elements, and the array is not saved. |
| D-38 | Ledgers floor at 0 | Upstream supports do not check the ledger, so a large counterattack could otherwise leave a region in debt for hours. The floor keeps the effect a temporary dampening, closest to upstream feel. |
| D-39 | A side's ledgers start at 70% of their cap | At 70%, `spendMul` is 0.99 with the defaults, so enabling budgets on a running campaign does not suddenly change upstream spending. |
| D-40 | The `spendMul` hook covers the ground branch only; anti-air spending is unchanged | Upstream already limits anti-air spending globally (30% of max) and per target. The ledger is about regional ground presence. |
| D-41 | A reserved ASE response holds its planned cost against the ledger until its dispatch has spent | The dispatch is scheduled, so without the hold several incidents in a row could all pass the budget check before the first spend lands. |
| D-42 | Unarmed or surrendered victims are never quiet kills | Upstream treats executing a surrendered unit as a +20 aggression atrocity. Letting a suppressor hide it would turn the stealth system into an exploit. |
| D-43 | While stealth is on, the server's own infantry-kill pass runs 2 s late, and skips bodies the owner has tagged as quiet | Only the victim's owner judges the quiet test, the one source of truth for the upstream reaction it suppresses. The owner's tag reaches the server well within 2 s, and the delay is invisible to the ladder's 60-300 s windows. |
| D-44 | Body spotting looks at the corpse's `spine3` selection, and any qualifying viewer finds the body (no dice roll) | Points near the ground are hidden by grass and clutter: measured visibility was 0.16 at 12 m in the open. The torso follows the ragdoll and gives a clear yes/no. Deterministic detection is testable, and the radius already tunes it. |
| D-45 | Bodies that time out, are deleted, or are pushed out by the 40-body cap count as "never found": no deferred aggression and no city-support change | That is the reward for a clean stealth kill, and it matches the design's "dropped by GC = never found". |
| D-46 | The finder's reaction is upstream `AIreactOnKill`, run for the finder's group on its owner | It is exactly what the kill would have triggered: recent damage, a support call against the killer, and local artillery that uses the side's real knowledge. There is no new reaction code to balance. |
| D-47 | The `FiredNear` lambdas in patcom pass the firer as an optional 4th parameter to `fn_civilianFiredNearEH` | The firer is needed to ignore enemy fire, and the handler only received the unit. The optional parameter keeps every other caller valid. |
| D-48 | Police evidence counts bodies found and quiet kills ×2 and other incidents ×1 (300 m, 30 min, threshold 3). Escalation is rung 3, falling back to rung 2, and bypasses the planner and the TROOPS dedupe. | There are no shell casings to count. The incident buffer is the proxy the design allowed for. The police's own TROOPS strike would always block the dedupe. |
| D-49 | The sweep starts when a police unit is within 200 m, uses a 3-waypoint `SAD` cycle within 150 m, and is capped at the response duration minus 2 min | The upstream QRF waypoints bring the car in. The sweep then replaces them, and the cap leaves time for the return to base. |
| D-50 | Base doctrine adds ASE detachment groups at a spawning location instead of raising the garrison's tier | Garrisons store unit classnames, so a tier floor would only affect refills and would change the saved garrison permanently. Separate groups are reversible, leave upstream garrison counts alone and disappear with the location. |
| D-51 | The global score of a domain is the mean of the three highest region scores | A plain mean over 4-12 regions would hide a hot front; the maximum would let one region set world-wide doctrine. |
| D-52 | Doctrine levels are published as `A3U_ASE_doctrinePub`, a second client-visible value | Locations and convoys spawn on headless clients, which have no ASE state. Only levels of regions above 0 are sent, and only on a change. |
| D-53 | Air L2 reveals the shooters to nearby groups instead of a UAV support | Upstream has no UAV support type; the reveal gives the same "they know where you fired from" effect. |
| D-54 | Counter-drone is reveal-only, without the extra AA vehicle | The reveal is the design's own first fallback; spawning an AA vehicle per drone per tick needs a cost and cleanup model Phase 7's patrol budget will provide. |
| D-55 | Explosive detection uses an ASE `Dammaged` handler from `INIT_AI_VEHICLE`, not a change to upstream `HandleDamage` | A `HandleDamage` return value overrides damage; an observing `Dammaged` handler cannot, and needs no upstream edit. Vehicles only: infantry killed by mines stay `KILL_INF`. |
| D-56 | Air L1 uses the global level and sets 150 m / 375 m | Aircraft cross regions; the values are +50% over the AI's usual 100 m / 250 m. |
| D-57 | Published values are compared with a server-only copy and sent with `publicVariable` | In the self-test, reading back a public `setVariable` made moments earlier sometimes returned the older value, so a quick on-then-off could leave a stale list. |
| D-58 | The HEAT tier 3 "extra roadblock group" is provided by Logistics L3 only | One mechanism instead of two; HEAT Lockdown already has the checkpoint roll. |
| D-59 | Logistics L2 is a second ground escort, not an air escort | `AAFroadPatrol` air vehicles are not convoy escorts; a ground vehicle uses the existing `_fnc_spawnEscortVehicle` path through the escort count. |
| D-60 | The DYNAMIC tier only lowers the multiplier; it does not enable dynamic simulation | Antistasi never enables the engine's dynamic simulation system. Switching it on globally would affect every object any mod has flagged, which is a change to upstream far beyond patrols. |
| D-61 | The patrol multiplier is published as `A3U_ASE_patrolMul`, a third client-visible value | Base patrols spawn on headless clients. One number, sent only on a tier change. |
| D-62 | `A3U_ASE_maxAmbientPatrols` caps road patrols whenever `perfPatrols` is on, even at FULL | The design's hard cap; upstream's `3 × playerScale` grows without bound with large player counts. |
| D-63 | `lossFrac` is measured against the full garrison size, not the size at spawn | Upstream keeps losses in the stored garrison, so a base that respawns depleted is still depleted; the per-site cooldown keeps it from calling more than one QRF per 15 min. |
| D-64 | The auto-QRF is checked 2 s after each loss instead of in a loop | Losses are the only thing that changes either test; the delay lets upstream's remote-executed garrison update and recent-damage entry land first. |
| D-65 | The auto-QRF is 2 vehicles, aimed at the attacker within 600 m | The design gives no size; 2 matches rung 3 of the ladder. The site itself is the caller, so the spend is charged to its region. |
| D-66 | Doctrine detachments scale with the patrol multiplier | They are ASE's own extra spawns; under load they shrink like upstream patrols. |
| D-67 | The key file is `ase_llm.toml` in the server's working directory (or `ASE_LLM_CONFIG`), not next to the DLL | Finding the DLL's own folder needs Windows module APIs; the server folder is server-only, outside every mod, and an explicit path covers custom layouts. |
| D-68 | The default response is reserved before the advisor is asked, and dispatch waits for the reply at most `A3U_ASE_llmTimeout` | The reservation keeps caps, cooldowns and ledger holds exact while the request is out; a few seconds' delay is acceptable for a strategic choice, and every failure dispatches the default immediately. |
| D-69 | The answer is validated in two layers: the extension's strict schema, then SQF's option and affordability check | Only short option ids travel back to SQF, so nothing the model writes can reach a command; SQF still owns the decision. |
| D-70 | The extension has a local test mode (`ASE_LLM_TEST=1` and `ase-test/...` models) | It lets the self-test exercise the real DLL, callback and every fallback without network or key. It needs an environment variable on the server process, so it can't be switched on from the game. |
| D-71 | At most 4 requests in flight in the extension | Bounds threads and spend if many incidents arrive at once; refused requests fall back at once. |
| D-72 | A re-chosen rung sets its own cooldown; the default's cooldown stays | Conservative: neither rung can be spammed by alternating choices. |
| D-73 | The advisor only re-chooses ladder responses (rungs 1-4) with two or more options | The prompt's "strategic tier, low frequency". HQ raids, doctrine effects, police escalation and the auto-QRF stay deterministic. |
| D-74 | The LLM advisor is locked off: `fn_llmRequest` returns at once unless `A3U_ASE_llmUnlocked` is true, whatever the `A3U_ASE_llm` checkbox says | Maintainer decision: the host has no extension or key set up yet. The lock is not a CBA setting, so it can't be ticked by accident from Addon Options; the self-test sets it to exercise the bridge. |

## 12. Maintainer answers (2026-12-01)

- **Q1 = a.** CBA settings are the source of truth, all in `ase/functions/core/fn_settings.sqf`. `fn_initVarUltimate.sqf` carries a pointer comment.
- **Q2 = yes.** Quiet kills may skip `AIreactOnKill` while `A3U_ASE_stealth` is on.
- **Q3 = yes.** The master switch defaults off until the first in-game smoke test passes.

### Original questions

- **Q1 (settings home, hard to reverse):** the fork's rule is "all tunables in `fn_initVarUltimate.sqf`", and the prompt asks for CBA settings. Options:
  - **(a)** CBA settings are the source of truth. They are declared in one file, `ase/XEH_preInit.sqf`, and `fn_initVarUltimate.sqf` gets a pointer comment. *(Recommended: the file is still single-file tuning for ASE, editable in-game, and server-synced.)*
  - **(b)** Defaults live in `fn_initVarUltimate.sqf` and the CBA settings only override them. This needs a guard, because `initVarUltimate` runs *after* CBA preInit and would otherwise overwrite the CBA values.
- **Q2 (upstream behaviour override):** the stealth hook suppresses `AIreactOnKill` for quiet kills. That changes upstream kill reaction, but only while `_stealth` is on. Confirm this is acceptable.
- **Q3 (master default):** confirm D-13, master flag off until the smoke test.
