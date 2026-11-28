# Release 12.4.5 — Summary

Version bumped: **12.4.4.0 → 12.4.5.0** (`A3A/addons/core/Includes/script_version.hpp`).

Second AI tactics pass (branch `feature/ai-audit-implementation`), building on 12.4.4's
group-confidence system. This is the implementation of [`docs/AI_TACTICS_PLAN.md`](AI_TACTICS_PLAN.md);
read that for per-item hook points and risk notes. Every new behavior is a single `A3U_` toggle in
`fn_initVarUltimate.sqf`, defaults on with conservative magnitudes.

> **Maintainer exclusion:** re-enabling the commented-out combat-FSM support calls
> (`fn_attackDrillAI.sqf`) was explicitly **not** done.

---

## Headline behaviors

- **Fireteam building clears** (`fn_clearBuilding`) — AI clear a building as a stacked team (one covers
  while the next moves to a distinct interior position) instead of a lone unit rushing in.
- **Grenade use** (`fn_tacticalGrenade`) — a unit frags an enemy holed up in cover/a building, consuming
  a real grenade from its inventory and lobbing it over cover.
- **Focus fire** (`fn_focusFire`) — a group concentrates on the highest-priority target (players,
  MG/AT gunners, leaders) rather than everyone picking their own.
- **Cover-to-cover advance** (`fn_boundToCover`) — riflemen bound between cover on the approach instead
  of beelining into fire.
- **Search after lost contact** (`fn_attackDrillAI` Search state) — a group that loses its target sweeps
  the last-known position before standing down.
- **Deeper morale** — casualties (and especially leader death) shake a group's confidence
  (`fn_AIreactOnKill`); morale spreads between nearby friendly groups (`fn_moraleContagion`, a
  mathematically contractive diffusion loop); groups rally faster near a living leader
  (`fn_groupConfidence`).
- **Garrison mutual support** (`fn_garrisonMutualSupport`) — a garrison under attack pulls a single
  squad from one quiet neighbor; cooldown-gated and never empties the donor.
- **Crew bail** (`fn_crewBail`) — enemy crews abandon an immobilized/burning vehicle and fight on foot.
- **Tactical QRF dismount** — mechanized/armored QRF debus their infantry at a standoff distance and
  advance on foot (`fn_findSafeRoadToUnload` + `fn_createVehicleQRFBehaviour`).

---

## Tunables (all in `fn_initVarUltimate.sqf`)

| Variable | Default | Meaning |
|----------|---------|---------|
| `A3U_tacticalAI_buildingClear` | `true` | Fireteam building clear (vs lone rush). |
| `A3U_tacticalAI_grenades` | `true` | Grenade an enemy in cover/a building (`A3U_grenade_*` tune range/chance/cooldown). |
| `A3U_tacticalAI_focusFire` | `true` | Concentrate fire on the top-priority target. |
| `A3U_tacticalAI_coverAdvance` | `true` | Cover-to-cover approach. |
| `A3U_tacticalAI_searchSweep` | `true` | Sweep the last-known position on lost contact. |
| `A3U_tacticalAI_casualtyMorale` | `true` | Casualty/leader-death confidence hits. |
| `A3U_tacticalAI_moraleContagion` | `true` | Morale spreads between nearby friendly groups. |
| `A3U_tacticalAI_rally` | `true` | Faster confidence recovery near a living leader. |
| `A3U_tacticalAI_mutualSupport` | `true` | One quiet garrison reinforces an attacked neighbor. |
| `A3U_tacticalAI_crewBail` | `true` | Crews bail from disabled vehicles. |
| `A3U_tacticalAI_qrfStandoff` | `true` | QRF dismount at a standoff (`A3U_qrf_minDismountDist`, 150 m). |

See the `TACTICAL AI - ROUND 2` section of `fn_initVarUltimate.sqf` for every sub-parameter.

---

## Files

**New** (`A3A/addons/core/functions/AI/`): `fn_clearBuilding`, `fn_tacticalGrenade`, `fn_focusFire`,
`fn_boundToCover`, `fn_moraleContagion`, `fn_crewBail`, `fn_garrisonMutualSupport`.

**Modified:** `fn_attackDrillAI` (focus/cover/building/grenade hooks + Search state), `fn_AIreactOnKill`
(casualty/leader morale), `fn_groupConfidence` (rally), `fn_findSafeRoadToUnload` +
`fn_createVehicleQRFBehaviour` (dismount standoff), `fn_AIVEHinit` (crew-bail trigger),
`fn_initVarUltimate` / `CfgFunctions.hpp` / `fn_initServer` (tunables, registration, loop spawns).

Commit: `AI tactics round 2: buildings, grenades, morale, crew bail, QRF`.

---

## Verification

- **Build: PASSES.** `Tools\Builder\buildAddons.ps1` (hemtt) packed and signed all **15 addon PBOs**
  (incl. `core.pbo`, `patcom.pbo`, `ultimate.pbo`) with **no error or warning lines** — the first
  release built on-machine; the toolchain was absent for 12.4.1–12.4.4.
  - **What this proves:** all configs (incl. the 7 new `CfgFunctions` registrations), the preprocessor
    (`#include`, `FIX_LINE_NUMBERS`, macros), and packaging are valid.
  - **What it does NOT prove:** hemtt packs SQF without compiling it, so **runtime SQF behavior is still
    unvalidated**. In-game testing on a dedicated server + headless client is still required.
- **Static:** all changed/new files bracket-balanced; new function headers correct; one real bug caught
  and fixed in review (`fn_tacticalGrenade` was double-converting `eyePos` ASL→ASL, spawning grenades at
  the wrong altitude).

## Test first in-game (highest risk)
1. **`A3U_tacticalAI_grenades`** — the scripted grenade lob; the ballistic arc (drag/spawn-offset) will
   need live tuning. Throw at a known cover point with friendlies nearby.
2. **`A3U_tacticalAI_mutualSupport`** — watch for cascade / overlap with the existing QRF system.
3. **`A3U_tacticalAI_qrfStandoff`** — touches the core QRF unload path.

All toggles are live `missionNamespace` vars — behavior can be bisected without a rebuild.
