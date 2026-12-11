/*
 * Antistasi Ultimate tunables.
 *
 * Single home for every gameplay parameter that deviates from stock Antistasi. Adjust balance
 * here instead of hunting through the function files. Called from fn_initVarCommon.sqf, so these
 * run on both the client and the server (initVarCommon runs on both) and should only be constants.
 *
 * Convention: every user/maintainer-tunable value lives here under the A3U_ namespace. New features
 * MUST declare their knobs in this file and read them via
 * missionNamespace getVariable ["A3U_xxx", <default>] rather than hard-coding magic numbers.
 *
 * Exception: the Adaptive Strategy Engine (ASE) keeps ALL of its A3U_ASE_* tunables as CBA
 * settings in ONE file, A3A/addons/ase/functions/core/fn_settings.sqf (in-game: Addon Options >
 * "[Antistasi Ultimate] ASE"). They are not duplicated here: this file runs after CBA preInit and
 * would overwrite the CBA values. See docs/ase/SETTINGS.md.
 */

scriptName "initVarUltimate.sqf";
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
Info("initVarUltimate started");

////////////////////////////////////////
//  ENEMY ARTILLERY NEEDS A SPOTTER   ///
//  (fn_AIreactOnKill)                ///
////////////////////////////////////////
Info("Initialising Ultimate: artillery variables");

A3U_artyKnowledgeMin    = 0.2;   // (side) knowsAbout killer below this => no reaction fire mission at all.
A3U_artyKnowledgeFull   = 3.5;   // knowsAbout at/above this => tightest (most accurate) drop.
A3U_artySpreadMax       = 350;   // Aim-point error (m) at minimum knowledge (vague contact).
A3U_artySpreadMin       = 15;    // Aim-point error (m) at full knowledge (well spotted).
A3U_artyScatterMin      = 150;   // Random scatter floor (m) added to the shell pattern.

////////////////////////////////////////
//  DCO-STYLE OVERRUN MORALE          ///
//  (fn_AIreactOnKill)                ///
////////////////////////////////////////
Info("Initialising Ultimate: tactical AI variables");

A3U_tacticalAI_overrun  = true;  // Master toggle: weigh local force balance into the flee roll. See docs/TACTICAL_AI.md.
A3U_overrunRadius       = 150;   // nearEntities radius (m) used to count nearby enemies.
A3U_overrunRatioScale   = 0.3;   // Flee adjustment per unit of enemy:friendly ratio.
A3U_overrunFleeMin      = -0.3;  // Most a group will "stand and fight" when it dominates (clamp floor).
A3U_overrunFleeMax      = 0.6;   // Most a group will rout sooner when outnumbered (clamp ceiling).

////////////////////////////////////////
//  ENEMY AI WEAPON LETHALITY         ///
//  (fn_handleDamageAAF)              ///
////////////////////////////////////////
// Scales player-caused damage on enemy infantry so firearms feel less "spongy". Applied before the
// incapacitation/revive logic, so higher values down enemies in fewer hits and finish downed ones faster.
// Only affects teamPlayer-caused hits on enemy AI; enemy-on-enemy and the ACE-medical path are untouched.
Info("Initialising Ultimate: enemy AI lethality variables");

A3U_aiDamageMultiplier   = 1.75;  // Multiplier on player-caused damage to enemy body/limbs. 1 = vanilla.
A3U_aiHeadshotMultiplier = 3.75;  // Multiplier on player-caused head hits (overrides the body multiplier). 1 = vanilla.

////////////////////////////////////////
//  FRIENDLY AIR MISSILE DECOY        ///
//  (fn_decoyIncomingMissile)         ///
////////////////////////////////////////
Info("Initialising Ultimate: air decoy variables");

