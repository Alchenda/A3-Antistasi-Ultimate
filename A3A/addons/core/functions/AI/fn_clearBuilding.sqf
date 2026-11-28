#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Fireteam building clear. A small element flows into a building toward the
    enemy direction, each man taking a distinct buildingPos slot: one unit
    overwatches/holds while the next moves in. Kept in COMBAT so they still
    fight; AI re-enabled on arrival. Recalls the group when cleared.

Arguments:
    <ARRAY> array of flanker units that will clear the building
    <OBJECT> _nearX a known enemy to orient the clear toward
    <OBJECT> _building the building to clear/occupy

Return Value:
    <NIL>

Scope: Server/HC (AI is server/HC-local)
Environment: Scheduled (spawn)

Example: [_units, _nearX, _building] spawn A3A_fnc_clearBuilding;
*/

params ["_units", "_nearX", "_building"];

if (!isServer) exitWith {};
if (!(missionNamespace getVariable ["A3U_tacticalAI_buildingClear", true])) exitWith {};
if (isNil "_units" || {_units isEqualTo []}) exitWith {};
if (isNull _building) exitWith {};

// Only operate on units that are local, alive and able to fight.
_units = _units select {!isNull _x && {local _x} && {[_x] call A3A_fnc_canFight}};
if (_units isEqualTo []) exitWith {};

// Cap the element size via the tunable; a fireteam-sized stack is plenty.
private _maxUnits = missionNamespace getVariable ["A3U_buildingClear_maxUnits", 3];
if (count _units > _maxUnits) then {_units resize _maxUnits};

private _buildingPos = _building buildingPos -1;
if (_buildingPos isEqualTo []) exitWith {};

// Reuse the existing "assaulted" flag so other logic treats this building as busy.
_building setVariable ["assaulted", true];

private _groupX = group (_units select 0);

// Order the available positions by closeness to the enemy direction so the
// element stacks toward the threat (reuse of the buildingPos + distinct-slot
// idea from fn_hideInBuilding, but ordered toward _nearX).
private _enemyPos = position _nearX;
_buildingPos = [_buildingPos, [], {_x distance _enemyPos}, "ASCEND"] call BIS_fnc_sortBy;

// Assign each unit a distinct slot; drop extra units if there aren't enough slots.
private _pairs = [];
{
    if (_forEachIndex >= count _buildingPos) exitWith {};
    _pairs pushBack [_x, _buildingPos select _forEachIndex];
} forEach _units;
if (_pairs isEqualTo []) exitWith {_building setVariable ["assaulted", false]};

// Stack entry: one man holds (overwatch) while the next moves in. We step through
// the pairs with a short settle between each so they occupy in sequence, not all at once.
{
    _x params ["_unit", "_slot"];
    if (!([_unit] call A3A_fnc_canFight)) then {continue};

    _unit setVariable ["maneuvering", true];
    // Keep COMBAT behaviour and the ability to fight; only quiet pathing/cover churn.
    _unit setBehaviour "COMBAT";
    _unit doMove _slot;

    // Per-unit arrival watcher: re-enable nothing special (we never disabled TARGET),
    // just release the maneuvering flag and settle the unit onto its slot.
    [_unit, _slot] spawn {
        params ["_unit", "_slot"];
        private _timeOut = time + 45;
        waitUntil {
            sleep 1;
            (_unit distance _slot < 1.5)
            || {!([_unit] call A3A_fnc_canFight)}
            || {time > _timeOut}
            || {!(_unit getVariable ["maneuvering", false])}
        };
        if (alive _unit && {_unit getVariable ["maneuvering", false]}) then {
            _unit forceSpeed 0;
        };
    };

    // Let this man get moving / hold before sending the next one in (bounding stack).
    sleep 2;
} forEach _pairs;

// Hold the building until the threat is gone or the clear times out.
private _timeOut = time + 90;
while {true} do {
    if (time > _timeOut) exitWith {};
    if (!([_nearX] call A3A_fnc_canFight)) exitWith {};
    // Bail if the whole element is down / recalled.
    if ((_units findIf {([_x] call A3A_fnc_canFight) && {_x getVariable ["maneuvering", false]}}) == -1) exitWith {};
    sleep 5;
};

// Cleared: release the building flag and recall the group to normal behaviour.
_building setVariable ["assaulted", false];
{
    _x setVariable ["maneuvering", false];
    _x forceSpeed -1;
} forEach _units;
_groupX call A3A_fnc_recallGroup;
