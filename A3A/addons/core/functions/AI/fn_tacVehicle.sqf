#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Tactic VEHICLE: the brain for a group whose leader is mounted in a ground vehicle (patrol
    cars, APCs, tanks). A vehicle crew that just drives at the nearest contact gets killed by the
    first man with a launcher, so in order of priority:

      1 evade:    hit, or an enemy launcher known nearby -> smoke and pull back out of it
      2 standoff: infantry close in among buildings -> back off to stand-off range instead of
                  driving into the street
      3 support:  hose the believed enemy position (the building he is in) from where it stands
      4 advance:  otherwise close to stand-off range of the nearest known enemy

    Dismounted squad-mates, if any, are left to the engine.

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <HASHMAP> state of this tactic run (empty on the first call)

Return Value:
    <BOOL> finished (never)

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit, _state] call A3A_fnc_tacVehicle;
*/

params ["_group", "_sit", "_state"];

private _now = time;
private _leader = leader _group;
private _veh = objectParent _leader;
if (isNull _veh || {!local _veh}) exitWith {false};

if !(_state getOrDefault ["init", false]) then {
    _state set ["init", true];
    _group setBehaviourStrong "COMBAT";
    _group setCombatMode "RED";
    _group setSpeedMode "NORMAL";
};

if ((_sit get "enemyCount") == 0) exitWith {false};
if (!canMove _veh) exitWith {false};                    // immobilised: A3A_fnc_crewBail deals with it

private _threat = _sit get "threatPos";
private _dist = _sit get "dist";
private _standoff = missionNamespace getVariable ["A3U_brain_vehStandoff", 120];
private _vpos = getPosATL _veh;
private _away = _threat getDir _vpos;

// 1 --- evade ---------------------------------------------------------------------------------
private _launcherNear = ((_sit get "enemies") findIf {
    (_x select 2) isEqualTo "INF" && {(_x select 0) < 250} && {(secondaryWeapon (_x select 3)) isNotEqualTo ""}
}) != -1;
private _hitRecently = (_now - (_group getVariable ["A3A_tacLastHit", -1e6])) < 10;

if ((_launcherNear || {_hitRecently && {damage _veh > 0.3}}) && {_now >= (_state getOrDefault ["evadeCd", 0])}) exitWith {
    _state set ["evadeCd", _now + (missionNamespace getVariable ["A3U_brain_vehEvadeCooldown", 60])];
    _state set ["moveCd", _now + 25];
    [_veh] call A3A_fnc_smokeCoverAuto;
    private _p = _vpos getPos [100, _away + (random 60) - 30];
    if (!surfaceIsWater _p) then {_veh doMove [_p select 0, _p select 1, 0]};
    false
};

// 3 --- support by fire (runs alongside 2 and 4) -------------------------------------------------
if (_now >= (_state getOrDefault ["fireCd", 0])) then {
    private _gunner = gunner _veh;
    if (!isNull _gunner && {alive _gunner}) then {
        if (([[_gunner], _sit, true] call A3A_fnc_tacSuppressFire) > 0) then {
            _state set ["fireCd", _now + (missionNamespace getVariable ["A3U_brain_suppressCooldownMG", 12])];
        };
    };
};

if (_now < (_state getOrDefault ["moveCd", 0])) exitWith {false};

// 2 --- stand off from infantry in built-up ground ------------------------------------------------
if (_dist < _standoff && {_sit get "enemyInBuilding" || {(_sit get "buildingsNear") > 2}}) exitWith {
    _state set ["moveCd", _now + 30];
    private _p = _threat getPos [_standoff + 30, _away];
    if (!surfaceIsWater _p) then {_veh doMove [_p select 0, _p select 1, 0]};
    false
};

// 4 --- advance to stand-off range ----------------------------------------------------------------
if (_dist > _standoff * 2.5) then {
    _state set ["moveCd", _now + 30];
    private _p = _threat getPos [_standoff, _away];
    if (!surfaceIsWater _p) then {_veh doMove [_p select 0, _p select 1, 0]};
};

false