A3U_decoyTrackTime      = 6;     // Seconds the decoy keeps re-pinning inbound missiles after a trigger.
A3U_decoyScanRadius     = 1500;  // nearestObjects radius (m) for detecting inbound missiles. // perf: reduced per AI_AUDIT P5
A3U_decoyTickInterval   = 0.25;  // Re-pin cadence (s) while tracking. // perf: reduced per AI_AUDIT P5

////////////////////////////////////////
//  FRIENDLY AIR DEFENCE HANDLERS     ///
//  (fn_AIVEHinit)                    ///
////////////////////////////////////////
Info("Initialising Ultimate: friendly air defence variables");

A3U_airFlareDecoyChance = 0.5;   // Chance (0..1) deploying flares/chaff actively decoys an inbound missile. 0 = vanilla engine only.
A3U_airJetLockBreakAlt  = 70;    // Altitude (m AGL) below which a jet-fired missile loses lock (look-down defeat). 0 disables.
A3U_airDamageAbsorb     = 0.2;   // Share (0..1) of each incoming hit absorbed by friendly air. 0 = vanilla, 1 = invulnerable.
A3U_decoyBurstCooldown  = 2;     // Seconds; collapses one multi-round countermeasure burst into a single decoy window.

////////////////////////////////////////
//  FRIENDLY AI AIR CREW              ///
//  (fn_createVehicleCrew)            ///
////////////////////////////////////////
Info("Initialising Ultimate: air crew variables");

A3U_airCrewSkill        = 1;     // Value (0..1) for friendly AI pilots' flight sub-skills (aiming/spot/commanding/courage).
A3U_airCruiseHeight     = 200;   // flyInHeight (m) for friendly fixed-wing so they stay out of the small-arms/MANPAD envelope.

////////////////////////////////////////
//  ENEMY SAM BEHAVIOUR               ///
//  (fn_SUP_SAMRoutine)               ///
////////////////////////////////////////
Info("Initialising Ultimate: enemy SAM variables");

A3U_samBlockedLockLoss  = 0.3;   // Acquisition shed per tick when line of sight is terrain-blocked.
A3U_samAltMin           = 50;    // Target AGL (m) at/below which acquisition gain is 0 (nap-of-earth is safe).
A3U_samAltMax           = 200;   // Target AGL (m) at/above which acquisition gain is at the full rate.
A3U_samAcqGainMax       = 0.1;   // Maximum acquisition gain per tick (clear LOS, high altitude).
A3U_samContactShareTime = 60;    // Seconds a SAM contact is datalinked to the rest of the side (stock was 300 = 5 min).

// Rebel-owned SAM launchers (MIM-145 / S-750 etc.) have no rearm path, so they get unlimited ammo while
// their ownerSide is the rebels (capture, garage). Merely UAV-connecting to an enemy launcher does not count.
// (fn_SUP_SAMRebelAmmo, hooked from fn_AIVEHinit)
A3U_samRebelUnlimitedAmmo = true; // Master switch.
A3U_samRebelAmmoInterval  = 2;    // Seconds between refill checks (lower = refills sooner after each launch).

////////////////////////////////////////
//  NIGHT AIR STEALTH                 ///
//  (fn_nightAirStealth, fn_NATOinit) ///
////////////////////////////////////////
// At night the enemy spots/tracks player aircraft worse - harder to acquire, may briefly lose sight and
// reacquire, uncertain position/heading, and spotters may relay a misleading heading. Scales with real
// darkness (moon + overcast + fog) and range. Radar-equipped groups (radarType 2/4) are fully exempt.
Info("Initialising Ultimate: night air stealth variables");

