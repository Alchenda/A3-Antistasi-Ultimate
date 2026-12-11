#include "..\defines.inc"
FIX_LINE_NUMBERS()
/*
Author: Antistasi Ultimate
    Applies contacts reported by a watchpost (SCRT_fnc_outpost_watchpostSpotting) to a friendly
    garrison group. Must run where the group is local; reveal never lowers existing knowledge.

Arguments:
    0: <GROUP> Receiving garrison group
    1: <ARRAY> Intel entries [<OBJECT> target, <NUMBER> knowledge 0..4]

Return Value:
    <NIL>

Scope: Local to the group
Environment: Any
Public: No

Example:
    [_grp, [[_enemy, 2]]] remoteExec ["SCRT_fnc_outpost_watchpostReceiveIntel", leader _grp];
*/

params [["_group", grpNull, [grpNull]], ["_intel", [], [[]]]];

if (isNull _group || {!local _group}) exitWith {};

{
    _x params [["_tgt", objNull, [objNull]], ["_k", 0, [0]]];
    if (alive _tgt) then { _group reveal [_tgt, _k] };
} forEach _intel;

nil;
