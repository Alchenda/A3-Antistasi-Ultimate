# Release 12.4.4 — Summary

Version bumped: **12.4.3.0 → 12.4.4.0** (`A3A/addons/core/Includes/script_version.hpp`).

This release is themed around a **full AI pass** (branch `feature/ai-audit-implementation`): making
Antistasi perform better late-game when the map is full of AI, making enemy AI behave more like real
soldiers under fire, and giving squads coordinated tactics. It is the implementation of the audit in
[`docs/AI_AUDIT.md`](AI_AUDIT.md) — read that for the per-finding detail and `file:line` citations.

> **Status / caveat up front:** every behavior and balance change here is **unvalidated in-game** —
> Arma 3 and the build toolchain are not available on the machine this was written on (see
> `docs/STATUS.json`). The code is hand-validated (bracket balance, convention, static review) and the
> changes are **surgical and toggle-gated** (defaults on, conservative magnitudes), but this must be
> built with `buildAddons.ps1` and tested on a dedicated server + headless client before the defaults
> are trusted. Nothing here is "verified working," only "reads correctly." Every deviation is a single
> `A3U_` variable in `fn_initVarUltimate.sqf`, so behavior can be tuned or disabled live without a
> rebuild.

---

## Headline 1: Late-game performance when players spread across the map

### The problem
Late-game, with many AI entities, performance degrades badly — worst when the squad is spread out, and
on a listen/local host (no headless client) it lands entirely on the one machine. The cost was a
handful of **full map-wide unit scans on hot loops**, and **no bound** on how much AI could be fully
simulated at once.

### What changed
- **Spawn/despawn loop no longer walks every unit repeatedly.** `fn_distance` built a fresh
  `forEach allUnits` up to six times per marker state-change; it now builds **one** unit-by-marker
  index per sweep and reuses it. (`A3U_perf_markerIndex`, default on; toggle off to revert exactly.)
- **Engagement-based garrison dormancy — the key fix for the "spread out = perf tanks" symptom.** A
  fully-simulated garrison is kept hot within ~1000 m of *any* player, even when nobody is actually
  attacking it. Now, a spawned garrison with **no hostile within ~300 m** idles its pathfinding/patrol
  AI (`disableAI "PATH"`) — units stay present and **still aim and fire if approached** — and wakes to
  full AI on contact. Pathfinding is Arma's single most expensive AI subsystem; this reclaims it from
  garrisons nobody is engaging without weakening them as a defensive obstacle.
  (`A3U_dormancy_enabled`, `A3U_dormancy_wakeRadius`.)
- **Optional aggregate soft cap** on active AI (`A3U_maxActiveAISoft`, default **0 = off**): when set,
  the spawner defers brand-new activations for uncontested markers while over budget; never despawns an
  active fight.
- **Smaller hot-loop cleanups:** removed a redundant per-tick all-units scan from the PATCOM enemy
  detection; added a yield + short-TTL cache to the combat-AI loop; replaced several map-wide
  `forEach allUnits` / `allUnits select {distance}` with native `inAreaArray`/`nearEntities` (troop
  insertions, vehicle theft, friendly lookups, spawn-time air reveal).

### Note on headless clients
Garrison AI **is** already offloaded to headless clients (the scheduler sends each garrison's create
function to the least-loaded machine). The orchestrator (`fn_distance`) is server-only and
un-offloadable, which is why the fixes above target *its* cost directly, and why a listen host benefits
most.

---

## Headline 2: AI reacts to being under fire (suppression & confidence)

Previously the combat AI had **no concept of being shot at** — no `FiredNear` reaction on any combat
unit, and no morale state beyond the engine `courage` skill. Now each group carries a **confidence**
value (0 routed … 1 full, lazily recovered over time), decayed by incoming fire:

- **Accuracy degrades** while suppressed (restored a few seconds after fire lifts).
- **Units break for cover** — the existing cover-finder (`fn_coverage`), previously dead in a real
  firefight, now runs for suppressed units.
- **Self-smoke** — heavily-suppressed, exposed units pop concealment smoke toward the threat.
- **Less willing to flank** — a suppressed group holds instead of maneuvering into fire.
- **Special forces hold their nerve** — SF/elite take reduced confidence decay and keep pressing.

Master toggle `A3U_tacticalAI_suppression`.