A3U_nightAirStealth_enabled   = true;  // Master toggle for the whole night air-stealth system.
A3U_nightAirStealth_interval  = 15;    // Loop sleep (s). Higher = cheaper, less responsive.
A3U_nightAir_scanRadius       = 2000;  // Radius (m) around each aircraft to search for enemy groups.
A3U_nightAir_minAGL           = 20;    // Min AGL (m) for an aircraft to qualify (excludes parked/landing).
A3U_nightAir_minSpeed         = 5;     // Min speed (m/s) to qualify (excludes stationary hover on a pad).
// Darkness gradient (0..1 effect strength) - from getLighting ambient brightness + fog boost.
A3U_nightAir_brightDay        = 25;    // getLighting brightness at/above which effect = 0 (near daylight).
A3U_nightAir_brightNight      = 1;     // getLighting brightness at/below which effect = full (pitch black).
A3U_nightAir_fogWeight        = 0.8;   // How much fog (1 - visibility) can push a dim night toward full effect.
// (a) Lose-sight / reacquire.
A3U_nightAir_forgetThreshold  = 1.0;   // Min knowsAbout before a group is eligible for degradation at all.
A3U_nightAir_forgetChance     = 0.35;  // Base chance/tick a knowing group briefly loses the aircraft (x dark x range).
// (b) Knowledge ceiling (harder to acquire / hold from distance).
A3U_nightAir_knowCeilNear     = 2.0;   // Max knowsAbout allowed at close range on the darkest night.
A3U_nightAir_knowCeilFar      = 1.0;   // Max knowsAbout allowed at scan-radius distance on the darkest night.
A3U_nightAir_knowCeilDist     = 400;   // Distance (m) where the ceiling transitions Near -> Far.
// (c) Deception (false heading) - plants a hidden, disposable decoy at the false position and reveals it, so
//     the group slews onto empty air. Uses only validated commands (works on every map/engine build).
A3U_nightAir_deceptionEnabled   = true;  // Inject misleading false contacts (wrong position/heading).
A3U_nightAir_deceptionChance    = 0.15;  // Base chance/tick a knowing group gets a false contact (x dark x range).
A3U_nightAir_deceptionOffsetMin = 150;   // Min lateral offset (m) of the false contact from the real aircraft.
A3U_nightAir_deceptionOffsetMax = 500;   // Max lateral offset (m).
A3U_nightAir_deceptionHeadingErr = 90;   // Max heading error (deg) applied so the relayed trajectory is wrong.
A3U_nightAir_decoyTTL           = 4;     // How long (s) each decoy ghost persists before self-deleting.
A3U_nightAir_decoyReveal        = 2.5;   // Reveal accuracy (0..4) handed to the deceived group for the decoy.
A3U_nightAir_decoyMaxActive     = 12;    // Per-machine cap on concurrent decoys (stops firefights spawning a swarm).
// Spawn-reveal gate (fn_NATOinit): non-radar AA/MANPAD get a weaker air reveal at spawn at night.
A3U_nightAir_spawnReveal      = 0.3;   // Reveal amount for non-radar AA/MANPAD at night (stock = 1.5).
A3U_nightAir_revealAltSkip    = 150;   // AGL (m) above which night spawn-reveal is skipped (non-radar only).

////////////////////////////////////////
//  TACTICAL AI - SUPPRESSION &       ///
//  CONFIDENCE                        ///
//  (fn_reactSuppression,             ///
//   fn_groupConfidence)              ///
////////////////////////////////////////
// When a round passes near a unit the group's confidence drops, forcing cover-seeking and accuracy penalties.
// Confidence recovers slowly over time. These knobs tune the speed of decay/recovery and reaction choices.
Info("Initialising Ultimate: suppression and confidence variables");

A3U_tacticalAI_suppression   = true;  // Master toggle for the whole suppression/confidence system.
A3U_supp_confDecayPerHit     = 0.08;  // Confidence subtracted per suppression hit on the group (0..1 scale).
A3U_supp_confRecoverRate     = 0.03;  // Confidence recovered per second while not under fire.
A3U_supp_coverChance         = 0.5;   // Chance (0..1) a suppressed unit attempts to find cover each reaction.
A3U_supp_smokeChance         = 0.25;  // Chance (0..1) a suppressed unit deploys smoke instead of moving.
A3U_supp_smokeCooldown       = 30;    // Seconds before the same unit may throw smoke again.
A3U_supp_accuracyPenalty     = 0.4;   // Skill multiplier applied while suppressed (1 = no penalty, 0 = useless).
A3U_supp_accuracyRestore     = 6;     // Seconds until accuracy penalty expires after last suppression hit.
A3U_supp_flankThreshold      = 0.5;   // Group confidence below this triggers a flanking-aware route recalc.
A3U_supp_throttle            = 1;     // Min seconds between consecutive reactSuppression calls per unit (rate-limit).
A3U_supp_sfResist            = 0.5;   // Special-forces resistance multiplier: SF units take this fraction of normal confidence decay.

