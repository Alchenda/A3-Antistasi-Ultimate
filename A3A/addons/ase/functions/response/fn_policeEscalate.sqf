#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_policeEscalate
    A police sweep that found trouble calls in a heavy QRF (ladder rung 3) at its position.
    The planner is bypassed on purpose (the police already judged the situation), but the hard
    limits still apply: the global cap, the side's defence pool and, with budgets on, the region
    ledger. The upstream TROOPS dedupe is skipped (the police's own strike would always match).
    If rung 3 cannot be afforded, rung 2 is tried. Sets the rung's region cooldown like any response.

    Params:  0 name <STRING> police response  1 side  2 pos
    Returns: <NUMBER> rung reserved and dispatched, 0 = none
*/

params ["_name", "_side", "_pos"];
private _state = ASE_STATE;
private _regionId = [_pos] call A3U_ASE_fnc_regionOf;
private _record = [serverTime, "POLICE_SWEEP", _pos, _side, 1, 0, _regionId, _name];

private _vehCost = missionNamespace getVariable ["A3A_balanceVehicleCost", 110];
private _pool = missionNamespace getVariable [["A3A_resourcesDefenceInv", "A3A_resourcesDefenceOcc"] select (_side == Occupants), 0];
private _avail = [1e9, [_regionId, _side] call A3U_ASE_fnc_budgetAvailable] select ASE_FLAG("A3U_ASE_budgets");
private _full = count (_state get "activeResponses") >= (missionNamespace getVariable ["A3U_ASE_maxConcurrent", 4]);

private _rung = 0;
if (!_full) then {
    {
        private _cost = _vehCost * (ASE_RUNG_COSTMUL select _x);
        if (_pool >= _cost && { _avail >= _cost }) exitWith { _rung = _x };
    } forEach [3, 2];
};
if (_rung == 0) exitWith {
    Info_2("ASE police %1: escalation refused (cap or resources) at %2",_name,_pos);
    0
};

private _entry = [_record, _rung, round (_vehCost * (ASE_RUNG_COSTMUL select _rung))] call A3U_ASE_fnc_reserveResponse;
[_entry, _record] spawn A3U_ASE_fnc_dispatch;
_rung
