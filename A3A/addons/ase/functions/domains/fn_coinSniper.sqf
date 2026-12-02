#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_coinSniper
    COIN doctrine L1: a counter-sniper pair takes overwatch near a town incident. Server.

    The pair (groupTierSniper, else groupTierPatrolSniper; neither -> skipped) spawns at the
    nearest friendly military marker within 2.5 km that is not within 300 m of the incident.
    It moves to high ground found by BIS_fnc_findOverwatch within 600 m of the incident.
    Cost: 0.3 x A3A_balanceVehicleCost from the defence pool, charged as a support spend like the
    police rung. The routine (A3U_ASE_fnc_coinSniperRoutine) runs on the least-loaded headless
    client via A3A_fnc_scheduler and stays 15 min.

    Params: 0 _side <SIDE>  1 _pos <ARRAY> incident position
    Returns: <BOOL> sent
*/

params ["_side", "_pos"];
private _faction = [A3A_faction_occ, A3A_faction_inv] select (_side == Invaders);
private _groupType = [];
{
    private _tiered = _faction getOrDefault [_x, []];
    if (_tiered isNotEqualTo []) exitWith { _groupType = [_tiered] call SCRT_fnc_unit_getTiered };
} forEach ["groupTierSniper", "groupTierPatrolSniper"];
if (!(_groupType isEqualType []) || { _groupType isEqualTo [] }) exitWith { ASE_LOG("ASE doctrine COIN L1: faction has no sniper team - skipped"); false };

private _bases = (airportsX + milbases + outposts) select {
    sidesX getVariable [_x, sideUnknown] == _side && { markerPos _x distance2D _pos < 2500 } && { markerPos _x distance2D _pos > 300 }
};
if (_bases isEqualTo []) exitWith { ASE_LOG_1("ASE doctrine COIN L1: no base near %1 - skipped",_pos); false };
private _base = [_bases, _pos] call BIS_fnc_nearestPosition;

private _cost = round (0.3 * (missionNamespace getVariable ["A3A_balanceVehicleCost", 110]));
private _pool = missionNamespace getVariable [["A3A_resourcesDefenceInv", "A3A_resourcesDefenceOcc"] select (_side == Occupants), 0];
if (_pool < _cost) exitWith { ASE_LOG("ASE doctrine COIN L1: defence pool too low - skipped"); false };
[-_cost, _side, "defence"] call A3A_fnc_addEnemyResources;
A3A_supportSpends pushBack [_side, _pos, _pos, _cost, time];

private _overwatch = [_pos, 600, 150, 10, _pos] call BIS_fnc_findOverwatch;
Info_3("ASE doctrine COIN L1: sniper pair from %1 to overwatch %2 for incident at %3",_base,_overwatch,_pos);
[[_side, _base, _overwatch, _pos, _groupType, 900], "A3U_ASE_fnc_coinSniperRoutine"] call A3A_fnc_scheduler;
true
