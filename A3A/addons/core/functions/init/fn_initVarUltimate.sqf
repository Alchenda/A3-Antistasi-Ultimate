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
//  FRIENDLY AIR MISSILE DECOY        ///
//  (fn_decoyIncomingMissile)         ///
////////////////////////////////////////
Info("Initialising Ultimate: air decoy variables");

A3U_decoyTrackTime      = 6;     // Seconds the decoy keeps re-pinning inbound missiles after a trigger.
A3U_decoyScanRadius     = 2500;  // nearestObjects radius (m) for detecting inbound missiles.
A3U_decoyTickInterval   = 0.1;   // Re-pin cadence (s) while tracking.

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
