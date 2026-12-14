#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Finds one man a position that is actually covered from where the group BELIEVES the enemy is.
    Unlike A3A_fnc_coverage (nearest big object), every candidate is tested with a ray from the
    believed enemy position, so "cover" means a round would be stopped, not just that something is
    nearby. Three kinds of candidate are scored together:

      - building positions (optional): in "FIRE" mode ones with an opening toward the threat are
        preferred (a firing position); in "HIDE" mode ones with a wall in the way are;
      - hard objects (rocks, walls, trunks, bunkers, ruins): the spot directly behind them;
      - folds in the ground: spots on the far side of the search area that the terrain masks.

    Positions already claimed by squad-mates this cycle (group var A3A_tacCoverTaken) are skipped
    and the returned one is added to that list.

Arguments:
    0: <OBJECT> unit looking for cover
    1: <ARRAY>  believed threat position (AGL)
    2: <NUMBER> search radius (m)
    3: <ARRAY>  search centre (AGL); [] = the unit's own position
    4: <BOOL>   consider building positions
    5: <STRING> "FIRE" (cover to fight from) or "HIDE" (cover to disappear behind)

Return Value:
    <ARRAY> position AGL, or [] if nothing usable was found

Scope: Server/HC (where the unit is local)
Environment: Any
Public: No

Example: private _pos = [_unit, _threatPos, 35, [], true] call A3A_fnc_tacFindCover;
*/

params ["_unit", "_threat", ["_radius", 35], ["_center", []], ["_useBuildings", false], ["_mode", "FIRE"]];

if (_center isEqualTo []) then {_center = getPosATL _unit};
private _group = group _unit;
private _taken = _group getVariable ["A3A_tacCoverTaken", []];
private _threatEye = AGLToASL [_threat select 0, _threat select 1, 1.5];
private _upos = getPosATL _unit;
private _hide = _mode isEqualTo "HIDE";
private _threatDist = _upos distance2D _threat;
// Cover that means running toward the enemy is worth less than cover level with or behind the man,
// and a man looking for cover around HIMSELF (not around a point he was sent to, as on a bound)
// does not go more than a few metres forward for it.
private _fnc_forward = {0.01 * ((_threatDist - (_this distance2D _threat)) max 0)};
private _maxForward = [1e6, 12] select ((_center distance2D _upos) < 5);

private _best = [];
private _bestScore = -1e6;

// --- Building positions -----------------------------------------------------------------------
if (_useBuildings) then {
    private _tested = 0;
    {
        if (_tested >= 18) exitWith {};
        {
            if (_tested >= 18) exitWith {};
            private _bp = _x;
            if ((_taken findIf {_x distance _bp < 2}) != -1) then {continue};
            if ((_threatDist - (_bp distance2D _threat)) > _maxForward) then {continue};
            _tested = _tested + 1;

            private _eye = (AGLToASL _bp) vectorAdd [0, 0, 1.2];
            private _hit = lineIntersectsSurfaces [_eye, _threatEye, _unit, objNull, true, 1, "FIRE", "GEOM"];
            private _open = _hit isEqualTo [] || {(((_hit select 0) select 0) distance _eye) > 4};
            private _score = 0.9 - 0.02 * (_upos distance _bp) - (_bp call _fnc_forward);
            if (_hide) then {
                if (!_open) then {_score = _score + 0.4};
            } else {
                if (_open) then {_score = _score + 0.4};
                _score = _score + 0.04 * ((_bp select 2) min 8);        // upper floors see further
            };
            if (_score > _bestScore) then {_bestScore = _score; _best = _bp};
        } forEach (_x buildingPos -1);
    } forEach (nearestObjects [_center, ["House"], _radius, true]);
};

// --- Hard cover objects -----------------------------------------------------------------------
private _objects = nearestTerrainObjects [_center, ["TREE", "ROCK", "ROCKS", "WALL", "HIDE", "BUNKER", "RUIN"], _radius, true, true];
if (count _objects > 12) then {_objects resize 12};
{
    private _opos = getPosATL _x;
    private _bb = boundingBoxReal _x;
    private _half = ((abs (((_bb select 1) select 0) - ((_bb select 0) select 0))) min (abs (((_bb select 1) select 1) - ((_bb select 0) select 1)))) / 2;
    private _behind = _opos getPos [((_half min 2.5) max 0.6) + 0.8, _threat getDir _opos];
    private _p = [_behind select 0, _behind select 1, 0];
    if (surfaceIsWater _p) then {continue};
    if ((_taken findIf {_x distance2D _p < 2}) != -1) then {continue};
    if ((_threatDist - (_p distance2D _threat)) > _maxForward) then {continue};

    // it has to stop a round coming from where we think they are
    private _chest = (AGLToASL _p) vectorAdd [0, 0, 0.8];
    private _blocked = terrainIntersectASL [_threatEye, _chest]
        || {(lineIntersectsSurfaces [_threatEye, _chest, _unit, objNull, true, 1, "FIRE", "GEOM"]) isNotEqualTo []};
    if (!_blocked) then {continue};

    private _score = 0.6 - 0.02 * (_upos distance2D _p) - (_p call _fnc_forward);
    if (_score > _bestScore) then {_bestScore = _score; _best = _p};
} forEach _objects;

// --- Folds in the ground ----------------------------------------------------------------------
private _away = _threat getDir _center;
{
    private _sample = _center getPos [_radius * 0.6, _away + _x];
    private _p = [_sample select 0, _sample select 1, 0];
    if (surfaceIsWater _p) then {continue};
    if ((_taken findIf {_x distance2D _p < 2}) != -1) then {continue};
    if !(terrainIntersectASL [_threatEye, (AGLToASL _p) vectorAdd [0, 0, 0.8]]) then {continue};

    private _score = 0.5 - 0.02 * (_upos distance2D _p);
    if (_score > _bestScore) then {_bestScore = _score; _best = _p};
} forEach [0, -35, 35, -70, 70];

if (_best isNotEqualTo []) then {
    _taken pushBack _best;
    _group setVariable ["A3A_tacCoverTaken", _taken];
};

_best
