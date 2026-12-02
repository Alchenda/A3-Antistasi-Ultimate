#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_ambushCheck
    Ambush heuristic (DESIGN.md 5.4). Called for every enemy loss that is NOT a garrison unit
    (patrols, convoys, QRFs in transit). Raises one AMBUSH incident when ALL hold:
      1. within A3U_ASE_ambushWindow seconds there are >= A3U_ASE_ambushMinLosses infantry losses,
         or >= 2 vehicle losses, of this side within 200 m of this loss;
      2. (the cluster only contains transit losses - guaranteed by the caller);
      3. no incident of this side within 300 m in the A3U_ASE_ambushQuiet seconds before the
         cluster's first loss (the attack came without prior contact).
    Debounced per 300 m grid cell and side for 5 minutes.

    Params:  0 _pos <POS>  1 _side <SIDE>  2 _isVeh <BOOL>
    Returns: <BOOL> true if an AMBUSH incident was raised
*/

params ["_pos", "_side", "_isVeh"];

if (!ASE_READY) exitWith { false };
private _state = ASE_STATE;
private _now = serverTime;
private _window = missionNamespace getVariable ["A3U_ASE_ambushWindow", 60];
private _minInf = missionNamespace getVariable ["A3U_ASE_ambushMinLosses", 3];
private _quiet = missionNamespace getVariable ["A3U_ASE_ambushQuiet", 180];
private _pos2D = [_pos select 0, _pos select 1];

private _log = _state get "ambushLog";
_log pushBack [_now, _pos2D, _side, _isVeh];
if (count _log > ASE_AMBUSHLOG_CAP) then { _log deleteAt 0 };

// 1. the cluster
private _cluster = _log select { (_x select 0) >= _now - _window && { (_x select 2) == _side } && { (_x select 1) distance2D _pos2D <= 200 } };
private _vehLosses = { _x select 3 } count _cluster;
private _infLosses = count _cluster - _vehLosses;
if (_infLosses < _minInf && { _vehLosses < 2 }) exitWith { false };

// debounce
private _cellKey = format ["%1_%2_%3", floor ((_pos2D select 0) / 300), floor ((_pos2D select 1) / 300), _side];
private _cells = _state get "ambushCells";
if (_now < (_cells getOrDefault [_cellKey, -1e9]) + 300) exitWith { false };

// 3. no prior contact before the first loss of the cluster
private _firstT = selectMin (_cluster apply { _x select 0 });
private _prior = (_state get "incidents") findIf {
    _x params ["_it", "", "_ipos", "_iside"];
    _iside == _side && { _it < _firstT } && { _it >= _firstT - _quiet } && { _ipos distance2D _pos2D <= 300 }
};
if (_prior != -1) exitWith {
    _cells set [_cellKey, _now];        // the fight was already on here: don't re-test every kill
    ASE_LOG_1("ASE ambush check: cluster at %1 had prior contact - not an ambush",_pos2D);
    false
};

_cells set [_cellKey, _now];
private _centre = [0, 0];
{ _centre = _centre vectorAdd (_x select 1) } forEach _cluster;
_centre = _centre vectorMultiply (1 / count _cluster);
private _sev = ((_infLosses + 3 * _vehLosses) / 6) min 2;
["AMBUSH", _centre, _side, _sev, "ambush"] call A3U_ASE_fnc_reportIncident;
true
