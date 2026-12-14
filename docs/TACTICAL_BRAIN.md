# Antistasi Ultimate — Tactical Brain: Architecture & Approach

> Scope note: this document covers the **leader-level combat brain for garrison and patrol
> groups**, the piece listed as "Stage 3 — PLANNED" in `docs/TACTICAL_AI.md`. It follows the
> conventions and locked decisions of `docs/ARCHITECTURE.md`:
> - Work **in place** inside `A3A/addons/` with the existing build tooling.
> - **Original code only.** The feature set was chosen after reading the public feature
>   descriptions of *LAMBS Danger.fsm* (contact → assess → tactic at leader level, individual
>   danger reactions, information sharing by radio, opt-in reinforcement). **No code is ported**:
>   LAMBS is GPLv2 with extra restrictions, and this implementation shares none of its source,
>   structure or naming. It is also a different design: LAMBS replaces the engine's per-unit
>   danger FSM, this is a per-group script that exists only while a group is in contact.
> - **Surgical, reviewable** changes to existing files (8 files, about 70 lines of hooks, plus
>   the tunables blocks); the feature itself lives in 26 new functions. Every piece has its own
>   toggle.
> - Antistasi keeps LAMBS disabled on its own AI, so the two never fight over a group.

## Units & conventions (for reference)

- As `docs/ARCHITECTURE.md`: `A3A_fnc_<name>` in `fn_<name>.sqf`, two-line header, distances in
  metres, `knowsAbout` is `0..4`, tunables are `A3U_` variables declared in
  `core/functions/init/fn_initVarUltimate.sqf`.
- All new functions are `A3A_fnc_tac*` in `core/functions/AI/`, registered in
  `core/CfgFunctions.hpp`.
- Locality: everything runs **where the group is local** (server or the owning headless client)
  and checks `local`. Nothing here is server-only.
- State is kept in namespaced variables: group `A3A_tac*` (e.g. `A3A_tacBrainActive`,
  `A3A_tacTraits`, `A3A_tacTactic`), unit `A3A_tac*` (`A3A_tacTouched`, `A3A_tacDest`,
  `A3A_tacHeld`, `A3A_tacStance`).
- **Single controller.** A group is run by exactly one of: PATCOM (`A3A_fnc_patrolLoop`),
  `A3A_fnc_attackDrillAI` (group var `A3A_AIScriptHandle`), or the brain
  (`A3A_tacBrainActive`). The brain refuses groups that have `A3A_AIScriptHandle` and lets go
  the moment one appears.
- **Knowledge-fair.** The brain only reads what the group itself knows: `targets` /
  `targetKnowledge` *believed* positions and ages, never a true position. This keeps it
  consistent with the fairness systems of `docs/ARCHITECTURE.md` (1, 2, 5).

## The target systems

### 1. Garrison and patrol groups have no tactics in contact

- **Gap:** nearly every enemy group a player meets (garrisons, town and road patrols, plus rebel
  AI garrisons) is run by PATCOM. In contact PATCOM's whole answer is
  `patcom/.../fn_patrolAttack.sqf`: COMBAT / RED / FULL and one search-and-destroy waypoint on the
  nearest known group. The richer state machine (`fn_attackDrillAI`) only ever runs on QRF,
  airborne, convoy and HC-commander groups. PATCOM also re-evaluates a group only every
  `(count allUnits / 2) * 1.2` seconds — a minute or more in a busy mission.
- **Fix (implemented): a tactical brain per group in contact** — `A3A_fnc_tacBrain`. It is a
  short-lived script started by `A3A_fnc_tacWake`; it takes the group over from PATCOM for the
  length of the fight and hands it back afterwards (`A3A_fnc_tacRelease`). A group that is not in
  contact has no brain and costs nothing. Every `A3U_brain_tick` (5 s) it runs a section
  leader's cycle:

  | Step | Function | What happens |
  |---|---|---|
  | contact | `tacContactDrill` | immediate action: down, face the threat, shake out into line; a few seconds for the leader to take it in |
  | assess | `tacAssess` | one hashmap of what the group *believes*: who, where, how old, how many, armour / air, force ratio, losses, confidence, own AT / MG / radio, under fire or holding the initiative |
  | decide | `tacSelect` | one tactic, by utility score |
  | act | `tac<Tactic>` | the tactic's own non-blocking routine issues orders |
  | report | `tacRadioReport` | tell the neighbours (system 3) |

