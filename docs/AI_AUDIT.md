# Antistasi Ultimate — AI Audit (Performance + Behavior Realism)

> Read-only audit of the AI systems. No code changed. Every claim below is cited to
> `file:line` and spot-verified against source. In-game validation is still required for
> any balance-sensitive change (Arma is not runnable in this environment — see
> `docs/STATUS.json`). Pairs with `docs/ARCHITECTURE.md` and `docs/TACTICAL_AI.md`.

## Executive summary

Three findings dominate:

1. **Late-game cost is driven by a handful of `forEach allUnits` / `allUnits inAreaArray`
   scans that run per-group or per-marker on a hot loop.** The single biggest one is the
   spawn/despawn simulation toggler (`fn_distance.sqf`), which walks *every unit on the map*
   up to six times per marker state-change. Cost grows with (markers × units), exactly the
   late-game regime. None of this is HC-offloadable as written — it's server-only.

2. **The combat AI has good *bones* but no concept of "being under fire."** There is no
   `FiredNear` handler on any combat unit (only on civilians), so suppression never feeds back
   into morale, accuracy, cover-seeking, or flanking willingness. The well-written cover-finder
   (`fn_coverage`) is effectively dead in a real firefight because `fn_unitGetToCover` bails the
   moment a unit enters COMBAT. Most of the requested realism (suppression → lower confidence,
   covering fire for movers, coordinated peeks, SF-only tactics) hangs off this one missing hook.

3. **Detection realism is spawn-time-only and binary.** Clothing, suppressors, flashlights,
   muzzle flash, stance, and smoke do **not** feed AI spotting at all. The night-air stealth
   system (`fn_nightAirStealth`) is a strong, reusable template for exactly the kind of
   per-tick knowledge-modulation the ground-side features would need — it just was never
   extended to ground.

---

# Part A — Performance

Ranked by cost at high AI-entity counts. File:line verified.

### A1 — `fn_distance.sqf`: `forEach allUnits` on every simulation enable/disable (TOP)
`core/functions/Base/fn_distance.sqf` toggles unit simulation with a **full map-wide unit walk**
at lines **61, 82, 179, 201, 280, 300**:
```sqf
{ ... _x getVariable ["markerX",""] == _marker ... then { _x enableSimulationGlobal false }; } forEach allUnits;
```
Every marker that transitions ENABLED↔DISABLED↔DESPAWN does one O(all units) scan. When a player
drives into an area and several markers flip at once, that's 6+ full `allUnits` walks back-to-back.
Cost = O(markers × units) — the definition of the late-game problem. The loop never stops, and the
inter-marker sleep is `1 / count(markersX+milAdministrationsX)` (line ~424), i.e. ~10 ms on a
100-marker map → the whole thing cycles ~once/second.
**Fix:** maintain a per-marker unit list (hashmap keyed by `markerX`, populated at spawn in
`fn_NATOinit`/`fn_spawnGroup`); toggling a marker becomes O(units-at-marker), a 10–50× cut. Raise
the inter-marker sleep floor so a full sweep takes ≥10 s.

### A2 — PATCOM `fn_patrolGetEnemies.sqf`: redundant `allUnits inAreaArray` + per-unit `knowsAbout`
`patcom/functions/Patcom/fn_patrolGetEnemies.sqf:23-31`. Line 23 already builds the enemy list from
the **native** engine contact system (`_group targets [...]`). Lines 25-31 then *also* scan
`allUnits inAreaArray [leaderPos, 400, 400]` and call `_group knowsAbout _x` on each hit — runs for
**every PATCOM group every tick** (this is nearly every garrison/patrol group).
**Fix:** delete the manual scan; `_group targets` already incorporates `knowsAbout`. If coverage
gaps appear, supplement with `_group nearTargets` (still native), not a scripted walk.

