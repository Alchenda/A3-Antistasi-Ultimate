#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_budgetWeights
    Infrastructure weight each enemy side holds per region (DESIGN.md 4.4). The weights reuse
    upstream fn_tierCheck: airport 8, military base 6, seaport 4, outpost / resource / factory 2.
    Towns and roadblocks carry no weight.

    Returns: [perRegion <HASHMAP id -> [wOcc, wInv]>, totals <ARRAY [wOcc, wInv]>]
*/

private _fnc_weight = {
    if (_this in airportsX) exitWith { 8 };
    if (_this in milbases) exitWith { 6 };
    if (_this in seaports) exitWith { 4 };
    if (_this in outposts || { _this in resourcesX } || { _this in factories }) exitWith { 2 };
    0
};

private _perRegion = createHashMap;
private _wOccTotal = 0;
private _wInvTotal = 0;
{
    private _wOcc = 0;
    private _wInv = 0;
    {
        private _owner = sidesX getVariable [_x, sideUnknown];
        if (_owner == Occupants || { _owner == Invaders }) then {
            private _w = _x call _fnc_weight;
            if (_owner == Occupants) then { _wOcc = _wOcc + _w } else { _wInv = _wInv + _w };
        };
    } forEach (_y get "markers");
    _perRegion set [_x, [_wOcc, _wInv]];
    _wOccTotal = _wOccTotal + _wOcc;
    _wInvTotal = _wInvTotal + _wInv;
} forEach (ASE_STATE get "regions");

[_perRegion, [_wOccTotal, _wInvTotal]]
