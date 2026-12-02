#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_regionOf
    Returns the region id for a marker, position or object ("" if ASE has no regions).
    Server only (reads the server-local state).

    Params:
      0 _where   <STRING marker | ARRAY position | OBJECT>
      1 _anchors <HASHMAP id -> pos> optional; defaults to the live state's anchors.
                 (passed explicitly by A3U_ASE_fnc_regionBuild while the state is being built)

    Markers created after init (generated roadblocks, rebel posts) are resolved by
    nearest-anchor on first lookup and cached in markerRegion.
*/

params ["_where", ["_anchors", createHashMap, [createHashMap]]];

private _state = ASE_STATE;
private _markerRegion = _state getOrDefault ["markerRegion", createHashMap];

// (exitWith must sit at function scope: inside an if-block it would only leave the block)
if (_where isEqualType "" && { _where in _markerRegion }) exitWith { _markerRegion get _where };

if (count _anchors == 0) then { _anchors = _state getOrDefault ["anchors", createHashMap] };
if (count _anchors == 0) exitWith { "" };

private _pos = switch (true) do {
    case (_where isEqualType ""): { markerPos _where };
    case (_where isEqualType objNull): { getPosATL _where };
    default { _where };
};

private _best = "";
private _bestDist = 1e12;
{
    private _d = _pos distance2D _y;
    if (_d < _bestDist) then { _bestDist = _d; _best = _x };
} forEach _anchors;

// Cache late-created markers (only when working on the live state).
if (_where isEqualType "" && { ASE_READY } && { _where in allMapMarkers }) then {
    _markerRegion set [_where, _best];
};

_best
