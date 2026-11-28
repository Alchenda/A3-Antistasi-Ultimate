/*
Author: Antistasi Ultimate
    Server-side loop that modulates how well enemy ground AI (Occupants/Invaders) detects and tracks
    on-foot players, the GROUND analogue of fn_nightAirStealth. It mirrors that function's structure
    exactly: the server guard, the darkness scalar _dark (0..1) derived from getLighting ambient
    brightness folded with A3A_fnc_fogCheck, the A3A_fnc_isDaytime short-circuit for night-only effects,
    and routing every knowledge op to the group owner via remoteExec [fn, leader _group].

    Three mechanics, each cheap and locality-safe:

      (D2) FLASHLIGHT / IR AT NIGHT - a player who lights up the dark becomes EASIER to spot. If the
           night is dark enough and the player has a weapon light on or an active IR laser, we hand the
           nearby enemy group a knowledge BOOST (reveal). This makes using lights at night a real risk,
           rewarding light discipline. Night-only (short-circuited in daytime).

      (D3) SMOKE CONCEALMENT - a player standing inside a smoke cloud is harder to track. We DEGRADE the
           enemy group's knowledge probabilistically, scaled by A3U_smokeConcealStrength. Works day OR
           night (smoke conceals in both), so this is NOT gated behind the daytime short-circuit.

      (D5) NIGHT / FOG GROUND SPOTTING - a dark, distant target should not be perfectly tracked. Beyond
           A3U_groundDet_nightCeilDist metres and only in darkness we apply a MILD knowledge ceiling
           (forgetTarget when knowsAbout overshoots it). Deliberately gentle: close-range firefights are
           untouched so players are never made invisible in a knife fight. Night-only.

    BALANCE INTENT: the knowledge-REDUCTION paths (D3 smoke, D5 night ceiling) are the sensitive ones -
    too strong and players become unspottable, breaking the game. All magnitudes here are conservative:
    D5 only bites far away and only in real darkness, and its ceiling stays high; D3 is a capped,
    probabilistic nudge. D2 is additive and safe (it only ever makes detection easier). Validate in-game
    before leaning on these.

    Darkness is read from getLighting ambient brightness (folds in moon phase + overcast) plus a per-player
    fog boost via A3A_fnc_fogCheck. Daylight is short-circuited cheaply via A3A_fnc_isDaytime.

    Locality-safe: enemy groups are owned by the server or a headless client; every knowledge op is routed
    to the group owner with remoteExec [fn, leader _group]. CfgRemoteExec is open on this mission.

    Tunables live in fn_initVarUltimate.sqf (A3U_groundDetection_* / A3U_groundDet_* / A3U_flashlight* /
    A3U_smoke* / A3U_suppressor*).

Arguments:
    None.

Return Value:
    <NIL>

Scope: Server
Environment: Scheduled (must be spawned)
Public: No

Example:
    [] spawn A3A_fnc_groundDetection;
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

if (!isServer) exitWith {};
if !(missionNamespace getVariable ["A3U_groundDetection_enabled", true]) exitWith {
    Info("groundDetection disabled (A3U_groundDetection_enabled = false)");
};

Info("groundDetection loop started");

// Smoke types we treat as concealing (matches the muzzle/signal smoke families players actually deploy).
private _smokeTypes = ["SmokeShell","SmokeShellGreen","SmokeShellRed","SmokeShellBlue","SmokeShellOrange","SmokeShellYellow","SmokeShellPurple"];

while {true} do {
    private _interval = missionNamespace getVariable ["A3U_groundDetection_interval", 10];

    // Is it daytime? Cached, server-authoritative. D2 (light risk) and D5 (night ceiling) are night-only;
    // D3 (smoke) still runs in daytime, so we cannot blanket-skip the whole tick when it's daytime.
    private _isDay = [] call A3A_fnc_isDaytime;

    // Base darkness from ambient brightness: bright day ~ 0, pitch black ~ 1. Reuse nightAirStealth's math
    // and the same brightDay/brightNight anchor knobs so air and ground darkness read identically.
    private _brightDay = missionNamespace getVariable ["A3U_nightAir_brightDay", 25];
    private _brightNight = missionNamespace getVariable ["A3U_nightAir_brightNight", 1];
    getLighting params ["", "_brightness"];
    private _darkBase = linearConversion [_brightDay, _brightNight, _brightness, 0, 1, true];
    private _fogWeight = missionNamespace getVariable ["A3U_nightAir_fogWeight", 0.8];

    // On-foot players only: alive, with a body, NOT riding an aircraft (that is nightAirStealth's job).
    // allPlayers (not just hasInterface) so this works on a dedicated server / HC too. Exclude units in
    // the air (parachuting/flying) and those inside aircraft - this is the GROUND analogue.
    private _players = allPlayers select {
        !isNull _x
        && {alive _x}
        && {
            private _veh = objectParent _x;
            isNull _veh || {!(_veh isKindOf "Air")}
        }
    };
    if (_players isEqualTo []) then { sleep _interval; continue };

    // Pull the knobs once per tick.
    private _scanRadius = missionNamespace getVariable ["A3U_groundDet_scanRadius", 500];
    private _flashBoost = missionNamespace getVariable ["A3U_flashlightRevealBoost", 1.5];
    private _smokeRadius = missionNamespace getVariable ["A3U_smokeConcealRadius", 25];
    private _smokeStrength = missionNamespace getVariable ["A3U_smokeConcealStrength", 0.6];
    private _nightCeilDist = missionNamespace getVariable ["A3U_groundDet_nightCeilDist", 250];

    {
        private _player = _x;

        // Per-player darkness: fog can push a dim evening toward full effect (same fold as nightAirStealth).
        // Only meaningful for the night-only paths; computed once and reused.
        private _vis = [_player, false] call A3A_fnc_fogCheck;
        private _dark = (_darkBase max ((1 - _vis) * _fogWeight)) min 1;

        // Is this player lit up (D2)? Weapon light on, or an IR laser active. Cheap booleans, read once.
        // D2: is this player lit up? isFlashlightOn / isIRLaserOn are BINARY (unit isXOn weapon) and
        // report whether a linked attachment is actually switched ON. Reliable where the player is local
        // (listen host / their own client); on a dedicated server a remote player's on/off state may not
        // be synced, in which case D2 simply under-fires - it only ever ADDS detection, never hides.
        private _cw = currentWeapon _player;
        private _lit = _cw != "" && {(_player isFlashlightOn _cw) || {_player isIRLaserOn _cw}};

        // Is this player inside a smoke cloud (D3)? One nearestObjects probe, reused for every enemy group.
        private _inSmoke = (count (nearestObjects [getPosATL _player, _smokeTypes, _smokeRadius])) > 0;

        // Enemy ground groups in range that currently have SOME contact on this player.
        private _grps = allGroups select {
            side _x in [Occupants, Invaders]
            && {units _x isNotEqualTo []}
            && {(leader _x) distance _player < _scanRadius}
        };

        {
            private _g = _x;
            private _leader = leader _g;
            private _dist = _leader distance _player;
            private _know = _leader knowsAbout _player;

            // ---- (D2) FLASHLIGHT / IR AT NIGHT: lights make you EASIER to spot ----
            // Night-only and only when the player is actually lit. Additive reveal scaled by darkness, so a
            // bright dusk barely matters and a pitch-black night maximally punishes a visible light source.
            // This path only ever INCREASES knowledge, so it is balance-safe (never hides a player).
            if (!_isDay && {_lit} && {_dark > 0.2}) then {
                private _boost = _flashBoost * _dark;
                [_leader, _player, _boost] remoteExec ["reveal", _leader];
            };

            // ---- (D3) SMOKE CONCEALMENT: smoke degrades tracking, day or night ----
            // Probabilistic forgetTarget scaled by A3U_smokeConcealStrength. We only degrade an EXISTING
            // contact (knowsAbout meaningful); if the enemy had nothing, there is nothing to forget. Kept
            // probabilistic so smoke flickers contact rather than wiping it outright at point-blank range.
            if (_inSmoke && {_know > 0.5} && {random 1 < _smokeStrength}) then {
                [_leader, _player] remoteExec ["forgetTarget", _leader];
            };

            // ---- (D5) NIGHT / FOG GROUND SPOTTING: mild far-and-dark knowledge ceiling ----
            // Only beyond _nightCeilDist, only in real darkness, and the ceiling stays HIGH so this is a
            // gentle nudge, never a cloak. Close-range firefights (_dist <= _nightCeilDist) are fully
            // untouched. The ceiling eases upward as the night brightens, so moonlit nights barely cap.
            if (!_isDay && {_dark > 0.25} && {_dist > _nightCeilDist}) then {
                // Fraction of the way from the ceiling-onset distance out to the scan edge (0..1).
                private _far = linearConversion [_nightCeilDist, _scanRadius, _dist, 0, 1, true];
                // Ceiling: ~1.5 at the onset distance falling toward ~0.8 at the far edge on a pitch-black
                // night; raised back up as it gets brighter so partial darkness barely bites. Conservative:
                // knowsAbout 1.5 still lets the group engage - it just can't lock a perfect fix from afar.
                private _ceil = linearConversion [0, 1, _far, 1.5, 0.8, true];
                _ceil = _ceil + (1 - _dark) * (4 - _ceil);   // bright-ish night -> ceiling climbs toward 4 (no-op)
                if (_know > _ceil) then {
                    [_leader, _player] remoteExec ["forgetTarget", _leader];
                };
            };
        } forEach _grps;
    } forEach _players;

    sleep _interval;
};