////////////////////////////////////////
//  GROUND DETECTION REALISM          ///
//  (fn_groundDetection)              ///
////////////////////////////////////////
// Periodic loop that tweaks enemy ground-unit detection parameters based on suppressor use, flashlights,
// smoke coverage, and time of day / weather. Runs on the server/HC.
Info("Initialising Ultimate: ground detection realism variables");

A3U_groundDetection_enabled  = true;  // Master toggle for the ground detection realism loop.
A3U_groundDetection_interval = 10;    // Loop sleep (s) between full-map scans; higher = cheaper.
A3U_groundDet_scanRadius     = 500;   // Radius (m) around each unit examined each tick.
A3U_suppressorRevealMul      = 0.4;   // knowsAbout multiplier applied when target fires a suppressed weapon (< 1 = harder to spot).
A3U_suppressorBreakDist      = 50;    // Range (m) inside which a suppressor gives no concealment bonus (too close).
A3U_flashlightRevealBoost    = 1.5;   // knowsAbout multiplier applied when target uses a flashlight at night (> 1 = easier to spot).
A3U_smokeConcealRadius       = 25;    // Radius (m) of a smoke grenade's concealment zone.
A3U_smokeConcealStrength     = 0.6;   // knowsAbout ceiling (0..1) for units inside a smoke cloud.
A3U_groundDet_nightCeilDist  = 250;   // Distance (m) beyond which night knowledge ceiling kicks in for ground contacts.

////////////////////////////////////////
//  PERFORMANCE - MARKER INDEX /      ///
//  DORMANCY / SOFT CAP               ///
//  (various)                         ///
////////////////////////////////////////
// Low-level performance knobs. Dormancy sleeps idle AI groups to reduce CPU load. The soft cap throttles
// new activations when the aggregate active-AI count is high. Marker index caches nearestFriendlyMarker.
Info("Initialising Ultimate: performance marker index / dormancy / soft cap variables");

A3U_perf_markerIndex         = true;  // Enable the cached nearestFriendlyMarker index (reduces repeated radius searches).
A3U_dormancy_enabled         = true;  // Enable dormancy: idle server-owned garrison units stop pathfinding (still aim/fire) until woken. Setting false at runtime wakes them.
A3U_dormancy_wakeRadius      = 300;   // Distance (m) from the marker's EDGE (marker extent is added) at which a hostile wakes the garrison. Any garrison unit in COMBAT also wakes it.
A3U_maxActiveAISoft          = 0;     // Aggregate soft cap on active AI groups; 0 = disabled. When > 0 excess groups stay dormant.

////////////////////////////////////////
//  TACTICAL AI - COORDINATED TACTICS ///
//  (fn_doFlank, fn_attackDrillAI,     ///
//   fn_hideInBuilding,                ///
//   fn_fightingWithdrawal)            ///
////////////////////////////////////////
// Higher-order squad tactics built on the confidence system: bounding overwatch (base-of-fire
// suppresses while the maneuver element moves), special-forces flanking, taking building cover
// under fire, sector watch when fortified, and organized fighting withdrawal when badly broken.
Info("Initialising Ultimate: coordinated tactics variables");

