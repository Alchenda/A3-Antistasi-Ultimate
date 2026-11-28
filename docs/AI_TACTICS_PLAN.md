# AI Tactical Improvements — Implementation Plan (round 2)

Follow-on to `docs/AI_AUDIT.md` / `RELEASE_SUMMARY_12.4.4.md`. These build on the group-confidence
backbone (`A3A_fnc_groupConfidence` / `fn_reactSuppression`) already shipped. Conventions follow
`docs/ARCHITECTURE.md`: **original code** (nothing ported), **surgical & toggle-gated** (every new
behavior a single `A3U_` var in `fn_initVarUltimate.sqf`, defaults on, conservative), `A3A_fnc_<name>`
+ two-line header, **server/HC locality** (act where the unit/group is local; route to owners with
`remoteExec [fn, leader _group]`), and **static validation only** — Arma/build toolchain is absent
here, so nothing below is in-game verified (see `docs/STATUS.json`).

> **Excluded by maintainer decision:** re-enabling the commented-out combat-FSM support calls
> (`fn_attackDrillAI.sqf:143,149,155`). Not in scope.

## Scope & file ownership (for the implementation workflow)

Disjoint file sets so parallel work can't collide:

| Area | Owns (edits) | Owns (new files) |
|---|---|---|
| Scaffold | `fn_initVarUltimate.sqf`, `CfgFunctions.hpp`, `fn_initServer.sqf` | — |
| Combat FSM | `fn_attackDrillAI.sqf` | — |
| Combat functions | — | `fn_clearBuilding`, `fn_tacticalGrenade`, `fn_focusFire`, `fn_boundToCover` |
| Morale | `fn_AIreactOnKill.sqf`, `fn_groupConfidence.sqf` | `fn_moraleContagion` |
| Crew bail | `fn_AIVEHinit.sqf` | `fn_crewBail` |
| Garrison support | — | `fn_garrisonMutualSupport` |
| QRF dismount | `fn_findSafeRoadToUnload.sqf`, `fn_createVehicleQRFBehaviour.sqf` | — |

**Cross-agent contracts (exact signatures):**
- `[_units, _nearX, _building] spawn A3A_fnc_clearBuilding`
- `[_unit, _targetPos] call A3A_fnc_tacticalGrenade`
- `[_group, _objectives] call A3A_fnc_focusFire`
- `[_units, _nearX] spawn A3A_fnc_boundToCover`
- `[_group] call A3A_fnc_groupConfidence` → `0..1` (existing; morale agent writes `A3A_groupConfidence`)
- `[_vehicle] spawn A3A_fnc_crewBail`

---

## The items

### #2 — Fireteam building clear (`fn_clearBuilding`, new)
`fn_assaultBuilding.sqf` is a single unit running to the nearest `buildingPos` (~19 lines, no clearing).
**Approach:** new `fn_clearBuilding` — send 2–4 flankers to stack near an entrance, enter, and occupy
`buildingPos` slots in sequence (one covering while the next moves), marking the building `assaulted`
(reuse the existing flag) so only one team assaults. Reuse `buildingPos`, `A3A_fnc_canFight`, and the
bounding-overwatch idea. **Hook:** `fn_attackDrillAI.sqf:279` swaps the `fn_assaultBuilding` spawn for
`[_flankers, _nearX, _building] spawn A3A_fnc_clearBuilding`. **Tunables:** `A3U_tacticalAI_buildingClear`
(true), `A3U_buildingClear_maxUnits` (4). **Risk:** medium (pathing into buildings).

### #3 — Deliberate grenade use (`fn_tacticalGrenade`, new)
No infantry grenade tactics exist anywhere; AI only throw on engine defaults. **Approach:** when an
enemy is in a building/behind hard cover at 12–35 m and the unit holds a frag grenade magazine, consume
one from inventory and spawn the faction frag projectile on a lobbed velocity toward the target,
`setShotParents`/instigator to the unit for correct kill credit. Guards: LOS/arc, min range (don't
frag yourself), per-unit cooldown, chance. **Hook:** called from `fn_attackDrillAI` Assault/AssaultClose
when the target `isBuildingPosition` or in cover. **Tunables:** `A3U_tacticalAI_grenades` (true),
`A3U_grenade_minRange` (12), `A3U_grenade_maxRange` (35), `A3U_grenade_chance` (0.3),
`A3U_grenade_cooldown` (25). **Risk:** highest of the batch — the scripted lob needs in-game validation
(arc/landing). Consuming a real grenade keeps it fair.

