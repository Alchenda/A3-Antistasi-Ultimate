#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_heatAdd
    Applies one incident to regional HEAT and to the HQ search (DESIGN.md 4.3, 5.5).
    Called by A3U_ASE_fnc_reportIncident before the response is planned, so a burst of incidents
    raises the tier the planner sees. No-op unless A3U_ASE_heat is on.

      heat += heatBase(type) * sev * A3U_ASE_heatGain              (clamped 0..100)
      HQ search of the incident's side: weight-accumulated centroid of incident positions,
        w_i = heatBase * sev / 4, radius = max(A3U_ASE_hqMinRadius, ASE_HQ_K / sqrt(weight))

    Params:  0 _record <ARRAY> incident record
    Returns: <NUMBER> the region's new heat (or -1 if HEAT is off / unknown region)
*/

params ["_record"];
_record params ["", "_type", "_pos", "_side", "_sev", "", "_regionId"];

if (!ASE_FLAG("A3U_ASE_heat")) exitWith { -1 };
private _state = ASE_STATE;
private _region = (_state get "regions") getOrDefault [_regionId, createHashMap];
if (count _region == 0) exitWith { -1 };

private _base = ((call A3U_ASE_fnc_incidentTypes) getOrDefault [_type, [0, 0, false]]) select 1;
private _gain = missionNamespace getVariable ["A3U_ASE_heatGain", 1];
private _heat = (((_region get "heat") + _base * _sev * _gain) max 0) min 100;
_region set ["heat", _heat];

private _newTier = [_heat, _region getOrDefault ["tier", 0]] call A3U_ASE_fnc_heatTierOf;
[_regionId, _newTier, _side] call A3U_ASE_fnc_heatSetTier;

// HQ search narrowing
private _w = _base * _sev / 4;
if (_w > 0) then {
    private _key = ["occ", "inv"] select (_side == Invaders);
    ((_state get "hqSearch") get _key) params ["_centre", "_radius", "_weight"];
    private _newW = _weight + _w;
    private _newC = if (_weight <= 0) then { +_pos } else {
        ((_centre vectorMultiply _weight) vectorAdd (_pos vectorMultiply _w)) vectorMultiply (1 / _newW)
    };
    private _minR = missionNamespace getVariable ["A3U_ASE_hqMinRadius", 500];
    (_state get "hqSearch") set [_key, [[_newC select 0, _newC select 1], (ASE_HQ_K / sqrt _newW) max _minR, _newW]];
};
_heat
