#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Gives a group back from the tactical brain to whoever runs it normally (PATCOM). Undoes only
    what the brain did: men it touched get their AI features, stance and watch direction back and
    are told to fall in on the leader; the group gets a neutral combat mode and PATCOM is told its
    combat modes are stale so it re-applies its own on the next tick. Units the brain never
    touched (tower sentries pinned by other systems and so on) are left exactly as they were.

    Safe to call on a group the brain is not running.

Arguments:
    0: <GROUP>
    1: <BOOL> also terminate a running brain script (used by routines that take the group over,
              e.g. A3A_fnc_enemyReturnToBase). The brain itself passes false.

Return Value:
    <NIL>

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, true] call A3A_fnc_tacRelease;
*/

params ["_group", ["_terminate", false]];

if (isNull _group) exitWith {};

if (_terminate) then {
    private _handle = _group getVariable "A3A_tacBrainHandle";
    if (!isNil "_handle") then {terminate _handle};
};

private _wasActive = _group getVariable ["A3A_tacBrainActive", false];
private _leader = leader _group;

{
    private _unit = _x;
    if (_unit getVariable ["A3A_tacTouched", false]) then {
        if (alive _unit && {local _unit}) then {
            if (_unit getVariable ["A3A_tacMoving", false]) then {
                _unit enableAI "SUPPRESSION";
            };
            _unit setUnitPos "AUTO";
            _unit setUnitCombatMode "YELLOW";          // hunters were weapons-free, men broken off an attack order on never-fire
            _unit doWatch objNull;
            _unit forceSpeed -1;
            _unit doFollow _leader;
        };
        {_unit setVariable [_x, nil]} forEach ["A3A_tacTouched", "A3A_tacMoving", "A3A_tacDest", "A3A_tacHeld", "A3A_tacStance", "A3A_tacSuppCd", "A3A_tacPrevMode", "A3A_tacProneUntil"];
    };
} forEach (units _group);

{_group setVariable [_x, nil]} forEach [
    "A3A_tacBrainHandle", "A3A_tacTactic", "A3A_tacHint", "A3A_tacReinforce", "A3A_tacCompromised",
    "A3A_tacCoverTaken", "A3A_tacContactStart", "A3A_tacFriendCache", "A3A_tacBldCache", "A3A_tacAssets",
    "A3A_tacLastKnown"
];
_group setVariable ["A3A_tacBrainActive", false];

if (_wasActive && {local _group}) then {
    _group enableAttack true;
    _group setCombatMode "YELLOW";
    _group setVariable ["PATCOM_Combat_Modes_Set", false];
};

nil