### A3 — `fn_attackDrillAI.sqf`: O(friendlyLeaders × objectives) reveal in a no-sleep combat branch
`core/functions/AI/fn_attackDrillAI.sqf:112-123`. `units side _groupX inAreaArray [pos, 500, 500]`
(distanceSPWN/2), double-`forEach` with `knowsAbout` + `reveal` per friendly-leader per objective —
and the combat branch has **no `sleep`** (the `sleep 30` is only on the no-enemy path, ~line 317).
With many QRF groups fighting simultaneously this is a tight loop of expensive `reveal` network ops.
**Fix:** add `sleep 1–2` at the top of the combat branch; cache `_allNearFriends` with a 5–10 s TTL;
shrink the share radius to distanceSPWN/4.

### A4 — Over-broad `reveal`/scan one-shots
- `fn_fastrope.sqf:92`, `fn_fastropeVTOL.sqf:194`, `fn_orbitalLanding.sqf:36` — waypoint statement
  `{...this reveal [_x,4]} forEach allUnits` on every troop insertion.
- `fn_vehKilledOrCaptured.sqf:71` — `forEach allUnits` on vehicle theft.
- `fn_getNearFriendly.sqf:43` — `allUnits select {_x distance _centerPos <= _radius}` instead of the
  native `units _side inAreaArray [...]`.
- `fn_NATOinit.sqf:291` — `nearEntities ["Air", distanceSPWN]` per AA/MANPAD unit at spawn (spike
  when a base spawns a cluster). Do it once per group, not per unit.
**Fix (all):** replace `forEach allUnits`/`allUnits select {distance}` with
`units <side> inAreaArray [pos, r, r]` or `nearEntities` scoped to 300–500 m. Pure speed, no
gameplay change.

### A5 — `fn_decoyIncomingMissile.sqf`: 2500 m `nearestObjects` at 0.1 s with per-tick `getVariable`
`core/functions/AI/fn_decoyIncomingMissile.sqf:43-68`. 10 Hz scan of a 2500 m radius for 6 s = 60
queries/activation, concurrent per threatened aircraft; the three `missionNamespace getVariable`
tunable reads are *inside* the loop.
**Fix:** hoist the `getVariable`s out of the loop; default `A3U_decoyScanRadius` → 1000–1500,
`A3U_decoyTickInterval` → 0.2–0.3. ~6–8× cheaper.

### A6 — Datalink breadth: `setVehicleReportRemoteTargets true` on *all* vehicles
`fn_AIVEHinit.sqf:34-35`. The *receive* side is already radar-gated (good), but every enemy truck/
APC/static still *reports* contacts into the side-wide datalink. Consider
`_veh setVehicleReportRemoteTargets _hasRadar`. Balance-sensitive — validate in-game (it changes how
fast the side "shares" a sighting), tie to the same review as ARCHITECTURE.md system #2.

### A7 — HC load-balancing is spawn-time snapshot only
**Correction to an earlier draft: garrisons *are* offloaded to HCs.** `fn_distance.sqf:139,144,252`
dispatch `createAIOutposts`/`createAIMilbase`/`createSDKGarrisons` through `A3A_fnc_scheduler`, which
`remoteExec`s the whole create function to the least-loaded machine (`fn_scheduler.sqf:9-24`). The
units are created there and their `A3A_fnc_patrolLoop` runs via `call` on that same machine
(`fn_createAIOutposts.sqf:71,363`), so garrison AI is local to the owning HC. The real limitations:
1. **Balancing is a spawn-time snapshot** — least-loaded is chosen once; no re-balance as groups die
   or QRFs pile onto one HC, and each call re-scans `allUnits` per HC.
2. **The orchestrator (`fn_distance`) is server-only** and un-offloadable — all the A1 `allUnits`
   walks and every spawn/despawn decision run on the server regardless of HC count.
3. **No HCs = no distribution.** On a listen/local-host game `hcArray` is empty, so `fn_scheduler.sqf:9`
   routes everything to machine 2 (the host) — the host runs orchestration *and* all AI. This is the
   worst-case for the "spread out = performance tanks" report.