- **Tactics** (each is one function, called once per tick with the situation and its own state
  map, returning "finished" or not):

  | Tactic | When it scores well | What the group does |
  |---|---|---|
  | `HOLD` | garrisons; long range; cautious leaders; just withdrew | everyone to individual cover facing the threat (buildings count), garrisons pull back to their post, aimed fire only |
  | `SUPPRESS` | mid range, has an MG, enemy visible | cover, then area fire on the believed positions of the three nearest ground targets |
  | `FLANK` | aggressive, has the numbers, mid range, ≥ 2 riflemen | base of fire (leader, MG, marksmen, AT, medic) fixes; the riflemen swing wide through a mid point to a form-up point off the enemy's side, then go in while the fire lifts |
  | `ASSAULT` | close, clear advantage, confident; attack-order groups | two teams alternate bounds, the halted one suppresses; final rush with smoke. Enemy in a building: grenade, then the existing room-clearing drill |
  | `AMBUSH` | enemy known but has not engaged the group yet; disciplined leader | cover, hold fire (combat mode GREEN) until they are inside the spring distance, fire on the group, or patience runs out — then everyone opens up together |
  | `HIDE` | armed armour within 500 m (with or without AT in the group); armed aircraft overhead; hopeless odds | everyone without a useful launcher breaks line of sight, goes prone and holds fire; men whose launcher can hurt the threat are weapons-free and hunt it (AT men work round to the flank of where the armour is *believed* to be); smoke if the armour is close |
  | `WITHDRAW` | confidence below the break point, heavy losses, badly outnumbered | smoke, riflemen fall back first, base of fire covers then follows; rally at a covered point away from the threat (garrisons fall back *to their post* and never abandon it) |
  | `SEARCH` | contact lost | patrols sweep the last known position; garrisons stand to in cover |
  | `REINFORCE` | answering a contact report, until the fight is within `A3U_radio_reinforceStandoff` or the group itself comes under fire | move as a formed group to the reported area, then fight with the normal tactics |
  | `VEHICLE` | the leader is mounted | keep stand-off from infantry in built-up ground, support by fire, smoke and pull back when hit |

- **What keeps it readable rather than twitchy** (`tacSelect`):
  - *commitment* — a tactic is held for `A3U_brain_commitTime` unless something forces a rethink
    (armour or aircraft turn up, the group breaks, the tactic reports itself finished);
  - *inertia* — the tactic in progress gets a small score bonus;
  - *fuzz* — a little noise on every score, so the best answer is not always the one chosen and
    two similar squads do not mirror each other;
  - *personality* (`tacTraits`, drawn once per group) — aggression from the unit tier (militia /
    police / regular / elite, ± a spread) and discipline from the leader's `commanding` skill;
  - *role* — a garrison is tethered to its post, a patrol to its patrol centre
    (`A3U_brain_garrisonLeash` / `A3U_brain_patrolLeash`); neither flanks or assaults an enemy
    beyond the tether, so garrisons cannot be kited out of their base;
  - *failure memory* — a flank or assault that stalls, and a completed withdrawal, bar the same
    tactic for a while (`A3U_brain_flankRetry`, `A3U_brain_withdrawRetry`).
- **Hand-over.** `patcom/.../fn_patrolCommander.sqf` (a) returns immediately while
  `A3A_tacBrainActive` is set, and (b) offers a group with known enemies to `A3A_fnc_tacWake`
  before falling back to the stock attack order. `tacWake` declines — and stock PATCOM behaviour
  applies unchanged — when the toggle is off, the group is not PATCOM's, has
  `A3A_AIScriptHandle`, contains a player, is civilian, is led from an aircraft, boat or static
  weapon, or the per-machine cap `A3U_brain_maxActive` is reached. On release the brain undoes
  only what it did (men it touched get stance, AI features and watch direction back and fall
  in), sets a neutral combat mode and flags PATCOM's combat modes stale so PATCOM re-applies its
  own. `fn_enemyReturnToBase.sqf` releases the group before sending it home.
- **Existing drills are reused, not duplicated:** group confidence (`fn_groupConfidence`,
  `fn_reactSuppression`) drives the break point; `fn_chargeWithSmoke`, `fn_tacticalGrenade`,
  `fn_clearBuilding`, `fn_smokeCoverAuto` and PATCOM's `fn_patrolArmStatics` are called as they
  are. Units in a wounded / medic / cover drill (`maneuvering`, `helping`) are left alone, as are
  static and vehicle gunners and men another system has pinned in place.