---

## Headline 3: Ground detection realism

A new server-side loop (`fn_groundDetection`, modelled on the existing night-air-stealth system) ties
enemy spotting of players on foot to what the player is actually doing:

- **Suppressors help** — firing a suppressed weapon shrinks the range at which it blows your cover
  (undercover break radius 300 m → `A3U_suppressorBreakDist`, default 50 m).
- **Flashlights/IR at night hurt** — a weapon light or IR laser in the dark raises enemy awareness.
- **Smoke conceals** — standing in a smoke cloud degrades enemy tracking (day or night).
- **Darkness & fog** — a mild knowledge ceiling at range on dark/foggy nights (close-range combat is
  deliberately left untouched so players don't become invisible).

Master toggle `A3U_groundDetection_enabled`. The knowledge-reduction paths (smoke, night/fog) are the
most balance-sensitive part — validate before trusting the default.

---

## Headline 4: Coordinated squad tactics

Built on the confidence system above:

- **Bounding overwatch** — when a squad flanks, a base-of-fire element now **suppresses the enemy while
  the maneuver element moves**, lifting on arrival. (`A3U_tacticalAI_boundingOverwatch`)
- **Special-forces flanking** — SF/elite use a wider, more aggressive flank envelope.
  (`A3U_tacticalAI_sfTactics`, `A3U_sf_flankAngle`)
- **Building cover under fire** — a suppressed group near a building pulls its riflemen inside for
  cover/elevation while the MGs keep suppressing. (`A3U_tacticalAI_buildingCover`)
- **Sector watch** — fortified units face outward on distinct arcs to cover different approaches.
  (`A3U_tacticalAI_sectorWatch`)
- **Organized fighting withdrawal** — a badly-broken group falls back toward friendly ground **keeping
  its weapons and cohesion**, then reforms, instead of only turtling in place or routing off-map.
  (`A3U_tacticalAI_withdraw` — **the highest-risk toggle**; disable it first if retreats misbehave.)

---

## Tunable settings — all in one file: `A3A/addons/core/functions/init/fn_initVarUltimate.sqf`

Every deviation from stock is a named `A3U_` variable read at runtime. Headline new knobs:

### Performance
| Variable | Default | Meaning |
|----------|---------|---------|
| `A3U_perf_markerIndex` | `true` | Use the per-sweep unit index in `fn_distance` instead of repeated `allUnits` walks. |
| `A3U_dormancy_enabled` | `true` | Idle pathfinding on garrisons with no hostile nearby (they still fire). |
| `A3U_dormancy_wakeRadius` | `300` | Distance (m) a hostile must approach to wake a dormant garrison. |
| `A3U_maxActiveAISoft` | `0` | Aggregate soft cap on active AI; `0` = disabled. |

### Suppression / confidence
| Variable | Default | Meaning |
|----------|---------|---------|
| `A3U_tacticalAI_suppression` | `true` | Master toggle for the whole suppression/confidence system. |
| `A3U_supp_confDecayPerHit` | `0.08` | Confidence lost per close round. |
| `A3U_supp_confRecoverRate` | `0.03` | Confidence recovered per second out of contact. |
| `A3U_supp_accuracyPenalty` | `0.4` | Aim-skill reduction while suppressed. |
| `A3U_supp_coverChance` / `A3U_supp_smokeChance` | `0.5` / `0.25` | Chance a suppressed unit seeks cover / pops smoke. |
| `A3U_supp_flankThreshold` | `0.5` | Confidence below which a group won't flank. |
| `A3U_supp_sfResist` | `0.5` | SF/elite take this fraction of normal confidence decay. |

### Ground detection
| Variable | Default | Meaning |
|----------|---------|---------|
| `A3U_groundDetection_enabled` | `true` | Master toggle for the ground spotting-realism loop. |
| `A3U_suppressorBreakDist` | `50` | Undercover break radius (m) when firing suppressed (vs 300 unsuppressed). |
| `A3U_flashlightRevealBoost` | `1.5` | Added enemy knowledge when a light/IR is on at night. |
| `A3U_smokeConcealRadius` / `A3U_smokeConcealStrength` | `25` / `0.6` | Smoke concealment zone and strength. |
| `A3U_groundDet_nightCeilDist` | `250` | Distance beyond which the night/fog knowledge ceiling applies. |

### Coordinated tactics
| Variable | Default | Meaning |
|----------|---------|---------|
| `A3U_tacticalAI_boundingOverwatch` | `true` | Base-of-fire suppresses while flankers move. |
| `A3U_tacticalAI_sfTactics` / `A3U_sf_flankAngle` | `true` / `60` | SF/elite wider flank envelope. |
| `A3U_tacticalAI_buildingCover` | `true` | Suppressed groups take building cover. |
| `A3U_tacticalAI_sectorWatch` | `true` | Fortified units cover distinct arcs. |
| `A3U_tacticalAI_withdraw` | `true` | Organized fighting withdrawal (highest-risk). |

Also: `A3U_decoyScanRadius` 2500→**1500** and `A3U_decoyTickInterval` 0.1→**0.25** (missile-decoy loop
perf). See the comments in `fn_initVarUltimate.sqf` for the complete list.

---

## Files changed

**New functions** (`A3A/addons/core/functions/AI/`):
- `fn_groupConfidence.sqf` — lazy time-recovered group confidence getter (single source of truth).
- `fn_reactSuppression.sqf` — the suppression reaction (confidence decay, accuracy, cover, smoke).
- `fn_groundDetection.sqf` — ground spotting-realism loop (suppressor / flashlight / smoke / night).
- `fn_fightingWithdrawal.sqf` — organized retreat to friendly ground.

**Modified:**
- `functions/Base/fn_distance.sqf` — per-sweep marker index, engagement dormancy, soft cap.
- `functions/AI/fn_attackDrillAI.sqf` — combat-branch yield + cache; flank gate on confidence;
  building cover; withdrawal trigger.
- `functions/AI/fn_doFlank.sqf` — bounding overwatch; SF flank envelope.
- `functions/AI/fn_hideInBuilding.sqf` — outward sector watch.
- `functions/AI/fn_unitGetToCover.sqf` — `_forced` path so cover-seeking works in combat.
- `functions/AI/fn_decoyIncomingMissile.sqf` — hoisted per-tick reads; tighter defaults.
- `functions/CREATE/fn_NATOinit.sqf` — `FiredNear` suppression hook; per-group (not per-unit) air reveal.
- `functions/CREATE/fn_vehKilledOrCaptured.sqf`, `functions/AI/fn_getNearFriendly.sqf`,
  `fn_fastrope.sqf`, `fn_fastropeVTOL.sqf`, `fn_orbitalLanding.sqf` — native spatial queries.
- `functions/init/fn_initClient.sqf` — suppressor-aware undercover break radius.
- `functions/init/fn_initServer.sqf` — spawns `fn_groundDetection`.
- `functions/init/fn_initVarUltimate.sqf` — all new `A3U_` tunables.
- `CfgFunctions.hpp` — registers the four new functions.

Commits on `feature/ai-audit-implementation`:
- perf + suppression + ground-detection
- T-series coordinated tactics

---

## Verification & status
- **Static only.** Bracket/paren/brace balance verified on every changed file; conventions checked; new
  function files carry the mandatory header. The in-repo `tools/sqf_validate.py` is currently a disabled
  stub, so it was not usable as a gate.
- **In-game / MP: BLOCKED.** No Arma or build toolchain on this machine. Not built, not run, not tested.

---

## Follow-ups / known gaps
- **Test the risky toggles first:** `A3U_tacticalAI_withdraw` (groups retreating) and the `A3U_groundDet`
  smoke/night **knowledge-reduction** paths are the most likely to need tuning or disabling. T1 (bounding
  overwatch), T4 (building cover) and all performance fixes are the safest.
- **Deferred from the audit** (need in-game iteration before building): enemy **datalink breadth**
  reduction (`fn_AIVEHinit` — a balance-critical proposal) and **clothing-colour camouflage** (needs a
  uniform→colour table).
- `A3U_suppressorRevealMul` is declared but currently unused — a stub for a future "suppressed shots
  reveal less" refinement.
- Optional: promote the most useful `A3U_` tactical/perf knobs to in-game `Params.hpp` settings.
- Pre-existing (not introduced here): `fn_orbitalLanding.sqf`, `fn_getNearFriendly.sqf`,
  `fn_unitGetToCover.sqf` lack the standard two-line function header; left as-is to keep the diff surgical.