**Fix:** cache per-machine counts on a 10 s timer (mirror `fn_distance`'s COUNT_CYCLES=5 pattern);
consider a periodic `setGroupOwner` rebalance. But note this only moves *behavior* load — the
server-side orchestration and the aggregate simulation count are the bigger late-game levers (see A1,
P7, and the engagement-dormancy idea in the audit follow-up).

**No global AI cap exists.** There is no `A3U_maxActiveGroups` / aggregate-unit ceiling anywhere;
the only brake is `distanceSPWN`. Late-game with players spread across the map, many garrison markers
spawn at once with nothing to bound the total. A soft aggregate cap is the single highest-leverage
*new* safety valve (see P7).

### A8 — Why dispersion specifically tanks late-game performance (design note)
Verified thresholds (`fn_initVarServer.sqf:40-42`): `distanceSPWN = 1000` (Param default 1100),
`distanceSPWN1 = ×1.3 = 1300`, `distanceSPWN2 = ×0.5 = 500`. The 3-tier LOD in `fn_distance`:
`ENABLED` (spawned + simulating) → `DISABLED` (`enableSimulationGlobal false`; units exist, frozen)
→ `DESPAWN` (deleted). A marker ENABLES when a `teamPlayer` is within ~1000 m and only DESPAWNS past
~1300 m (hysteresis).

**The mechanism:** a garrison is *fully simulated* whenever **any** player is within ~1000 m. A
stacked squad keeps 2-4 markers hot; a squad spread across the map drags *one ~1000 m bubble of
fully-simulated garrisons per player*, and with no aggregate cap the total simulated-AI count scales
with dispersion. The `DISABLED` freeze only applies *beyond* 1000 m, so it never helps the spread-out
case. Worse: the expensive cost isn't units *existing* — it's **AI pathfinding (PATH/FSM) and the
per-group patrol/PATCOM tick loops** running at full rate on garrisons that **no one is actually
attacking** (a garrison 900 m from a player fighting a *different* objective burns full CPU for
nobody). On a listen/local host (no HC) all of this lands on the one machine — which is why the
symptom shows up both server-side and on local PCs.

**Layered remedy (ranked):**
1. **Reduce the fixed server cost first** — the A1–A5 fixes. Pure speed, helps the un-offloadable
   server/host loop. Prerequisite for everything else.
2. **Engagement-based dormancy (the real fix for dispersion).** Add a fidelity tier *between*
   ENABLED and DISABLED: a spawned garrison with **no enemy within ~300 m** keeps its units present
   and armed (defense intact — they still fight anyone who approaches) but idles the expensive AI
   (`disableAI ["PATH","FSM"]`, slow/pause the patrol tick), waking to full AI on contact
   (`FiredNear` / `knowsAbout` / inner-radius trip). In a dispersed late game *most* hot garrisons
   have no attacker — this reclaims exactly that waste without weakening garrisons as a defensive
   obstacle. Pathfinding is Arma's single most expensive AI subsystem and most static defenders don't
   need it. **This is the highest-value new system (P8).**
3. **Aggregate soft budget (P7, `A3U_maxActiveAISoft`).** Track total simulated AI; when over budget,
   trim the *least-contested* garrisons first (reduce patrol activity / defer new spawns) while always
   keeping garrisons near real players at full strength. The backstop that bounds the worst case.
4. **Operational levers (today):** run 2-3 headless clients on a dedicated box (scheduler already
   spreads garrison AI across them — but does nothing for the server orchestration or a listen host);
   and `distanceSPWN` is a Param (700-1500) — lowering it shrinks every bubble but is blunt and causes
   closer garrison pop-in.

Recommended path for the dispersion symptom: **1 → 2**. Engagement dormancy (P8) attacks the exact
waste — full AI on garrisons nobody is fighting — while preserving their ability to defend.

---

# Part B — Behavior realism (what exists vs. what's missing)

Verified against `fn_attackDrillAI`, `fn_doFlank`, `fn_suppressingFire`, `fn_chargeWithSmoke`,
`fn_hideInBuilding`, `fn_assaultBuilding`, `fn_unitGetToCover`, `fn_coverage`, `fn_AIreactOnKill`,
`fn_NATOinit`, and the undercover system.

### The core gap: no "under fire" state
There is **no `FiredNear` event handler on any combat unit** — only on civilians
(`patcom/.../fn_civilianFiredNearEH.sqf`). There is **no numeric morale/confidence/suppression
variable** on groups or units. The only morale proxies are the engine `courage` skill (set once at
spawn) and a transient `allowFleeing` roll computed *only on a kill event*
(`fn_AIreactOnKill.sqf:72-90`). So nothing accumulates "I'm being shot at a lot" into behavior.

### Requested realism features — status

| # | Requested behavior | Status | Evidence (file:line) |
|---|---|---|---|
| 1 | Clothing color affects spotting | **Missing** | `camouflageCoef` is a fixed per-role value only (`OrgPlayers/fn_unitTraits.sqf:29-65`, `REINF/fn_FIAinit.sqf:23`); never derived from the uniform actually worn |
| 2 | Suppressor makes shooter harder to localize | **Missing** | Undercover break on `FiredMan` is pure distance `<300` with no suppressor check (`init/fn_initClient.sqf:207-230`); silencer loadout code is commented out (`fn_randomWeapon.sqf:120-141`) |
| 3 | Suppressing fire lowers AI confidence → less flanking, worse aim, self-smoke, cover | **Missing** | No `FiredNear` on AI; `fn_suppressingFire.sqf:8-9` only *issues* suppression, no receiver reaction |
| 4 | Flashlight at night = easier to spot | **Missing** | No `unitLightIsOn`/IR-laser check anywhere feeds detection |
| 5 | SF / high-confidence units use unique tactics | **Missing (behavior)** | `unitPrefix "SF"/"elite"` only sets a spawn-time skill ×1.2/×1.1 (`fn_NATOinit.sqf:131-141`); the prefix is **never read again** in any combat function |
| 6 | Coordinated covering fire for a moving element (bounding overwatch) | **Partial / uncoordinated** | Base-of-fire suppresses (`fn_attackDrillAI.sqf:209-226`) and flankers move (`fn_doFlank.sqf`) on the same tick but with no temporal handshake; closest real instance is medic-cover in `fn_help.sqf:82-91` |
| 7 | Coordinated peek angles timed with suppression | **Missing** | No sector assignment / timed exposure; `fn_hideInBuilding` spreads units across `buildingPos` but that's incidental geometry |
| 8 | Tactical building use under fire | **Partial** | `fn_hideInBuilding` only triggers vs. armor/air or >2:1 outnumbering (`fn_attackDrillAI.sqf:291-295`), never from infantry fire; `fn_assaultBuilding` is a single-unit rush with no room-clearing |
| 9 | Smoke to conceal self when pressured | **Missing (reactive)** | `fn_chargeWithSmoke`/`fn_smokeCoverAuto` are only called by the *attacker*, never as a reaction to incoming fire |
| 10 | Night spotting degradation (ground) | **Partial** | Only spawn-time: no-NVG units get `spotDistance×0.7`, `spotTime×0.5` (`fn_NATOinit.sqf:252-253`). No live per-tick darkness/fog modulation for ground (that exists only for air, `fn_nightAirStealth`) |
| 11 | Flee / rout / surrender | **Good** | `fn_AIreactOnKill.sqf:72-126` (overrun morale + panic/surrender), `fn_fleeToSide`, `SCRT_fnc_common_panicFlee`, `fn_surrenderAction` — the most complete subsystem |
| 12 | Organized fighting retreat / regroup | **Missing** | TACTICAL_AI.md Stage 4; today it's fight, flee off-map, or surrender — nothing in between |

### Dead code worth knowing about
- `fn_unitGetToCover.sqf:5` exits immediately if `behaviour` is COMBAT or STEALTH, and `:11` exits if
  the enemy is `<300 m`. So the good `fn_coverage` finder **never runs during an actual close
  firefight** — exactly when you'd want cover-seeking. This is the single highest-leverage one-line
  fix available.

---

# Part C — Suggestions (a series, ordered by leverage)

Each is additive, server/HC-side, toggle-gated, with tunables in `fn_initVarUltimate.sqf`
(`A3U_` namespace) per the project convention. Grouped Perf (P), Suppression/Confidence (S),
Detection (D), Tactics (T).

### Foundational

**S0 — Introduce a group-level confidence/suppression state.** One float
`A3A_groupConfidence` (0 routed … 1 full), initialized at group setup
(`fn_attackDrillAI.sqf:11`, `patcom/.../fn_patrolGroupVariables.sqf:73`), with a higher/slower-decay
baseline for `unitPrefix in ["SF","elite"]`. This single variable is the backbone that items
S1–S5 and T1–T4 all read. Decay on incoming fire, recover when out of contact
(`fn_attackDrillAI.sqf` ~:317 sleep-30 tail). This is Stage 2/3 of TACTICAL_AI.md made concrete.

**S1 — Add a `FiredNear` handler to combat AI.** Install in `fn_NATOinit.sqf` (~:89-91, beside the
Killed/HandleDamage EHs), guarded to only react to enemy fire and throttled (don't recompute every
round). Model it on `fn_civilianFiredNearEH.sqf`. It decrements `A3A_groupConfidence` scaled by how
close the round passed. **Everything below depends on this.** Gate `A3U_tacticalAI_suppression`.

### Suppression effects (read confidence)

**S2 — Degrade accuracy under suppression.** When confidence drops, lower
`aimingAccuracy`/`aimingShake`/`aimingSpeed` via `setSkill` for a few seconds, restoring as
confidence recovers. Respect the existing `aiAccuracyCeiling` as the *ceiling*; this only moves the
value down. Realistic and a difficulty-smoothing win (pinned AI stop laser-beaming).

**S3 — Revive `fn_unitGetToCover` for real combat.** Replace the blanket COMBAT/STEALTH exit
(`fn_unitGetToCover.sqf:5`) with a suppression-gated path, OR add a parallel "combat cover seek"
called from S1 that uses the existing `fn_coverage` finder. Drop/relax the `<300 m` guard for the
suppressed case. Highest-leverage single change for "AI takes cover when shot at."

**S4 — Reactive self-smoke.** When a unit is heavily suppressed and exposed, give it a chance to pop
concealment smoke (reuse `fn_chargeWithSmoke`/`fn_smokeCoverAuto`, currently attacker-only) toward
the threat before repositioning. Cooldown to avoid smoke spam.

**S5 — Gate flanking on confidence.** At the `spawn A3A_fnc_doFlank` dispatch in
`fn_attackDrillAI.sqf` (~:276) and in PATCOM's attack state, suppress the flank order when
`A3A_groupConfidence < A3U_confFlankThreshold`; suppressed groups hold/seek cover instead of
maneuvering into fire. Ties suppression directly to the "less willing to flank" request.

### Coordinated tactics (SF / confident groups)

**T1 — True bounding overwatch.** In `fn_doFlank`, before releasing the maneuver element, order the
base-of-fire element (MG/static gunners already identified in `fn_attackDrillAI.sqf:209-226`) to
`commandSuppressiveFire`, and `waitUntil` the movers reach a bound (or timeout) before lifting.
Alternate elements. Converts the current same-tick coincidence into a real fire-and-move cycle.

**T2 — SF/confident-only behaviors.** Read `unitPrefix`/confidence in the combat FSM so SF/elite (or
any high-confidence group) prefer: aggressive multi-axis flanks, building entry for angles, and
coordinated peek timing (T3); regular/militia default to the current simpler logic. The prefix is
already on the unit — it's just never consulted post-spawn.

**T3 — Coordinated peek angles.** For a group behind cover/in a building, assign units distinct
sectors (via `buildingPos` slot choice + `doWatch`/`setDir`) and stagger exposure so not everyone
peeks at once — ideally expose while the base-of-fire is suppressing (shares the T1 handshake).

**T4 — Tactical building use under fire.** Broaden the `fn_hideInBuilding` trigger beyond
armor/air/outnumbered (`fn_attackDrillAI.sqf:291-295`) so a suppressed infantry group near a building
will occupy it for cover/elevation. Gate so it doesn't make every firefight a turtle.

**T5 — Organized retreat (TACTICAL_AI Stage 4).** Between "stand" and "panic off-map": fall back to
the nearest defensible friendly position and reform, as a fighting withdrawal. Reuses
`fn_fleeToSide` destination logic but keeps weapons and cohesion.

### Detection realism (extend the nightAirStealth template to ground)

**D0 — A ground detection-modulation loop.** `fn_nightAirStealth.sqf` already computes a reusable
`_dark 0..1` from `getLighting` brightness + moon/overcast + `A3A_fnc_fogCheck`, iterates enemy
groups, and routes `forgetTarget`/`reveal` to the owning machine with `remoteExec [fn, leader
_group]`. A sibling `fn_groundDetection` loop should reuse that machinery for players on foot. All of
D1–D4 become per-tick knowledge nudges inside it.

**D1 — Suppressor reduces shooter localization.** On player fire, if a muzzle suppressor is fitted
(`weaponAccessories _unit select 0`), reduce how strongly nearby enemies learn the shooter's position
(lower the `reveal`/`knowsAbout` bump, and shrink the `FiredMan` undercover-break radius at
`init/fn_initClient.sqf:207-230` from 300 m to ~50 m). Directly implements the request.

**D2 — Flashlight/IR at night increases detection.** In the ground loop, if `unitLightIsOn _player`
(or an IR laser is on and enemies have NVGs), *raise* enemy knowledge via
`leader _grp reveal [_player, amt]` scaled by `_dark`. The inverse of the stealth bonus.

**D3 — Smoke concealment.** If a player is inside a smoke cloud
(`nearestObjects [pos, ["SmokeShell",...], 25]` non-empty), degrade enemy knowledge
(`forgetTarget`/knowledge-ceiling) day or night — same mechanic the air system already uses.

**D4 — Clothing/camo vs. environment.** Dynamically set the player's `camouflageCoef`
(`setUnitTrait`) from the uniform worn vs. `surfaceType`/biome, re-evaluated on `InventoryChanged`.
Replaces the fixed role value at `OrgPlayers/fn_unitTraits.sqf:29-65`. Lowest-confidence item
(needs a uniform→color table) — ship last.

**D5 — Live night/fog ground spotting.** Extend the spawn-time `spotDistance×0.7 / spotTime×0.5`
(`fn_NATOinit.sqf:252-253`) into a live modulation in the ground loop so weather that rolls in after
spawn still matters, reusing `A3A_fnc_fogCheck`.

### Performance (do these first — they buy headroom for everything above)

**P1 — Per-marker unit lists** to kill the `fn_distance` `allUnits` walks (A1).
**P2 — Delete the redundant `allUnits inAreaArray` in `fn_patrolGetEnemies`** (A2).
**P3 — Sleep + cache in `fn_attackDrillAI` combat branch** (A3).
**P4 — Swap `forEach allUnits`/`allUnits select {distance}` for native `inAreaArray`** in
`fn_fastrope*`, `fn_orbitalLanding`, `fn_vehKilledOrCaptured`, `fn_getNearFriendly`, `fn_NATOinit`
air-reveal (A4).
**P5 — Hoist `getVariable`s + widen tick in `fn_decoyIncomingMissile`** (A5).
**P6 — Cache HC load counts; consider periodic `setGroupOwner` rebalance** (A7).
**P7 — Soft aggregate AI cap** (`A3U_maxActiveAISoft`): when total local AI exceeds a threshold,
have `fn_distance`/spawners prefer despawn and defer new garrison spawns. The only true safety valve
against unbounded late-game entity counts.
**P8 — Engagement-based garrison dormancy** (see A8): a fidelity tier between ENABLED and DISABLED —
spawned garrisons with no enemy within ~300 m idle their pathfinding/patrol AI (units stay present and
will still fight if approached), waking on contact. The highest-value fix for the "spread out = perf
tanks" symptom, since it targets full AI running on garrisons nobody is engaging.

> **Sequencing recommendation:** land P1–P5 (pure speed, no balance risk) first to create late-game
> headroom; then S0→S1 (the confidence backbone + FiredNear hook), which unlocks S2–S5 and T1–T4;
> then the D-series on the shared ground loop. Keep each behind its `A3U_` toggle and validate on a
> dedicated server + HC before enabling by default — all behavior/balance claims here are
> **unvalidated in-game**.