A3U_tacticalAI_boundingOverwatch = true;  // T1: base-of-fire suppresses the enemy while flankers maneuver.
A3U_bound_suppressRefresh    = 10;    // Seconds between re-issuing suppressive fire during a flank.
A3U_bound_suppressDuration   = 12;    // suppressFor duration (s) per suppression burst.
A3U_tacticalAI_sfTactics     = true;  // T2: SF/elite use a wider, more aggressive flank envelope.
A3U_sf_flankAngle            = 60;    // Flank angle (deg off the enemy bearing) for SF/elite (normal = 45).
A3U_tacticalAI_buildingCover = true;  // T4: a suppressed group near a building pulls riflemen into it.
A3U_buildingCover_confThreshold = 0.45; // Group confidence below which building cover is sought.
A3U_buildingCover_radius     = 45;    // Search radius (m) for a usable building near the leader.
A3U_buildingCover_cooldown   = 60;    // Per-group cooldown (s) between building-cover moves.
A3U_tacticalAI_sectorWatch   = true;  // T3: fortified units face outward on distinct arcs to cover approaches.
A3U_tacticalAI_withdraw      = true;  // T5: badly-broken groups fall back and reform (highest-risk toggle).
A3U_withdraw_confThreshold   = 0.2;   // Group confidence below which an organized withdrawal triggers.
A3U_withdraw_minInterval     = 120;   // Per-group cooldown (s) between withdrawals.
A3U_withdraw_fallbackDist    = 250;   // Distance (m) to bound back toward friendly ground.
A3U_withdraw_timeout         = 90;    // Max seconds a withdrawal runs before the group resumes normal AI.

////////////////////////////////////////
//  TACTICAL AI - ROUND 2             ///
//  (buildings, grenades, focus fire, ///
//   morale, crew bail, QRF)          ///
////////////////////////////////////////
Info("Initialising Ultimate: tactical AI round 2 variables");

// Building clear
A3U_tacticalAI_buildingClear = true;  // Master toggle: AI actively clear enemy-held buildings.
A3U_buildingClear_maxUnits   = 4;     // Max units committed to a single building-clear task.

// Tactical grenades
A3U_tacticalAI_grenades      = true;  // Master toggle: AI use grenades against clustered enemies.
A3U_grenade_minRange         = 12;    // Min range (m) at which a grenade throw is attempted (safety margin).
A3U_grenade_maxRange         = 35;    // Max range (m) for a grenade throw.
A3U_grenade_chance           = 0.3;   // Chance (0..1) per eligible opportunity to throw a grenade.
A3U_grenade_cooldown         = 25;    // Per-unit cooldown (s) between grenade throws.

// Focus fire
A3U_tacticalAI_focusFire     = true;  // Master toggle: group concentrates fire on the highest-priority target.
A3U_focusFire_holdTime       = 6;     // Seconds the group holds focus-fire before re-evaluating the target.

// Cover advance (bound-to-cover)
A3U_tacticalAI_coverAdvance  = true;  // Master toggle: units advance using short bounding moves to cover.
A3U_coverAdvance_cooldown    = 20;    // Per-group cooldown (s) between cover-advance moves.

// Search/sweep after losing contact
A3U_tacticalAI_searchSweep   = true;  // Master toggle: group sweeps an area after losing contact with the enemy.
A3U_search_duration          = 60;    // Max seconds the sweep phase lasts before the group gives up.
A3U_search_radius            = 40;    // Radius (m) of the search sweep around the last known contact.
A3U_search_memory            = 45;    // Seconds a last-known position is remembered before the sweep starts.

// Casualty morale penalties
A3U_tacticalAI_casualtyMorale = true; // Master toggle: casualties cause immediate confidence hits.
A3U_casualty_confHit         = 0.1;   // Confidence subtracted per friendly casualty in the group.
A3U_leaderDeath_confHit      = 0.3;   // Extra confidence hit when the group leader is killed.

