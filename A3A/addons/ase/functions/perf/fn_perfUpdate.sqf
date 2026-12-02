#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_perfUpdate
    Server, every FPS sample. Effective FPS = min(server EMA, worst headless-client EMA reported in
    the last 60 s). The tier (A3U_ASE_fnc_perfTierOf) must have held for ASE_PERF_DWELL (60 s)
    before it changes. A change is logged, raises ASE_EVENT_PERF [old, new, fps] and publishes the
    patrol multiplier A3U_ASE_patrolMul (FULL 1, REDUCED 0.6, DYNAMIC 0.3), read on every machine
    by A3U_ASE_fnc_patrolScale (D-61).

    Params: 0 _serverFps <NUMBER> (default A3U_ASE_fpsEMA; the self-test passes values)
*/

params [["_serverFps", missionNamespace getVariable ["A3U_ASE_fpsEMA", 60]]];
if (!ASE_READY) exitWith {};
private _fps = ASE_STATE get "fps";
_fps params ["", "_hcs", "_tier", "_since"];
_fps set [0, _serverFps];

private _now = serverTime;
private _eff = _serverFps;
{
    _y params ["_ema", "_t"];
    if (_now - _t <= 60) then { _eff = _eff min _ema } else { _hcs deleteAt _x };
} forEach +_hcs;
_fps set [4, _eff];

private _new = [_eff, _tier] call A3U_ASE_fnc_perfTierOf;
if (_new == _tier || { _now - _since < ASE_PERF_DWELL }) exitWith {};
_fps set [2, _new];
_fps set [3, _now];
private _names = ["FULL", "REDUCED", "DYNAMIC"];
private _shown = _eff toFixed 1;
Info_3("ASE perf: tier %1 -> %2 (effective fps %3)",_names select _tier,_names select _new,_shown);
[ASE_EVENT_PERF, [_tier, _new, _eff]] call A3U_ASE_fnc_raise;
call A3U_ASE_fnc_perfPublish;
