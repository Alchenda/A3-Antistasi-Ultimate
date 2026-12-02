#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_rungPolice
    Ladder rung 1: one police car from the nearest usable land base drives to the incident.
    Environment: server. Picks the base and charges the cost here, then runs
    A3U_ASE_fnc_policeRoutine on the least-loaded headless client via A3A_fnc_scheduler
    (the same distribution upstream land QRFs use).

    Resource accounting matches upstream createSupport: the defence pool is charged, and the spend
    and a small TROOPS strike are registered, so upstream requestSupport sees the police response
    and does not stack a QRF on top of it straight away.

    Faction fallbacks: vehicle vehiclesPolice -> vehiclesMilitiaCars -> vehiclesLightUnarmed;
    cargo groupPoliceOfficers -> the vehicle's normal cargo. No vehicle at all = rung unavailable.

    Params:  0 _side <SIDE>  1 _pos <POS2D>  2 _cost <NUMBER>  3 _duration <NUMBER> seconds
    Returns: <STRING> response name, "" if unavailable
*/

params ["_side", "_pos", "_cost", "_duration"];

private _faction = [A3A_faction_occ, A3A_faction_inv] select (_side == Invaders);
private _vehType = "";
{
    private _list = _faction getOrDefault [_x, []];
    if (_list isNotEqualTo []) exitWith { _vehType = selectRandom _list };
} forEach ["vehiclesPolice", "vehiclesMilitiaCars", "vehiclesLightUnarmed"];
if (_vehType isEqualTo "") exitWith { Info_1("ASE police: %1 has no police/militia/light vehicles",_side); "" };
private _troopType = ["Normal", "Police"] select ((_faction getOrDefault ["groupPoliceOfficers", []]) isNotEqualTo []);

private _base = [_side, _pos] call A3A_fnc_availableBasesLand;
if (isNil "_base") exitWith { Info("ASE police: no land base available"); "" };
[_base, 1] call A3A_fnc_addTimeForIdle;

A3A_supportCount = A3A_supportCount + 1;
private _name = format ["ASEPOLICE%1", A3A_supportCount];

[-_cost, _side, "defence"] call A3A_fnc_addEnemyResources;
A3A_supportSpends pushBack [_side, _pos, _pos, _cost, time];
A3A_supportStrikes pushBack [_side, "TROOPS", _pos, time + _duration, _duration, _cost];

[[_name, _side, _base, _pos, _vehType, _troopType, _cost, _duration], "A3U_ASE_fnc_policeRoutine"] call A3A_fnc_scheduler;
_name