- **How men are moved** (`tacMove` / `tacSettle`): individual `doMove` orders with the stance and
  watch direction to take on arrival; "fast" moves are made upright with the suppression response
  off; `tacSettle` re-issues an order that something replaced. Three engine facts found by
  measurement on the test server shape this, and are written into the `tacMove` header so nobody
  "improves" them away:
  - a man with the `COVER` AI feature disabled accepts a move order in a firefight and then does
    not move at all — so `COVER` is never touched;
  - with `enableAttack` on, the leader's own "attack that man" orders replace individual move
    orders — so the brain sets `enableAttack false` the moment it takes a group, and only the
    tactics that want the leader's initiative (final rush, search, a sprung ambush) turn it back on;
  - a man *already* on such an attack order ignores `doMove`, `commandMove`, `doStop`, `doFollow`,
    rejoining his group, a cleared target and a disabled `TARGET` feature, and switching
    `enableAttack` off does not cancel orders already given. The never-fire unit combat mode
    (`BLUE`) set just before the move order released him every time it was tried (hold-fire
    `GREEN` only about half the time); `tacSettle` gives him his own mode back on its next pass.
    (Forgetting the target also cancels the attack but would throw away the group's knowledge.)
- **Cover** (`tacFindCover`): candidates are building positions, hard objects (the spot behind
  them as seen from the believed threat), and folds in the ground, each ray-tested against the
  believed threat position; nearest wins, two men never take the same spot, and a man looking
  for cover around himself does not go more than a few metres *toward* the enemy for it.
- **PATCOM's waypoint is parked.** At takeover the group's active patrol waypoint is completed
  where the leader stands, otherwise he keeps walking his round (with everyone in formation
  behind him) through the fight. PATCOM lays a fresh one on its first tick after the hand-back.
- **Launchers are read from their ammunition**, not from `fn_typeOfSoldier`, which files every
  lock-on launcher (the common light AT ones included) under `AAMan`.
- **Fixed on the way:** `fn_boundToCover.sqf` and `fn_clearBuilding.sqf` began with
  `if (!isServer) exitWith {}` although both already filter on `local` units, which made them
  silent no-ops for any group owned by a headless client. The guard is removed.

### 2. Groups react to contact on PATCOM's clock, not the fight's

- **Gap:** with PATCOM as the only trigger, a patrol that is shot at can stand in the open until
  its next tick. The individual reaction that exists (`fn_reactSuppression`, passing rounds)
  never reaches the leader, and nothing reacts to blasts or hits at all.
- **Fix (implemented): fast wake-ups and individual danger reactions.**
  - `core/functions/CREATE/fn_NATOinit.sqf`: the existing `FiredNear` handler also calls
    `A3A_fnc_tacWake`; new `Explosion` and `Hit` handlers call `A3A_fnc_tacDangerReact`, which
    puts the man down for `A3U_danger_proneTime`, knocks the group's confidence slightly and
    wakes the brain. The contact drill of the brain this wakes leaves that man down; a later
    order to move gets him up again. (`Explosion` returns `nil`, so blast damage is untouched.)
  - `fn_AIreactOnKill.sqf`: a man down wakes the brain too.
  - **Fair by construction:** a wake-up from fire, a hit or a kill reveals nothing. The group
    only stores a *bearing* with `± A3U_brain_hintError` degrees of error (`A3A_tacHint`). If it
    cannot place the shooter the assessment reports `unknown`, and the only answer is `HOLD`:
    get into cover facing roughly the right way. It will not walk onto a sniper it has not seen.
  - `tacWake` has a 5 s per-group cooldown, so a firefight costs one cheap variable check per
    event.

### 3. Groups in contact do not talk to each other

- **Gap:** each group fights alone. `fn_garrisonMutualSupport` covers garrisons of the same
  marker; a patrol 300 m away from a firefight carries on patrolling.
- **Fix (implemented): a contact-report radio net** — `A3A_fnc_tacRadioReport` /
  `A3A_fnc_tacRadioReceive`. A group in contact (under the brain, or under `attackDrillAI`,
  which got a one-line hook) reports every `A3U_radio_interval`:
  - **Reach depends on equipment:** no radio → shouting distance (`A3U_radio_rangeShout`);
    personal radios → `A3U_radio_rangePersonal`; a manpack / radioman →
    `A3U_radio_rangeBackpack`, plus a small height bonus. A manpack near a **living radio tower
    on ground the side still holds** is relayed (`A3U_radio_towerMul`) — so destroying or
    capturing towers, already a rebel objective, now also degrades enemy coordination.
  - **A report takes time** (`A3U_radio_delay`): if nobody in the group can still fight when it
    would go out, it is never sent. Killing a patrol quickly keeps it quiet.
  - **A report is an alert, not a firing solution:** receivers get the sender's knowledge
    × `A3U_radio_shareMul`, capped at `A3U_radio_shareMax` (1.5 of 4), for at most
    `A3U_radio_maxTargets` targets the sender itself knows well enough. It never lowers what a
    receiver already knows.
  - **Aircraft are never reported.** That keeps the net out of the air-fairness work
    (`docs/ARCHITECTURE.md` systems 2 and 5).
  - **Reinforcement is opt-in and bounded:** only roaming `Patrol_Area` groups respond, only the
    `A3U_radio_reinforceMax` nearest are asked, each rolls `A3U_radio_reinforceChance` (elite
    more, militia / police less), goes to a position with `A3U_radio_reinforceError` metres of
    error, gives up after `A3U_radio_reinforceTimeout`, and then ignores reports for
    `A3U_radio_reinforceCooldown`. Garrisons never leave their post for a report.

### 4. Not built: leader-requested battery support

- The plan included letting a squad leader request smoke / illumination / fire missions from his
  side's batteries. It was dropped during implementation and is **not present**; the existing
  support paths (`fn_callForSupport`, `fn_requestSupport`, `fn_AIreactOnKill`) are unchanged.

## Tunables

All knobs are declared in `A3A/addons/core/functions/init/fn_initVarUltimate.sqf` in three
blocks — **TACTICAL BRAIN** (`A3U_tacticalAI_brain`, `A3U_brain_*`), **RADIO NET**
(`A3U_tacticalAI_radio`, `A3U_radio_*`) and **INDIVIDUAL DANGER REACTIONS**
(`A3U_tacticalAI_danger`, `A3U_danger_*`) — each with a one-line comment, and read with
`missionNamespace getVariable ["A3U_xxx", <default>]`. The ones most worth knowing:

| Knob | Default | Effect |
|---|---|---|
| `A3U_tacticalAI_brain` | `true` | master toggle; `false` restores stock PATCOM combat exactly |
| `A3U_tacticalAI_radio` / `A3U_tacticalAI_danger` | `true` | master toggles of systems 3 and 2 |
| `A3U_brain_rebelGarrisons` | `true` | rebel AI garrisons use the brain too |
| `A3U_brain_maxActive` | `24` | groups under the brain at once, per machine |
| `A3U_brain_commitTime` / `A3U_brain_fuzz` | `25` / `0.2` | steadier and more predictable ↔ livelier |
| `A3U_brain_bias<TACTIC>` | `0` | tilt one tactic up or down; `-10` removes it |
| `A3U_brain_aggr<Tier>` | `0.25–0.75` | how readily each unit tier flanks and assaults |
| `A3U_radio_shareMax` | `1.5` | ceiling of knowledge a report can give |
| `A3U_radio_reinforceChance` | `0.35` | how often an asked patrol comes |
| `A3U_brain_debug` | `false` | log every tactic change to the RPT; with `PATCOM_DEBUG` also 3D text over the leader |

The score shapes inside `tacSelect` are deliberately *not* tunables (a table of forty weights is
not a usable interface); tilt outcomes with the bias, personality and distance knobs instead.

## Verification

- **Runtime gate (dedicated server): `Tools\tacai_selftest\run_selftest.ps1 [-All]`.** Same
  pattern as `Tools\ase_selftest`: packs the current `A3A\addons` source into a throw-away mod
  under `%TEMP%\tacai_selftest`, starts a local `arma3server_x64.exe` (port 2412, `-autoInit`),
  runs `src\test.sqf` at the Antistasi setup screen, prints the `[TACTEST]` FAIL / DONE lines and
  every script error in the RPT, then stops the server. It never touches `build\` or a running
  client. About five minutes a run. It spawns vanilla squads near an outpost marker (both
  sides invulnerable, so the firefight lasts), at a spot it has checked for a line of sight
  between the two squads, and drives the real functions on the real engine:
  - all 26 functions compile; tunables are declared;
  - traits, fire / maneuver elements, the assessment (believed distances, launchers read from
    ammunition, MG);
  - the decision table with fuzz off (24 cases: every tactic, commitment, interrupts, leash,
    bias knob, responder rules);
  - cover finder, move / settle, and that an ordered man **really arrives** with known enemies
    150 m away;
  - every tactic routine runs; flank, withdraw and ambush are walked through their stages, and
    the men's displacement is measured (maneuver element on the move, base of fire in place,
    riflemen gaining distance on a withdrawal);
  - release puts AI features, stances and combat modes back; eligibility rules (not PATCOM's,
    `attackDrillAI`'s, toggle off, cap);
  - danger reaction; the live brain choosing a tactic; PATCOM standing aside;
  - radio: transmission, throttle, weak capped knowledge, out of range, a report dying with its
    operator, a patrol responding with `REINFORCE` and really moving, the report dropped under fire;
  - the real `patrolLoop` -> `patrolCommander` -> brain hand-over for a garrison group, its
    waypoint parked, and PATCOM picking the group up again with a fresh waypoint afterwards;
  - a vehicle crew (vehicle mode, evasion when hit); an enemy APC (go to ground, AT man
    weapons-free with a firing point on its flank);
  - the brain releasing its groups when the enemy is gone.
- **Result on the final code: 103 of 103 checks pass**, in three consecutive runs on three
  different spots (2026-12-13). In one of them the leader had put men on attack orders before
  the move check, so the break-off path was exercised; that man ended 1 m from where he was
  sent. The only script error in the RPT is the stock `A3\modules_f\HC\data\scripts\hc.sqf`
  line 71, which the server logs at start-up without this mod's code involved.
  A pass means "it runs and the men move" on those spots; it is not a claim about play (below).
- **What the gate found** (it is why the list above measures movement and not just return
  values — the first run passed 81 of 81 and proved much less than it seemed):
  a responding patrol that sat in ambush instead of moving; men who did not move at all with
  `COVER` disabled; light AT men classified as anti-air; the leader's attack orders overriding
  move orders, and men already on such an order ignoring every ordinary way of re-ordering
  them; PATCOM's waypoint still pulling the leader; cover chosen toward the enemy; a man put
  down by a blast being lifted to a crouch a moment later by the contact drill the same blast
  set off. All fixed; the three engine findings are in the `tacMove` header.
- **What was wrong with the gate itself**, found the same way. The spot is random, and a clean
  run on one spot hid what the next spot showed (runs of 101 / 103, 92 / 102, 96 / 102 and
  93 / 103 between clean ones):
  - on some spots the two squads never saw each other. A squad forgets an enemy it was only
    told about after `PATCOM_TARGET_TIME` (120 s) - the intended behaviour, and telling it again
    does not refresh that - so the flank and radio checks ran without a known enemy;
  - on a coastal spot both flank routes crossed water (the flank was rightly refused), the
    garrison squad had been placed in the sea (PATCOM could lay no waypoint for it), and a
    reinforcement point could fall in the water;
  - the squads of the earlier checks keep fighting and reporting, and once called a later
    test group (a vehicle crew) away to reinforce in the middle of its own check.

  The gate now picks a spot with a clear view and no sea around it, puts the reporting squad
  back in contact before the radio checks (a sender that knows of an enemy is their
  precondition, not their subject), switches calls for reinforcement off once they have been
  tested, and prints why whenever a flank is not planned or a patrol does not respond.
- **Seen, not fixed:** on that coastal spot one man on a plain move order took over 30 s to
  cover 12 m, stopping and doubling back while under fire. The brain's answer to that is
  `A3U_brain_moveTimeout`: he settles where he is. On the other spots the same order took
  7-18 s.
- **Movement experiments** were run with the same runner (`-TestSrc <scratch folder>`): each
  variant on several men over several positions, displacement and `currentCommand` logged every
  second. They are the evidence for the three engine facts under "How men are moved".
- **Not covered by the gate — still to be checked in a real session:**
  - **Feel.** The gate shows the code runs, hands over cleanly and that men go where they are
    sent. It cannot show that a fight against these groups is better to play. Nobody has played
    against it yet. Turn on `A3U_brain_debug` (and `PATCOM_DEBUG` for 3D labels) to watch the
    tactic changes in the RPT.
  - **The unit event handlers** added to `fn_NATOinit.sqf` (`FiredNear` wake-up, `Explosion`,
    `Hit`): `fn_NATOinit` needs a running campaign, so the gate calls `A3A_fnc_tacWake` /
    `A3A_fnc_tacDangerReact` directly instead. The file compiles without error in the gate.
  - **Headless clients.** Everything is written against `local`, and reports cross machines by
    `remoteExec` to the receiver's leader, but the gate has no HC.
  - **Smoke.** `A3A_smokeMuzzleHM` is empty at the setup screen, so the reused smoke drills
    return without throwing in the gate.
  - **Buildings, night, real faction templates, tower relay, many groups at once** (the
    `A3U_brain_maxActive` cap is tested, the load of 24 live brains is not).
  - **Balance.** Every default in the tunables blocks is a first guess.
- **Static:** the in-repo `Tools/sqf_validate.py` is disabled upstream ("please update checker"),
  so there is no static pass; the engine compile in the gate is the syntax check.
