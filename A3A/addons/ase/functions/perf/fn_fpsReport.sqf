#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_fpsReport
    Server: a headless client's FPS EMA (A3U_ASE_fnc_fpsSample), kept per client owner id with
    its arrival time. Reports older than 60 s are ignored by A3U_ASE_fnc_perfUpdate.

    Params: 0 _ema <NUMBER>  1 _owner <NUMBER> (default remoteExecutedOwner; the self-test passes one)
*/

params [["_ema", 50, [0]], ["_owner", remoteExecutedOwner, [0]]];
if (!isServer || { !ASE_READY }) exitWith {};
private _fps = ASE_STATE get "fps";
(_fps select 1) set [_owner, [_ema, serverTime]];
