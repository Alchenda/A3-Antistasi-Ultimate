# Antistasi Ultimate — Air & Artillery Fairness Work: Architecture & Approach

> Scope note: this document covers a focused set of **gameplay fixes to the existing
> Antistasi Ultimate SQF mod**, not a from-scratch content mod. The original orchestration
> brief was written as a generic "build a AAA art mod from an empty HEMTT folder" template;
> most of it (P3D/LOD/texture art direction, HEMTT-from-scratch, porting two Steam Workshop
> mods, a fully-autonomous agent /loop) does not apply to this repository and would conflict
> with its own `AI_POLICY.md`. Decisions taken with the maintainer:
> - Work **in place** inside `A3A/addons/` using the existing build tooling (`AntistasiBuilder.exe` / Arma 3 Addon Builder).
> - Implement **original** AI/behavior improvements inspired by the requested concepts — **no code is ported** from other mods (also required by licensing and the brief's own asset policy).
> - **Surgical, reviewable** changes. No autonomous loop. No fabricated in-game/art gates.

## Units & conventions (for reference)

- World space is Z-up (ASL/ATL); distances in metres, speeds m/s. Knowledge values from
  `knowsAbout` are `0..4`.
- Functions: `A3A_fnc_<name>`, file `fn_<name>.sqf`, first two lines
  `#include "..\..\script_component.hpp"` then `FIX_LINE_NUMBERS()`.
- CBA_A3 is a hard dependency. Use the A3A event wrappers (`A3A_fnc_triggerServerEvent`, etc.),
  not `CBA_fnc_*` directly.
- Locality: server/HC own AI. `if (!isServer) exitWith {}` guards server-only code;
  `if (!hasInterface) exitWith {}` guards UI. AI reaction EHs (`fn_AIreactOnKill`,
  `fn_AIVEHinit`) run where the unit/vehicle is local (server or the owning HC).

## The four target systems

### 1. Enemy base mortars hit exact player position with no line of sight

- **Path (the reported bug):** `core/functions/AI/fn_AIreactOnKill.sqf:54-56` fires a PATCOM
  battery at `getPos _killer` — the player's *true live position* — the instant any friendly
  unit is killed near the player. There is **no `knowsAbout`/LOS/spotting gate**. The battery
  can be ~3 km away with zero visual.
- **Scatter is cosmetic:** `patcom/.../fn_artilleryFireMission.sqf:122` applies only a
  `random 50`–`random 150` m offset; at low war tier there is effectively no miss.
- **Fix (implemented):** gate accuracy on the enemy side's actual knowledge of the killer —
  `(side _group) knowsAbout _killer`, which is the engine's own side-wide spotting network
  (fed by real LOS/contact, decaying over time). Full knowledge → accurate as before; vague
  contact → aim point offset + wide scatter (harassing fire); effectively blind → no fire.
  This is the "an enemy must have visual of you for an accurate drop" behaviour requested.
- **Note:** Antistasi's *other* artillery path (`fn_requestSupport`/`fn_requestArtillery`,
  radioman-driven) already scales precision by `knowsAbout`; the PATCOM "reaction to kill"
  path was the un-gated one.

### 2. Enemy AA locks player aircraft from across the map without LOS

- **Not a single bug — a network effect:**
  - `core/functions/CREATE/fn_AIVEHinit.sqf:26-29` gives **every** enemy vehicle
    `setVehicleReceiveRemoteTargets true` + `setVehicleReportRemoteTargets true` +
    `setVehicleReportOwnPosition true` → a side-wide data-link.
  - `core/functions/Supports/fn_SUP_SAMRoutine.sqf:86-87` on firing calls
    `confirmSensorTarget [_side, true]` and `reportRemoteTarget [_targetObj, 300]` — sharing the
    contact with the **entire side for 5 minutes**. (The routine itself *does* LOS-gate firing
    via `terrainIntersectASL`, lines 71-78 — so the launcher needs a clear path, but the
    broadcast then leaks the contact map-wide.)
  - `core/functions/CREATE/fn_NATOinit.sqf:274-280` reveals nearby air to AA gunners/MANPAD
    carriers at spawn (local, radius `distanceSPWN`; minor contributor).
- **Proposed fix (needs maintainer review + in-game validation):** reduce `reportRemoteTarget`
  persistence from 300 s to a short window and/or stop re-broadcasting after each missile; and
  decide whether blanket `setVehicleReceiveRemoteTargets` should be scoped to radar-linked
  assets. This is **balance-sensitive** and cannot be validated without Arma installed, so it is
  presented as a proposal rather than committed blind.

### 3. Friendly (player-side) air gets shot down almost immediately / is ineffective

- teamPlayer aircraft in `fn_AIVEHinit.sqf` (fixed-wing/heli branch, lines 91-114) get **no**
  countermeasure logic, no pilot-skill boost, no evasion. The enemy `IncomingMissile` handler
  (lines 195-206) is explicitly *not* installed for teamPlayer.
- **Fix (partially implemented):** auto-deploy flares/chaff on `IncomingMissile` for teamPlayer
  aircraft (see system 4). Pilot-skill / fly-height / behaviour tuning is **proposed** for
  review (balance-sensitive).

### 4. Flares/chaff "don't work"

- No `IncomingMissile` countermeasure handler exists for friendly aircraft at all; vanilla AI
  rarely pops flares; the only CM code (`fn_SUP_CASRun.sqf:167`) is a post-gun-run scripted
  dump on *enemy* CAS.
- **Fix (implemented):** add an `IncomingMissile` EH on teamPlayer aircraft that fires the
  `CMFlareLauncher` in a short burst (with a cooldown so a single missile doesn't dump the whole
  store), guarded on the vehicle actually having a CM launcher. Runs where the vehicle is local
  (player client or owning HC), so locality-safe.

## Tunables

All gameplay parameters that deviate from stock Antistasi live in a single file,
`A3A/addons/core/functions/init/fn_initVarUltimate.sqf`, under the `A3U_` namespace (registered
in `CfgFunctions.hpp`, called from the end of `fn_initVarCommon.sqf` so it runs on both client and
server). Covers all four systems above plus the tactical-AI knobs. The function bodies read each
value via `missionNamespace getVariable ["A3U_xxx", <default>]`; new tunable parameters must be
declared there rather than hard-coded.

## Verification

- **Static:** SQF is hand-validated against the conventions cheat-sheet; `AntistasiBuilder.exe`
  build not run here (see STATUS). No new globals without the `A3A`/`A3U` namespace; no new
  remoteExec.
- **In-game / MP gates: BLOCKED.** Arma 3, Arma 3 Tools and the build toolchain are **not
  installed on this machine** (no `hemtt`, no Arma). Every in-game claim is therefore
  unverified. See `docs/STATUS.json`. These gates must be run by someone with the toolchain
  before the changes are considered done; they are not marked passed.