### #4 — Focus fire / threat prioritization (`fn_focusFire`, new)
AI pick targets individually via the engine. **Approach:** once per combat tick, score the group's
known objectives (player > AI; MG/AT/leader > rifleman; nearer > farther) and `commandTarget` the group
onto the top one for a few seconds so fire concentrates. Cheap; no per-frame work. **Hook:** one call
near the top of the `objectivesX isNotEqualTo []` branch in `fn_attackDrillAI`. **Tunables:**
`A3U_tacticalAI_focusFire` (true). **Risk:** low–medium (don't over-fixate — time-limit the target).

### #5 — Cover-to-cover advance (`fn_boundToCover`, new)
`fn_coverage` now runs when suppressed (shipped) but on the advance units beeline. **Approach:** during
Assault (150–50 m), move the non-base-of-fire movable units between `fn_coverage` points toward the
enemy instead of straight in, in short bounds. **Hook:** called from the Assault branch of
`fn_attackDrillAI`, gated so it doesn't fight the flank/building logic (skip if maneuvering). **Tunables:**
`A3U_tacticalAI_coverAdvance` (true), `A3U_coverAdvance_cooldown` (20). **Risk:** medium.

### #6 — Search-and-sweep after losing contact (`fn_attackDrillAI`, Search state)
On lost contact the group resets to Patrol and forgets. **Approach:** store last contact position
(`A3A_lastContactPos`) whenever `_nearX` is valid; add a `Search` task entered from Assault/AssaultClose
when `_nearX` becomes null but contact was recent — move the group to the last-known position and sweep
for `A3U_search_duration`, then revert to Patrol. **Hook:** new state branch in the FSM + a store line.
**Tunables:** `A3U_tacticalAI_searchSweep` (true), `A3U_search_duration` (60), `A3U_search_radius` (40).
**Risk:** medium (new FSM state — must respect the single-controller guard already in the file).

### #7 — Casualty & leader-death morale (`fn_AIreactOnKill`)
Kills don't feed the confidence system. **Approach:** in `fn_AIreactOnKill` (already runs per kill with
group context), drop `A3A_groupConfidence` by `A3U_casualty_confHit` for any loss, and by the larger
`A3U_leaderDeath_confHit` if the killed unit was the group's leader (detect via a stored leader flag or
`_unit == leader _group` before reassignment). **Hook:** add after the existing overrun-morale block
(`fn_AIreactOnKill.sqf:72-91`). **Tunables:** `A3U_tacticalAI_casualtyMorale` (true),
`A3U_casualty_confHit` (0.1), `A3U_leaderDeath_confHit` (0.3). **Risk:** low.

### #8 — Morale contagion (`fn_moraleContagion`, new server loop)
Groups don't react to friendlies breaking/winning nearby. **Approach:** a server loop (mirrors
`fn_groundDetection` structure) that, every `A3U_contagion_interval`, for each enemy group reads the
confidence of friendly groups within `A3U_contagion_radius` and nudges its own toward theirs (a routed
neighbor spreads fear; a winning one steadies). Locality-routed. **Hook:** spawned from `fn_initServer`.
**Tunables:** `A3U_tacticalAI_moraleContagion` (true), `A3U_contagion_interval` (12),
`A3U_contagion_radius` (120), `A3U_contagion_rate` (0.03). **Risk:** medium (feedback loops — keep the
rate small and clamp).

### #9 — Rally (`fn_groupConfidence`)
Confidence recovers at a flat rate. **Approach:** in the lazy-recovery getter, recover faster when a
living leader is within `A3U_rally_radius` (models rallying), slower if the leader is dead. **Hook:**
`fn_groupConfidence.sqf` recovery line. **Tunables:** `A3U_tacticalAI_rally` (true), `A3U_rally_radius`
(50), `A3U_rally_recoverMul` (2). **Risk:** low.

### #10 — QRF tactical dismount standoff (`fn_findSafeRoadToUnload`, `fn_createVehicleQRFBehaviour`)
Ground QRF already dismounts at a road near the objective, but can unload too close. **Approach:** add
an optional minimum-standoff argument to `fn_findSafeRoadToUnload` (default 0 = unchanged) that rejects
roads closer than the standoff to the destination; `fn_createVehicleQRFBehaviour` passes
`A3U_qrf_minDismountDist` for mechanized/armored unloads so infantry debus at a tactical distance and
advance on foot. **Tunables:** `A3U_tacticalAI_qrfStandoff` (true), `A3U_qrf_minDismountDist` (150).
**Risk:** medium — touches core unload; keep default-equivalent when toggle off.

### #11 — Garrison mutual support (`fn_garrisonMutualSupport`, new server loop)
Garrisons don't help neighbors under attack. **Approach:** a conservative server loop — for each owned
enemy garrison currently in contact (hostiles inside its marker), occasionally task **one** squad from a
single quiet friendly garrison within `A3U_mutualSupport_radius` to move to it; per-pair cooldown so it
can't cascade. Reuses existing group-move; does not spawn new units. **Hook:** spawned from
`fn_initServer`. **Tunables:** `A3U_tacticalAI_mutualSupport` (true), `A3U_mutualSupport_interval` (30),
`A3U_mutualSupport_radius` (1500), `A3U_mutualSupport_cooldown` (300). **Risk:** medium–high (overlaps
the QRF system; keep it minimal and heavily gated).

### #12 — Crew bail from disabled vehicles (`fn_crewBail`, new; `fn_AIVEHinit` trigger)
Enemy crews die inside immobilized/burning vehicles. **Approach:** new `fn_crewBail` reusing the
`unassignVehicle`/`moveOut`/`leaveVehicle` mechanics from `fn_moveOutCrew` (but for enemy crews), then
hand the dismounted crew to `A3A_fnc_attackDrillAI` to fight on foot. **Trigger:** in `fn_AIVEHinit`, a
light per-vehicle watcher on enemy combat vehicles that fires once when `!canMove _veh` or
`damage _veh > A3U_crewBail_damageThreshold` with living crew and enemies near. **Tunables:**
`A3U_tacticalAI_crewBail` (true), `A3U_crewBail_damageThreshold` (0.7). **Risk:** medium.

---

## Verification
Static only (bracket/convention/locality review, `tools/sqf_validate.py` is a disabled stub). Every
master toggle defaults on with conservative magnitudes; the highest-risk items to validate/disable first
in-game are **#3 grenades** (scripted lob), **#11 mutual support** (cascade/QRF overlap), and **#10 QRF
standoff** (core unload). Build with `buildAddons.ps1` and test on a dedicated server + HC.
