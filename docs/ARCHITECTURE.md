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

## The target systems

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

- **Current design (skill-based missile defence, supersedes the dice-roll decoy for player pilots):**
  `A3A_fnc_airDefenceInit` attaches the handlers on every machine; the server starts one
  `A3A_fnc_airMissileTrack` per inbound missile (`A3A_fnc_airMissileIncoming` de-duplicates) and
  evaluates `A3A_fnc_airMissileEval` every `A3U_missileTick`. A missile is beaten by flying:
  - radar seeker: missile on the wing (within `A3U_missileNotchAngle` of the beam) with
    countermeasures in the air for `A3U_missileNotchTime`;
  - heat seeker: countermeasures inside `A3U_missileFlareMaxDist` while not flying straight at or
    away from it, for `A3U_missileFlareTime`;
  - any missile: terrain in the way (`A3U_missileMaskTime`), ground clutter for plane-fired
    missiles (`A3U_airJetLockBreakAlt` + `A3U_missileDeckTime`, checked for the whole flight, not
    only at launch), or no longer gaining on the aircraft (`A3U_missileOutrun*`).
  A beaten missile is turned away by script (`A3A_fnc_airMissileSteer`: seeker cleared every tick,
  velocity swung `A3U_missileDeflectAngle` off the aircraft). Measured on the test server:
  `setMissileTarget objNull` + `setMissileTargetPos`, as the legacy decoy does, leaves an AMRAAM-D
  pointing at the aircraft and it passes within metres. The crew see a running
  warning (seeker, clock direction, time to impact, what to do, progress) and the result
  (`A3A_fnc_airThreatHUD`), and are told when a fighter commits to them (`A3A_fnc_airThreatCall`,
  from `fn_SUP_ASFRoutine`). AI-flown friendly aircraft keep the `A3U_airFlareDecoyChance` roll.
  `A3U_missileDefence_enabled = false` restores the earlier behaviour. Test gate:
  `Tools\airdef_selftest\run_selftest.ps1` (rules with synthetic vectors, seeker classification,
  and AI jets firing a real missile on a local dedicated server; it cannot cover the crew display
  or a missile owned by another machine). Each player can hide the warning for themselves:
  Addon Options > [Antistasi Ultimate] > "Show Incoming Missile Warnings"
  (`A3U_setting_missileWarning`, a per-client CBA setting in `ultimate\functions\cba\fn_settings.sqf`).

- **Enemy fighter weapons discipline (`A3A_fnc_asfFireControl`, spawned by `fn_SUP_ASFRoutine`):**
  the engine AI still flies the fighter and uses its gun, but every air-to-air missile is held
  (pylon emptied with `setAmmoOnPylon`) and handed back one round at a time when the rules allow,
  fired with `fireAtTarget`. Measured on the test server: the AI never fires a held missile, and a
  round handed back with `fireAtTarget` leaves within half a second, guided, even with the target
  far off the nose - so the cone check is the script's job. A round only leaves from the pylon the
  launcher is loaded from (the first one carrying that weapon), so every shot of a kind goes
  through that pylon.
  - Load by war tier: `A3U_asfRadarByTier` / `A3U_asfIRByTier` (no radar missiles before tier 4).
  - Radar shot: jets only (never helicopters or aircraft slower than `A3U_asfRadarMinTargetSpeed`),
    between `A3U_asfRadarMinRange` and `A3U_asfRadarMaxRange`, after a lock built by
    `A3A_fnc_asfLockStep` over `A3U_asfLockTime` (clear line of sight, target inside
    `A3U_asfRadarCone`, target above `A3U_airJetLockBreakAlt`). The hunted crew see the lock build
    (`A3A_fnc_airThreatHUD` "LOCK") and can break it.
  - Heat seeker: inside `A3U_asfIRMaxRange`, target inside `A3U_asfIRCone` for `A3U_asfIRTime`.
  - One missile in the air at a time and `A3U_asfShotGap` seconds between launches.
  `A3U_asfFireControl_enabled = false` leaves the engine in charge. Aircraft whose missiles are not
  on pylons are not covered. Covered by the same test gate.

- **Enemy fighter fight (`A3A_fnc_asfFight`, called by `fn_SUP_ASFRoutine` for each target):** the
  fighter no longer sits on one "destroy" waypoint until its target is dead. The fight runs in
  states decided by `A3A_fnc_asfFightStep` (pure, driven with made-up numbers in the test gate):
  - INGRESS / LONGSHOT / MERGE: it attacks. Beyond `A3U_asfVectorRange` it is steered at the
    aircraft with a move waypoint (measured: past about 12 km the engine loses a revealed aircraft
    within seconds and ticks a "destroy" waypoint off); inside it the engine AI attacks. MERGE
    starts inside `A3U_asfMergeRange`.
  - EXTEND: after a pass (inside `A3U_asfPassRange`, then opening) or `A3U_asfMergeTime` in the
    close fight it runs straight out to `A3U_asfExtendDist`, careless and holding fire, before
    turning back in. This is the hunted pilot's window. Measured: a jet in combat mode ignores a
    move waypoint, so running out needs careless + hold fire; back in combat it is nose-on in
    about 12 s.
  - SEARCH: `A3A_fnc_asfContactStep` counts how long the fighter has gone without seeing the
    aircraft (line of sight, and above `A3U_airJetLockBreakAlt` or inside `A3U_asfVisualRange`).
    After `A3U_asfSearchAfter` it stops attacking and orbits where the aircraft was heading;
    seen again, it attacks again.
  - RTB: lost for `A3U_asfLoseTime` (or outrun out of the support zone), out of missiles, damaged
    past `A3U_asfBreakOffDamage`, or past `A3U_asfFightTime`. The fighter flies home and every
    rebel gets a notice, as for a fighter shot down. A killed target sends it back to its patrol.
  Values given as `[a, b]` are for war tier 1 and 10. The hunted crew are told when it runs out
  and when it loses them (`A3A_fnc_airThreatHUD` "FIGHTER"). `A3U_asfFight_enabled = false`
  restores the single waypoint. Covered by the same test gate with real jets (a whole fight, losing
  the fighter, damage, kill, out of missiles, a 15 km ingress); the support routine itself and
  everything a player sees are not.

