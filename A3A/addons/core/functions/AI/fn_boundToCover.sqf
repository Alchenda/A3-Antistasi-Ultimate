#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Advance units toward _nearX in short bounds between cover. Each eligible unit
    (on foot, able to fight, not already maneuvering) picks a nearby cover point
    via A3A_fnc_coverage and bounds to it ONLY if that point is closer to the
    enemy than it currently is. Short bounds, not a full charge; units stay in
    COMBAT and keep the ability to fire. Per-unit cooldown throttles the bounds.

Arguments:
    <ARRAY>  _units units to advance
    <OBJECT> _nearX a known enemy to advance toward

Return Value:
    <NIL>

Scope: Server/HC (must run where the units are LOCAL)
Environment: Scheduled (spawn)

Example: [_units, _nearX] spawn A3A_fnc_boundToCover;
*/

params ["_units", "_nearX"];

if (!isServer) exitWith {};
if (!(missionNamespace getVariable ["A3U_tacticalAI_coverAdvance", true])) exitWith {};
if (isNil "_units" || {_units isEqualTo []}) exitWith {};
if (isNil "_nearX" || {isNull _nearX}) exitWith {};

private _cd = missionNamespace getVariable ["A3U_coverAdvance_cooldown", 15];
private _enemyPos = position _nearX;

{
    private _unit = _x;

    // Eligibility: local, able to fight, on foot, and NOT doing other maneuver
    // logic (don't fight the flank / building-clear routines).
    if (isNull _unit) then {continue};
    if (!local _unit) then {continue};
    if (!([_unit] call A3A_fnc_canFight)) then {continue};
    if (!(isNull objectParent _unit)) then {continue};
    if (_unit getVariable ["maneuvering", false]) then {continue};

    // Per-unit cooldown so each man bounds, not sprints continuously.
    if (time < (_unit getVariable ["A3A_boundCd", 0])) then {continue};

    // Find a cover point near the unit, oriented relative to the enemy.
    private _cover = [_unit, _nearX] call A3A_fnc_coverage;
    if (isNil "_cover" || {!(_cover isEqualType [])} || {_cover isEqualTo []}) then {continue};

    // Only bound if the cover point actually gains ground toward the enemy.
    private _curDist = _unit distance2D _enemyPos;
    private _coverDist = _cover distance2D _enemyPos;
    if (_coverDist >= _curDist) then {continue};

    // Short bound: keep COMBAT behaviour (still able to fire) and move up.
    _unit setBehaviour "COMBAT";
    _unit setVariable ["A3A_boundCd", time + _cd];
    _unit doMove _cover;
} forEach _units;
