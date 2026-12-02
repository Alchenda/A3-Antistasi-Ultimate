#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_budgetAvailable
    A region's ledger for a side, minus the holds of ASE responses reserved there but not yet
    dispatched (activeResponses index 7). The hold stops two incidents in a row from both
    passing the budget check before the first dispatch has spent anything.

    Params:  0 _regionId <STRING>  1 _side <SIDE>
    Returns: <NUMBER>
*/

params ["_regionId", "_side"];
private _region = (ASE_STATE get "regions") getOrDefault [_regionId, createHashMap];
if !("budget" in _region) exitWith { 0 };
private _avail = (_region get "budget") select ([0, 1] select (_side == Invaders));
{
    if ((_x select 2) == _regionId && { (_x select 3) == _side }) then { _avail = _avail - (_x param [7, 0]) };
} forEach (ASE_STATE get "activeResponses");
_avail