// Morale contagion (spreading low morale between nearby groups)
A3U_tacticalAI_moraleContagion = true; // Master toggle: low morale bleeds to adjacent friendly groups.
A3U_contagion_interval       = 12;    // Loop sleep (s) between contagion pulses.
A3U_contagion_radius         = 120;   // Radius (m) in which a broken group can spread low morale.
A3U_contagion_rate           = 0.03;  // Confidence subtracted per pulse from groups inside the contagion radius.

// Rally (recovering from low morale with a leader command)
A3U_tacticalAI_rally         = true;  // Master toggle: group leaders can rally broken subordinates.
A3U_rally_radius             = 50;    // Radius (m) the leader orders units to rally toward.
A3U_rally_recoverMul         = 2;     // Confidence recovery multiplier applied during a rally.
A3U_rally_noLeaderMul       = 1.0;   // Recovery multiplier when the group's leader is dead (<1 = rally slower leaderless).

// QRF stand-off (vehicles dismount further from contact)
A3U_tacticalAI_qrfStandoff   = true;  // Master toggle: QRF vehicles stop and dismount at a safe stand-off distance.
A3U_qrf_minDismountDist      = 150;   // Min distance (m) from last known enemy contact for QRF dismount.

// Mutual support between garrisons
A3U_tacticalAI_mutualSupport = true;  // Master toggle: nearby garrisons reinforce each other when engaged.
A3U_mutualSupport_interval   = 30;    // Loop sleep (s) between mutual-support checks.
A3U_mutualSupport_radius     = 1500;  // Radius (m) within which a garrison will respond to a neighbour's call.
A3U_mutualSupport_cooldown   = 300;   // Per-garrison cooldown (s) between mutual-support dispatches.
A3U_mutualSupport_minGarrison = 1;   // Min garrison squads a donor must retain after lending (never empties a garrison).

// Crew bail from burning/disabled vehicles
A3U_tacticalAI_crewBail      = true;  // Master toggle: vehicle crew bail out when vehicle damage exceeds threshold.
A3U_crewBail_damageThreshold = 0.7;   // Vehicle damage (0..1) above which the crew bails out.

////////////////////////////////////////
//  REBEL WATCHPOST SPOTTING          ///
//  (SCRT_fnc_outpost_watchpostSpotting)
////////////////////////////////////////
// A spawned watchpost scans for enemies in line of sight, reveals them to its own team, and radios
// what it knows to nearby rebel garrisons. Night/fog shrink the radius using the A3U_nightAir_* anchors.
Info("Initialising Ultimate: watchpost spotting variables");

A3U_watchpost_spotting        = true;  // Master toggle: watchposts actively spot (reveal) nearby enemies.
A3U_watchpost_interval        = 10;    // Loop sleep (s) between spotting scans per watchpost.
A3U_watchpost_radius          = 1000;  // Daytime spotting radius (m) around the watchpost.
A3U_watchpost_nightRadiusMul  = 0.5;   // Radius multiplier at full darkness/fog (blends from 1 by darkness).
A3U_watchpost_maxTargets      = 24;    // Max enemy contacts (nearest first) evaluated per scan.
A3U_watchpost_minVisibility   = 0.3;   // Min line-of-sight visibility (0..1, checkVisibility) for a contact to count as seen.
A3U_watchpost_revealKnowledge = 2.5;   // Knowledge (0..4) given to the watchpost for a fully visible contact at point-blank range.
A3U_watchpost_farFactor       = 0.6;   // Knowledge multiplier at the edge of the spotting radius (linear falloff from 1).
A3U_watchpost_shareIntel      = true;  // Toggle: watchposts radio known contacts to friendly rebel garrisons.
A3U_watchpost_shareMinKnowledge = 1.5; // Min watchpost knowsAbout before a contact is reported.
A3U_watchpost_shareMul        = 0.8;   // Shared knowledge = watchpost knowledge x this (radio reports are less precise).
A3U_watchpost_shareRadius     = 1500;  // A garrison receives a contact only if it is within this distance (m) of that garrison.
