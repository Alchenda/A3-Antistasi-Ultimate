#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_baseAssaultCheck
    Called for every garrison loss (unit with markerX that died inside its marker). Raises one
    BASE_ASSAULT incident when a military site (airport, milbase, outpost, seaport, factory,
    resource) held by that side loses >= 3 garrison units within 120 s. At most once per
    marker per 10 minutes. Towns are policing business, not base assaults.

    Params:  0 _marker <STRING>  1 _side <SIDE>
    Returns: <BOOL> true if a BASE_ASSAULT incident was raised
*/

params ["_marker", "_side"];

if (!ASE_READY) exitWith { false };
if !(_marker in (airportsX + milbases + outposts + seaports + factories + resourcesX)) exitWith { false };
if (sidesX getVariable [_marker, sideUnknown] != _side) exitWith { false };

private _now = serverTime;
private _hits = ASE_STATE get "baseHits";
private _entry = _hits getOrDefault [_marker, [[], -1e9], true];       // [kill times, last raised]
private _times = ((_entry select 0) select { _x > _now - 120 }) + [_now];
_entry set [0, _times];

if (count _times < 3 || { _now < (_entry select 1) + 600 }) exitWith { false };
_entry set [1, _now];

private _sev = (count _times / 4) min 1.5;
["BASE_ASSAULT", markerPos _marker, _side, _sev, "baseAssault"] call A3U_ASE_fnc_reportIncident;
true
