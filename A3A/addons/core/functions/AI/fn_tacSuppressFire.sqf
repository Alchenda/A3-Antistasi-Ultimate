#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Lays suppressive fire on the positions where the group BELIEVES the enemy is (never on a
    target it does not know). Fire is aimed at a position, not at the man, so it keeps landing on
    a window or a wall after he has ducked out of sight, which is the point of suppression.

    Safety: a man does not fire when the ground is in the way, when a squad-mate is close to the
    target (fire is lifted as the maneuver element closes in) or when a squad-mate stands in his
    line of fire. Machine gunners and mounted gunners fire on a short cooldown, riflemen on a
    long one so the squad does not empty its magazines into a hedge.

Arguments:
    0: <ARRAY>   units that should fire (on foot or mounted gunners)
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <BOOL>    ignore the per-unit cooldown (opening volley of an ambush, covering a withdrawal)

Return Value:
    <NUMBER> units that were ordered to fire

Scope: Server/HC (where the units are local)
Environment: Any
Public: No

Example: [_fire + _fixed, _sit] call A3A_fnc_tacSuppressFire;
*/

params ["_units", "_sit", ["_force", false]];

if (_units isEqualTo []) exitWith {0};

private _targets = (_sit get "enemies") select {(_x select 2) isNotEqualTo "AIR"};
if (_targets isEqualTo []) exitWith {0};
if (count _targets > 3) then {_targets resize 3};         // the three nearest: spread fire, do not chase everything

private _group = group (_units select 0);
private _own = (units _group) select {alive _x};
private _cdMG = missionNamespace getVariable ["A3U_brain_suppressCooldownMG", 12];
private _cdRifle = missionNamespace getVariable ["A3U_brain_suppressCooldownRifle", 30];
private _duration = missionNamespace getVariable ["A3U_brain_suppressDuration", 10];
private _ordered = 0;

{
    private _unit = _x;
    if (!alive _unit || {!local _unit}) then {continue};
    if (!_force && {time < (_unit getVariable ["A3A_tacSuppCd", 0])}) then {continue};

    private _target = selectRandom _targets;
    private _bel = _target select 4;
    // x/y are the believed position; only the storey height is taken from the man himself
    private _floor = (((getPosATL (_target select 3)) select 2) max 0) min 30;
    private _aim = (AGLToASL [_bel select 0, _bel select 1, 0]) vectorAdd [0, 0, _floor + 1.1];

    private _dist = _unit distance2D _bel;
    if (_dist < 20 || {_dist > 550}) then {continue};
    if (terrainIntersectASL [eyePos _unit, _aim]) then {continue};
    if ((_own findIf {_x isNotEqualTo _unit && {(_x distance2D _bel) < 25}}) != -1) then {continue};

    private _bearing = _unit getDir _bel;
    if ((_own findIf {
        _x isNotEqualTo _unit
        && {(vehicle _x) isNotEqualTo (vehicle _unit)}       // crew-mates share the hull, they are not "in front"
        && {(_unit distance2D _x) < _dist}
        && {(abs ((((_unit getDir _x) - _bearing + 540) % 360) - 180)) < 8}
    }) != -1) then {continue};

    private _heavy = !isNull objectParent _unit || {(_unit getVariable ["typeOfSoldier", ""]) in ["MGMan", "StaticGunner"]};
    _unit doSuppressiveFire _aim;
    _unit suppressFor _duration;
    _unit setVariable ["A3A_tacSuppCd", time + ([_cdRifle, _cdMG] select _heavy)];
    _ordered = _ordered + 1;
} forEach _units;

_ordered
