#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_rungArea
    Ladder rung 4 add-on: one AREA support on the incident position through upstream createSupport.
    Order MORTAR -> ARTILLERY -> HOWITZER (each only if the faction has it; createSupport returns ""
    for missing types). Environment: server, scheduled.

    Safety mirrors upstream requestSupport: no area fire with any friendly unit within 150 m,
    and Occupants never shell inside a town or near civilians.

    Params:  0 _side <SIDE>  1 _pos <POS2D>
    Returns: <STRING> support name, "" if skipped or failed
*/

params ["_side", "_pos"];

if (units _side inAreaArray [_pos, 150, 150] isNotEqualTo []) exitWith { ASE_LOG("ASE rung 4: area support skipped - friendlies near target"); "" };
if (_side == Occupants && {
    (citiesX findIf { _pos inArea _x }) != -1 || { units civilian inAreaArray [_pos, 150, 150] isNotEqualTo [] }
}) exitWith { ASE_LOG("ASE rung 4: area support skipped - town or civilians near target"); "" };

private _spend = missionNamespace getVariable ["A3A_balanceVehicleCost", 110];
private _name = "";
{
    _name = [_x, _side, _pos, _spend, objNull, _pos, 0.3] call A3A_fnc_createSupport;
    if (_name isNotEqualTo "") exitWith {};
} forEach ["MORTAR", "ARTILLERY", "HOWITZER"];
_name