### 5. Enemy AI spots/tracks player aircraft as well at night as at noon

- **The gap:** nothing in the mod ties aircraft detection to darkness. A flying player aircraft is
  spotted and tracked by enemy AI exactly as well at 03:00 as at midday. The only night awareness
  concession is the generic no-NVG ground-unit spotting cut (`fn_NATOinit.sqf:252-253`); air is
  unaffected, and the spawn-time air reveal (`fn_NATOinit.sqf:274-280`) hands any AA gunner / MANPAD
  carrier a crisp `reveal [air, 1.5]` regardless of the hour.
- **Fix (implemented):** a server-side loop `A3A_fnc_nightAirStealth`
  (`core/functions/AI/fn_nightAirStealth.sqf`, spawned from `fn_initServer.sqf`) degrades enemy
  knowledge of flying `teamPlayer` aircraft at night, scaled by a darkness strength `0..1` and by
  range. Darkness comes from `getLighting` ambient brightness (folds in moon phase + overcast, same
  source `A3A_fnc_isDaytime` trusts) boosted by fog via `A3A_fnc_fogCheck`; daylight is
  short-circuited cheaply via `A3A_fnc_isDaytime`. Per qualifying enemy group, scaled by
  `dark × range`:
  - **(a) brief lose-sight / reacquire** — a probabilistic `forgetTarget`; the engine re-spots if LOS
    holds, so contact flickers rather than being wiped.
  - **(b) knowledge ceiling** — caps how high `knowsAbout` may climb (tighter the farther away), so a
    dark fast mover can't be perfectly tracked from distance (also a `forgetTarget` when over ceiling).
  - **(c) deception** — `A3A_fnc_nightAirDecoy` (remoteExec'd to the group owner) plants a hidden,
    inert, disposable decoy of the aircraft's side at a wrong position along a wrong heading (same
    altitude, so it reads as a false air contact) and `reveal`s it to the group, so the side slews onto
    empty air. The decoy is frozen (`enableSimulationGlobal false`), `allowDamage false` (no kill
    credit), AI-disabled, and self-deletes after `A3U_nightAir_decoyTTL`; a per-machine
    `A3U_nightAir_decoyMaxActive` cap stops a firefight spawning a swarm. This replaces the original
    `createTarget` relay, which is **unimplemented in the engine** (Arma 3 v0.50+) and raised a
    compile-time parse error that killed the whole loop — `try/catch` can't catch a parse error.
    **Shipped enabled**; validate the slew behaviour in-game.
  - **Radar exemption:** groups with a `radarType` 2/4 vehicle (same test as `fn_AIVEHinit.sqf:26`) are
    **fully exempt** — radar isn't blinded by darkness. Also gates the `fn_NATOinit.sqf` spawn reveal:
    at night a non-radar spotter gets a weak reveal (`A3U_nightAir_spawnReveal`, 0.3) and none at all
    for high-flying aircraft; radar vehicles keep the stock `1.5`.
- **Locality:** enemy groups are owned by the server or a headless client; every knowledge op is
  routed to the owner with `remoteExec [fn, leader _group]`. Scope is tight — only `teamPlayer`
  aircraft and only `Occupants`/`Invaders` groups are touched.

## Tunables

All gameplay parameters that deviate from stock Antistasi live in a single file,
`A3A/addons/core/functions/init/fn_initVarUltimate.sqf`, under the `A3U_` namespace (registered
in `CfgFunctions.hpp`, called from the end of `fn_initVarCommon.sqf` so it runs on both client and
server). Covers all five systems above plus the tactical-AI knobs. The function bodies read each
value via `missionNamespace getVariable ["A3U_xxx", <default>]`; new tunable parameters must be
declared there rather than hard-coded.

## Verification

- **Static:** SQF is hand-validated against the conventions cheat-sheet and passes the in-repo
  `tools/sqf_validate.py` bracket/semicolon checker; `AntistasiBuilder.exe` build not run here (see
  STATUS). No new globals without the `A3A`/`A3U` namespace. System 5 adds locality-routed
  `remoteExec` of knowledge ops (`forgetTarget`/`createTarget`) to the owning machine via
  `leader _group` — the established idiom; `CfgRemoteExec` is open on this mission.
- **In-game / MP gates: BLOCKED.** Arma 3, Arma 3 Tools and the build toolchain are **not
  installed on this machine** (no `hemtt`, no Arma). Every in-game claim is therefore
  unverified. See `docs/STATUS.json`. These gates must be run by someone with the toolchain
  before the changes are considered done; they are not marked passed.
