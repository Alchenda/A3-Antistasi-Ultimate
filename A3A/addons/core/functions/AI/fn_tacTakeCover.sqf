#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Puts a set of men into cover from the believed threat. A man who already holds a position
    that still covers him from (roughly) the same threat is left where he is, so repeating the
    order every few seconds does not make the squad shuffle around. A man for whom nothing usable
    is found goes prone where he stands and faces the threat.

Arguments:
    0: <ARRAY>   units (local, on foot)
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <STRING>  stance in cover: "MIDDLE" (default) or "DOWN"
    3: <BOOL>    consider building positions
    4: <ARRAY>   search centre; [] = around each man. Used to pull a garrison back onto its ground
    5: <NUMBER>  search radius, -1 = A3U_brain_coverRadius
    6: <STRING>  "FIRE" or "HIDE" (see A3A_fnc_tacFindCover)

Return Value:
    <NIL>

Scope: Server/HC (where the units are local)
Environment: Any
Public: No

Example: [_fighters, _sit, "MIDDLE", true] call A3A_fnc_tacTakeCover;
*/

params ["_units", "_sit", ["_stance", "MIDDLE"], ["_useBuildings", false], ["_center", []], ["_radius", -1], ["_mode", "FIRE"]];

if (_units isEqualTo []) exitWith {};
if (_radius < 0) then {_radius = missionNamespace getVariable ["A3U_brain_coverRadius", 35]};

private _group = group (_units select 0);
private _threat = _sit get "threatPos";
private _watch = [_threat select 0, _threat select 1, 1.2];

// Men already in valid cover keep it (and keep their claim on it).
private _taken = [];
private _todo = [];
{
    private _held = _x getVariable ["A3A_tacHeld", []];
    if (_held isNotEqualTo []
        && {(_held select 2) isEqualTo _mode}
        && {((_held select 1) distance2D _threat) < 50}
        && {(_x distance2D (_held select 0)) < 8 || {!isNil {_x getVariable "A3A_tacDest"}}}) then {
        _taken pushBack (_held select 0);
    } else {
        _todo pushBack _x;
    };
} forEach _units;
_group setVariable ["A3A_tacCoverTaken", _taken];

{
    private _from = if (_center isEqualTo []) then {getPosATL _x} else {_center};
    private _pos = [_x, _threat, _radius, _from, _useBuildings, _mode] call A3A_fnc_tacFindCover;

    if (_pos isEqualTo [] && {_center isNotEqualTo []} && {(_x distance2D _center) > _radius}) then {
        // nothing covered near the rally point, but he still has to get back to it
        private _near = _center getPos [4 + random 10, random 360];
        _pos = [_near select 0, _near select 1, 0];
    };

    if (_pos isEqualTo []) then {
        _x setVariable ["A3A_tacTouched", true];
        _x setVariable ["A3A_tacHeld", [getPosATL _x, _threat, _mode]];
        _x setVariable ["A3A_tacStance", "DOWN"];
        _x setUnitPos "DOWN";
        _x doWatch _watch;
    } else {
        _x setVariable ["A3A_tacHeld", [_pos, _threat, _mode]];
        [_x, _pos, _stance, _watch, true] call A3A_fnc_tacMove;
    };
} forEach _todo;

nil
