#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_doctrineSEAD
    Air doctrine L3: suppression of rebel air defence at the position an aircraft was shot down
    from. Tries CAS, then AIRSTRIKE, then MORTAR through upstream createSupport (defence pool,
    supportSpends and supportStrikes as for any upstream support). Skipped if friendly units of the
    side are within 150 m of the target. Environment: server, scheduled.

    Params: 0 _side <SIDE>  1 _pos <ARRAY> origin of the anti-air fire
    Returns: <STRING> support name, "" if none was available
*/

params ["_side", "_pos"];
if (units _side inAreaArray [_pos, 150, 150] isNotEqualTo []) exitWith { ASE_LOG("ASE doctrine Air L3: SEAD skipped - friendlies near target"); "" };

private _spend = 1.5 * (missionNamespace getVariable ["A3A_balanceVehicleCost", 110]);
private _name = "";
{
    _name = [_x, _side, _pos, _spend, objNull, _pos, 0.5] call A3A_fnc_createSupport;
    if (_name isNotEqualTo "") exitWith {};
} forEach ["CAS", "AIRSTRIKE", "MORTAR"];
private _shown = [_name, "none available"] select (_name isEqualTo "");
Info_2("ASE doctrine Air L3: SEAD at %1 -> %2",_pos,_shown);
_name
