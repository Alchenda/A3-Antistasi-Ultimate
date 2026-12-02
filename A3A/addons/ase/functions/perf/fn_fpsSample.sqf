#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_fpsSample
    Self-rescheduling FPS sampler (DESIGN.md 5.8), every ASE_FPS_PERIOD (5 s), on the server and on
    every headless client. Keeps an EMA of diag_fps (alpha 0.2) in A3U_ASE_fpsEMA.
      - Headless client: every third sample (15 s) reports its EMA to the server (A3U_ASE_fnc_fpsReport).
      - Server: re-evaluates the performance tier (A3U_ASE_fnc_perfUpdate).
    Idle (but still rescheduling) while ASE or its perfPatrols flag is off.
*/

[{ call A3U_ASE_fnc_fpsSample }, [], ASE_FPS_PERIOD] call CBA_fnc_waitAndExecute;
if (!ASE_FLAG("A3U_ASE_perfPatrols")) exitWith {};

private _ema = missionNamespace getVariable ["A3U_ASE_fpsEMA", -1];
private _sample = missionNamespace getVariable ["A3U_ASE_fpsForce", diag_fps];     // debug: force an FPS value
A3U_ASE_fpsEMA = [_ema + 0.2 * (_sample - _ema), _sample] select (_ema < 0);

if (isServer) then {
    call A3U_ASE_fnc_perfUpdate;
} else {
    A3U_ASE_fpsCount = (missionNamespace getVariable ["A3U_ASE_fpsCount", 0]) + 1;
    if (A3U_ASE_fpsCount % 3 == 0) then { [A3U_ASE_fpsEMA] remoteExecCall ["A3U_ASE_fnc_fpsReport", 2] };
};
