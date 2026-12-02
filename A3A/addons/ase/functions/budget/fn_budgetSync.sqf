#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_budgetSync
    Charges every defence-pool spend to the regional ledger of its caller position (DESIGN.md 4.4).
    Source: upstream A3A_supportSpends [side, callPos, targPos, resources, time]. It records every
    createSupport defence spend, the markerChange counterattack and ASE police. Each entry is
    charged once: a 6th element `true` is appended to mark it (upstream reads only the first
    five, D-37). Ledgers never go below 0 (D-38).

    Params: 0 _markOnly <BOOL> default false: mark the existing entries without charging them
            (init, so spends from before ASE started are not charged)
*/

params [["_markOnly", false]];

private _spends = missionNamespace getVariable ["A3A_supportSpends", []];
private _regions = ASE_STATE get "regions";
{
    if (count _x > 5) then { continue };
    _x pushBack true;
    if (_markOnly) then { continue };
    _x params ["_side", "_callPos", "", "_res"];
    if (!(_side in [Occupants, Invaders]) || { !(_callPos isEqualType []) } || { !(_res isEqualType 0) }) then { continue };
    private _region = _regions getOrDefault [[_callPos] call A3U_ASE_fnc_regionOf, createHashMap];
    if !("budget" in _region) then { continue };
    private _idx = [0, 1] select (_side == Invaders);
    private _ledger = _region get "budget";
    _ledger set [_idx, ((_ledger select _idx) - (_res max 0)) max 0];
    ASE_LOG_3("ASE budget: spend %1 charged to region %2 side index %3",round _res,_region get "id",_idx);
} forEach _spends;
