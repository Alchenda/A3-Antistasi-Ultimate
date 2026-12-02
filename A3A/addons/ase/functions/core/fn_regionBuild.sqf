#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_regionBuild
    Divides the map into regional commands. Server only; called from A3U_ASE_fnc_init after
    A3A_fnc_initZones, so markersX / citiesX / milAdministrationsX are final.

    1. Per-map override (A3U_ASE_useMapRegions): ase_regions[] in the mapInfo class
       (mission description.ext wins over the addon mapInfo.hpp, via A3A_fnc_getMapInfo):
           ase_regions[] = { {"North", {"airport", "outpost_3", ...}}, {"South", {...}} };
       Region centre = mean position of its listed markers that exist. Listed markers are
       assigned to that region; everything else falls back to nearest-centre.
    2. Default: every airport and military base is a region anchor (region id = marker name).
       If there are fewer than A3U_ASE_minRegions, the outposts farthest from existing anchors
       are added greedily.

    Boundaries are fixed for the campaign: capturing an anchor does not move them.

    Returns: [regions <HASHMAP id -> region>, markerRegion <HASHMAP marker -> id>, anchors <HASHMAP id -> pos>]
*/

if (!isServer) exitWith { Error("Server-only function miscalled"); [createHashMap, createHashMap, createHashMap] };

private _regions = createHashMap;
private _markerRegion = createHashMap;
private _anchors = createHashMap;

// Everything that can own an incident. Synd_HQ is excluded: it moves with the rebel HQ.
private _allMarkers = (markersX + (missionNamespace getVariable ["milAdministrationsX", []])) - ["Synd_HQ"];
_allMarkers = _allMarkers arrayIntersect _allMarkers;   // dedupe (citiesX is appended to markersX)

// ---------------------------------------------------------------- 1. per-map override
private _usedOverride = false;
if (missionNamespace getVariable ["A3U_ASE_useMapRegions", true]) then {
    private _mapInfo = call A3A_fnc_getMapInfo;
    private _cfg = _mapInfo >> "ase_regions";
    if (isArray _cfg) then {
        {
            if !(_x isEqualTypeParams ["", []]) then {
                Warning_1("ase_regions entry %1 is malformed - skipped",_x);
                continue;
            };
            _x params ["_name", "_list"];
            private _valid = _list select { _x in _allMarkers };
            if (_valid isEqualTo []) then {
                Warning_1("ase_regions entry %1 lists no existing markers - skipped",_name);
                continue;
            };
            private _sum = [0, 0];
            { private _p = markerPos _x; _sum = [(_sum#0) + (_p#0), (_sum#1) + (_p#1)] } forEach _valid;
            private _centre = [(_sum#0) / count _valid, (_sum#1) / count _valid, 0];
            _anchors set [_name, _centre];
            { _markerRegion set [_x, _name] } forEach _valid;
        } forEach getArray _cfg;
        _usedOverride = count _anchors > 0;
    };
};

// ---------------------------------------------------------------- 2. derived anchors
if (!_usedOverride) then {
    { _anchors set [_x, markerPos _x] } forEach ((airportsX + milbases) select { _x in _allMarkers });

    private _minRegions = round (missionNamespace getVariable ["A3U_ASE_minRegions", 2]);
    private _pool = (outposts + seaports) select { _x in _allMarkers };
    while { count _anchors < _minRegions && { _pool isNotEqualTo [] } } do {
        // Farthest-point: the candidate whose nearest existing anchor is farthest away.
        private _best = "";
        private _bestDist = -1;
        {
            private _p = markerPos _x;
            private _d = 1e9;
            { _d = _d min (_p distance2D _y) } forEach _anchors;
            if (count _anchors == 0) then { _d = 0 };
            if (_d > _bestDist) then { _bestDist = _d; _best = _x };
        } forEach _pool;
        _anchors set [_best, markerPos _best];
        _pool deleteAt (_pool find _best);
    };

    // Degenerate map with no bases at all: one region at the map centre.
    if (count _anchors == 0) then {
        private _half = worldSize / 2;
        _anchors set ["ase_region_world", [_half, _half, 0]];
    };
};

// ---------------------------------------------------------------- assign every marker
private _anchorList = keys _anchors;
{
    if !(_x in _markerRegion) then {
        _markerRegion set [_x, [markerPos _x, _anchors] call A3U_ASE_fnc_regionOf];
    };
} forEach _allMarkers;

// ---------------------------------------------------------------- region records
{
    private _region = [_x, _anchors get _x] call A3U_ASE_fnc_regionDefaults;
    _regions set [_x, _region];
} forEach _anchorList;

{
    if (_y in _regions) then { ((_regions get _y) get "markers") pushBack _x };
} forEach _markerRegion;

Info_3("ASE regions built: %1 regions over %2 markers (override: %3)",count _regions,count _markerRegion,_usedOverride);
{
    ASE_LOG_3("ASE region %1: %2 markers at %3",_x,count (_y get "markers"),_y get "pos");
} forEach _regions;

[_regions, _markerRegion, _anchors]
