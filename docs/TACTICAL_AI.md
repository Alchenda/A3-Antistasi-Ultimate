# Native Tactical AI (DCO-equivalent) — Design & Staged Plan

Goal: bring DCO Soldier FSM-style tactical behavior to Antistasi Ultimate **natively**, in original
code. This is required (not optional) because Antistasi actively **disables LAMBS** per-unit and
flags **DCO/VCOM/ASR/ALiVE** as incompatible (`fn_checkMods.sqf`, `fn_initServer.sqf`,
`fn_initClient.sqf`) — you cannot simply run those mods alongside it. Nothing here is ported; it is
an original implementation inspired by the same behaviors.

## The existing AI (what we build on, not replace)

Antistasi already has **two** server/HC-side systems, and a group runs **one at a time** (both drive
waypoints + combat modes, so they must not run together on one group):

- **`A3A_fnc_attackDrillAI`** (`core/functions/AI/fn_attackDrillAI.sqf`) — a real combat state machine:
  `Patrol → Assault (<150m) → AssaultClose (<50m) → Hide (tank/air/outnumbered)`, with MG suppression,
  `fn_doFlank` flanking, `fn_chargeWithSmoke`, building assault/clear, cross-group target sharing, and
  hide-when-outnumbered. **But it is only attached to QRF, paradrop, airdrop, convoy-ambush and HC
  groups** — not to the bulk of garrison/patrol groups.
- **`A3A_fnc_patrolLoop` / PATCOM** (`patcom/…`) — patrol/movement + `Patrol_Attack/Defend/Area/Water`
  states on a ~30 s tick. This is what nearly every garrison/patrol/mission group runs. Its combat
  state (`Patrol_Attack`) just set COMBAT mode and threw a Search-And-Destroy waypoint at a **random**
  known enemy group.

Supporting pieces already present and reused here: `fn_suppressingFire`, `fn_chargeWithSmoke`,
`fn_doFlank`, `fn_coverage` (cover-object finder), `fn_hideInBuilding`, `fn_surrenderAction`,
`fn_fleeToSide`, `SCRT_fnc_common_panicFlee`, `fn_recallGroup`, `allowFleeing`.

## Principles

- **Additive & reversible.** Enhance existing functions; don't rewrite load-bearing AI. Riskier
  behaviors sit behind a toggle so the default experience can't silently break.
- **MP-safe.** Server/HC only (where AI is local); new globals carry the `A3A_` mod tag; no new
  remoteExec; no per-frame handlers (reactions hang off existing event hooks / 30 s loops).
- **Untestable here = staged + toggled.** Arma isn't runnable in this environment, so each stage is
  small, reviewable, and gated; it must be validated in-game before the next stage.

## Master toggles (in `fn_initVarCommon.sqf`, beside the PATCOM vars)

| Global | Default | Meaning |
|---|---|---|
| `A3U_tacticalAI_overrun` | `true` | DCO-style "overrun" morale weighting on the kill-reaction flee decision |

All tunables are declared in `A3A/addons/core/functions/init/fn_initVarUltimate.sqf` (the single
`A3U_` tunables file). Further stages add their own `A3U_tacticalAI_*` toggles there; promote to GUI
Params later.

## Staged plan

### Stage 1 — IMPLEMENTED (this pass)
1. **Threat prioritization** — `patcom/…/fn_patrolAttack.sqf`: attack the **nearest** known enemy
   group instead of a random one, so groups advance on the closest threat. Default-on, strict
   improvement, no toggle.
2. **Overrun morale (DCO signature)** — `core/functions/AI/fn_AIreactOnKill.sqf`: the existing flee
   roll now also weighs **local force balance** (nearby enemies vs. surviving members). Badly
   outnumbered → rout sooner; still holding the numbers → stand and fight. Conservative nudge
   (±0.3/+0.6 on the existing value, clamped 0..1), gated by `A3U_tacticalAI_overrun`.

### Stage 2 — PLANNED: cover use ("Fighting Positions") + suppression gating
- A new reactive "get to cover under fire" behavior (distinct from the wounded-only `fn_unitGetToCover`,
  whose `<300m` guard is correct for its own use). Hook off a `FiredNear`/suppression signal; use
  `fn_coverage` to pick a nearby cover object; don't order a suppressed unit to maneuver.
- Gate: `A3A_tacticalAI_cover`.

### Stage 3 — IMPLEMENTED: tactical brain for garrison/patrol groups
- Built as its own per-group script rather than either option sketched here: on contact a PATCOM
  group is handed to `A3A_fnc_tacBrain` (assess → pick one tactic → act → report by radio) and handed
  back when the fight is over. It respects the `A3A_AIScriptHandle` single-controller guard. Design,
  tunables and verification status: **`docs/TACTICAL_BRAIN.md`**.
- Gates: `A3U_tacticalAI_brain`, `A3U_tacticalAI_radio`, `A3U_tacticalAI_danger`.

### Stage 4 — PLANNED: organized retreat & regroup
- Beyond flee-off-map/surrender: fall back to the nearest defensible friendly position and reform,
  so routed groups become a fighting retreat rather than deletion bait.
- Gate: `A3A_tacticalAI_retreat`.

### Stage 5 — PLANNED: DCO "extras" (lower priority, niche)
- AI planting explosives on fortifications; crewing/stealing abandoned turreted vehicles. Evaluate
  value vs. Antistasi's existing systems before building.

## Verification

Each stage is hand-validated against the code only. **In-game/MP validation is BLOCKED here** (no
runnable Arma) — see `docs/STATUS.json`. Suggested in-game checks per stage are noted there. No stage
is "done" until tested on a dedicated server with a headless client.
