#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_spendMul
    Multiplier on the location spend cap of upstream maxDefenceSpend (ASE hook in fn_maxDefenceSpend):

      linearConversion [0, cap, ledger, A3U_ASE_budgetMulMin, A3U_ASE_budgetMulMax, clamped]

    for the region holding the caller position. A region where the side holds no infrastructure
    (cap 0) gets the minimum. Returns exactly 1 while ASE, its state or budgets are off.

    Params:  0 _side <SIDE>  1 _pos <ARRAY> caller position
    Returns: <NUMBER>
*/

params ["_side", "_pos"];

if (!ASE_READY || { !ASE_FLAG("A3U_ASE_budgets") } || { !(_side in [Occupants, Invaders]) } || { !(_pos isEqualType []) }) exitWith { 1 };

private _region = (ASE_STATE get "regions") getOrDefault [[_pos] call A3U_ASE_fnc_regionOf, createHashMap];
if !("budget" in _region) exitWith { 1 };
private _idx = [0, 1] select (_side == Invaders);
private _cap = (_region getOrDefault ["budgetCap", [0, 0]]) select _idx;
private _min = missionNamespace getVariable ["A3U_ASE_budgetMulMin", 0.5];
private _max = missionNamespace getVariable ["A3U_ASE_budgetMulMax", 1.2];
private _mul = if (_cap <= 0) then { _min } else { linearConversion [0, _cap, (_region get "budget") select _idx, _min, _max, true] };
ASE_LOG_3("ASE spendMul %1 for side index %2 in region %3",_mul toFixed 2,_idx,_region get "id");
_mul
