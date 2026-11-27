/*
Author: Antistasi Ultimate
    Server-side loop that degrades enemy AI spotting/tracking of flying player (teamPlayer) aircraft at night,
    mirroring real-life night air defence. The darker the night the stronger the effect: strongest on a
    moonless, overcast, foggy night; weak under a bright clear moon; zero in daylight. Three mechanics, each
    scaled by darkness and by range to the aircraft:
      (a) Lose-sight / reacquire - a knowing group briefly loses the aircraft (forgetTarget); the engine
          re-spots it naturally if line of sight holds, so contact flickers rather than being wiped.
      (b) Knowledge ceiling - caps how high knowsAbout may climb, tighter the farther away, so a dark fast
          mover can't be perfectly tracked from distance.
      (c) Deception - a spotter relays a MISLEADING contact (wrong position along a wrong heading) via
          createTarget, so the side slews onto empty air.

    Radar-equipped enemy vehicles/groups (radarType 2/4, the same test as fn_AIVEHinit) are fully exempt:
    radar is not blinded by darkness. Only teamPlayer aircraft and only Occupants/Invaders groups are touched.

    Darkness is read from getLighting ambient brightness (already folds in moon phase and overcast) plus a fog
    boost via A3A_fnc_fogCheck. Daylight is short-circuited cheaply via A3A_fnc_isDaytime.

    Locality-safe: enemy groups are owned by the server or a headless client; every knowledge op is routed to
    the group owner with remoteExec [fn, leader _group]. CfgRemoteExec is open on this mission.

    Tunables live in fn_initVarUltimate.sqf (A3U_nightAir* / A3U_nightAirStealth*).

Arguments:
    None.

Return Value:
    <NIL>

Scope: Server
Environment: Scheduled (must be spawned)
Public: No

Example:
    [] spawn A3A_fnc_nightAirStealth;
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

if (!isServer) exitWith {};
if !(missionNamespace getVariable ["A3U_nightAirStealth_enabled", true]) exitWith {
    Info("nightAirStealth disabled (A3U_nightAirStealth_enabled = false)");
};

Info("nightAirStealth loop started");

while {true} do {
    private _interval = missionNamespace getVariable ["A3U_nightAirStealth_interval", 15];

    // Cheap daylight short-circuit (30 s cached, server-authoritative).
    if ([] call A3A_fnc_isDaytime) then { sleep _interval; continue };

    // Base darkness from ambient brightness: bright moonlit ~ low, pitch black ~ 1.
    private _brightDay = missionNamespace getVariable ["A3U_nightAir_brightDay", 25];
    private _brightNight = missionNamespace getVariable ["A3U_nightAir_brightNight", 1];
    getLighting params ["", "_brightness"];
    private _darkBase = linearConversion [_brightDay, _brightNight, _brightness, 0, 1, true];
    private _fogWeight = missionNamespace getVariable ["A3U_nightAir_fogWeight", 0.8];

    // Flying player aircraft only (excludes parked/landing/stationary-hover).
    private _minAGL = missionNamespace getVariable ["A3U_nightAir_minAGL", 20];
    private _minSpeed = missionNamespace getVariable ["A3U_nightAir_minSpeed", 5];
    private _aircraft = vehicles select {
        side _x == teamPlayer
        && {_x isKindOf "Air"}
        && {!isNull driver _x}
        && {((getPosATL _x) select 2) >= _minAGL}
        && {vectorMagnitude velocity _x >= _minSpeed}
    };
    if (_aircraft isEqualTo []) then { sleep _interval; continue };

    // Pull the rest of the knobs once per tick.
    private _scanRadius = missionNamespace getVariable ["A3U_nightAir_scanRadius", 2000];
    private _forgetThreshold = missionNamespace getVariable ["A3U_nightAir_forgetThreshold", 1.0];
    private _forgetChance = missionNamespace getVariable ["A3U_nightAir_forgetChance", 0.35];
    private _knowCeilNear = missionNamespace getVariable ["A3U_nightAir_knowCeilNear", 2.0];
    private _knowCeilFar = missionNamespace getVariable ["A3U_nightAir_knowCeilFar", 1.0];
    private _knowCeilDist = missionNamespace getVariable ["A3U_nightAir_knowCeilDist", 400];
    private _deception = missionNamespace getVariable ["A3U_nightAir_deceptionEnabled", true];
    private _decChance = missionNamespace getVariable ["A3U_nightAir_deceptionChance", 0.15];
    private _decOffMin = missionNamespace getVariable ["A3U_nightAir_deceptionOffsetMin", 150];
    private _decOffMax = missionNamespace getVariable ["A3U_nightAir_deceptionOffsetMax", 500];
    private _decHdgErr = missionNamespace getVariable ["A3U_nightAir_deceptionHeadingErr", 90];

    {
        private _ac = _x;

        // Per-aircraft darkness: fog can push a dim night toward full effect.
        private _vis = [_ac, false] call A3A_fnc_fogCheck;
        private _dark = (_darkBase max ((1 - _vis) * _fogWeight)) min 1;
        if (_dark <= 0.05) exitWith {};     // bright/clear enough here - leave this aircraft alone

        // Enemy groups that currently know about this aircraft and are in range.
        private _grps = allGroups select {
            side _x in [Occupants, Invaders]
            && {units _x isNotEqualTo []}
            && {(leader _x) distance _ac < _scanRadius}
            && {(leader _x) knowsAbout _ac >= _forgetThreshold}
        };

        {
            private _g = _x;
            private _leader = leader _g;

            // Radar exemption: if any unit rides a radar vehicle, the group is radar-capable -> untouched.
            private _hasRadar = (units _g) findIf {
                private _v = objectParent _x;
                !isNull _v && {getNumber (configOf _v >> "radarType") in [2, 4]}
            } != -1;

            if (!_hasRadar) then {
                private _dist = _leader distance _ac;
                private _know = _leader knowsAbout _ac;
                // Nearer contacts are harder to shake; far ones degrade readily.
                private _rng = linearConversion [_scanRadius * 0.3, _scanRadius, _dist, 1, 0.1, true];

                // (a) brief lose-sight, and (b) knowledge ceiling - both collapse to one forgetTarget.
                private _ceil = linearConversion [_knowCeilDist, _scanRadius, _dist, _knowCeilNear, _knowCeilFar, true];
                _ceil = _ceil + (1 - _dark) * (4 - _ceil);   // bright night barely caps
                private _doForget = (random 1 < (_forgetChance * _dark * _rng)) || {_know > _ceil};
                if (_doForget) then {
                    [_leader, _ac] remoteExec ["forgetTarget", _leader];
                };

                // (c) deception: relay a false contact at a wrong position along a wrong heading.
                if (_deception && {random 1 < (_decChance * _dark * _rng)}) then {
                    private _off = _decOffMin + random (_decOffMax - _decOffMin);
                    private _d = (getDir _ac) + (_decHdgErr * ((random 2) - 1));
                    private _falsePos = (getPosASL _ac) vectorAdd [_off * sin _d, _off * cos _d, 0];
                    [[_leader, _ac, _falsePos], {
                        params ["_l", "_acx", "_p"];
                        // createTarget's signature is engine-version sensitive; keep a bad call a no-op.
                        try {
                            _l createTarget [typeOf _acx, _p, 0.5, 0.3];
                        } catch {
                            if (isNil "A3U_nightAir_ctWarned") then {
                                A3U_nightAir_ctWarned = true;
                                Error_1("nightAirStealth: createTarget failed, deception disabled for this session: %1", _exception);
                            };
                        };
                    }] remoteExec ["call", _leader];
                };
            };
        } forEach _grps;
    } forEach _aircraft;

    sleep _interval;
};
