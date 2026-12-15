/*
Author: Antistasi Ultimate
    Tells the players aboard a friendly aircraft that an enemy fighter is hunting them, and where it is
    relative to them: compass bearing (to the nearest 10 degrees) and range (to the nearest half
    kilometre). Called by the fighter's support routine when it commits and again while it presses.

    Tunable: A3U_airThreatCall_enabled (fn_initVarUltimate.sqf).

Arguments:
    0: <OBJECT> The hunted aircraft
    1: <OBJECT> The enemy fighter

Return Value:
    <NIL>

Scope: Server
Environment: Any
Public: No

Example:
    [_targetObj, _plane] call A3A_fnc_airThreatCall;
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params [["_target", objNull, [objNull]], ["_plane", objNull, [objNull]]];

if !(missionNamespace getVariable ["A3U_airThreatCall_enabled", true]) exitWith {};
if (!alive _target || { !alive _plane } || { !(_target isKindOf "Air") }) exitWith {};

private _players = (crew _target) select { isPlayer _x };
if (_players isEqualTo []) exitWith {};

private _bearing = (round ((_target getDir _plane) / 10)) * 10;
if (_bearing == 0) then { _bearing = 360 };
private _km = (round ((_target distance _plane) / 500)) / 2;

["BANDIT", _bearing, _km] remoteExecCall ["A3A_fnc_airThreatHUD", _players];
