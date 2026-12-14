#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Entry point of the tactical brain (docs/TACTICAL_BRAIN.md). Decides whether a group may be
    handed to A3A_fnc_tacBrain and starts it. Called from many hot paths (PATCOM tick, FiredNear,
    Hit, kill reaction, radio net), so the rejection path is a handful of variable reads.

    A group is eligible when it is a PATCOM patrol/garrison/attack group, local to this machine,
    has no players in it, is not already run by A3A_fnc_attackDrillAI (single-controller rule)
    and its leader is on foot or in a land vehicle. Original work; nothing ported.

Arguments:
    0: <GROUP>  the group that noticed something
    1: <STRING> cause: "contact", "fire", "hit", "explosion", "kill" or "reinforce"
    2: <OBJECT|ARRAY> source: the shooter/killer if known, or the reported position for "reinforce"

Return Value:
    <BOOL> true if the brain owns the group (already running or just started)

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, "fire", _firer] call A3A_fnc_tacWake;
*/

params ["_group", ["_cause", "contact"], ["_source", objNull]];

if (isNull _group) exitWith {false};

// Somebody is shooting at us: remember roughly where from. Only a bearing with an error is kept,
// never the shooter's position, so a group fired on by an unseen enemy takes cover from the right
// general direction without learning where he is.
if (_source isEqualType objNull && {!isNull _source} && {_cause in ["fire", "hit", "kill"]}) then {
    private _err = missionNamespace getVariable ["A3U_brain_hintError", 25];
    _group setVariable ["A3A_tacHint", [((leader _group) getDir _source) + (random (2 * _err)) - _err, time]];
};

if (_group getVariable ["A3A_tacBrainActive", false]) exitWith {true};
if !(missionNamespace getVariable ["A3U_tacticalAI_brain", true]) exitWith {false};
if (!local _group) exitWith {false};

// Throttle the (slightly) more expensive eligibility checks below.
if (time < (_group getVariable ["A3A_tacWakeCd", 0])) exitWith {false};
_group setVariable ["A3A_tacWakeCd", time + 5];

if !(_group getVariable ["PATCOM_Controlled", false]) exitWith {false};
if !(isNil {_group getVariable "A3A_AIScriptHandle"}) exitWith {false};      // attackDrillAI owns it

private _side = side _group;
if (_side isEqualTo civilian) exitWith {false};
if (_side isEqualTo teamPlayer && {!(missionNamespace getVariable ["A3U_brain_rebelGarrisons", true])}) exitWith {false};

private _params = _group getVariable ["PATCOM_Patrol_Params", []];
if (_params isEqualTo []) exitWith {false};
if !((_params select 0) in ["Patrol_Area", "Patrol_Defend", "Patrol_Attack"]) exitWith {false};

private _units = units _group;
if (_units findIf {isPlayer _x} != -1) exitWith {false};

private _leader = leader _group;
if (!alive _leader) exitWith {false};

// Aircraft, boats and static-weapon teams stay with PATCOM.
private _veh = objectParent _leader;
if (!isNull _veh && {!(_veh isKindOf "LandVehicle") || {_veh isKindOf "StaticWeapon"}}) exitWith {false};

// Per-machine cap. The list is only pruned when it looks full.
private _brains = missionNamespace getVariable ["A3A_tacBrains", []];
private _cap = missionNamespace getVariable ["A3U_brain_maxActive", 24];
if (count _brains >= _cap) then {
    _brains = _brains select {!isNull _x && {_x getVariable ["A3A_tacBrainActive", false]}};
    A3A_tacBrains = _brains;
};
if (count _brains >= _cap) exitWith {false};

_brains pushBackUnique _group;
A3A_tacBrains = _brains;
_group setVariable ["A3A_tacBrainActive", true];
[_group, _cause, _source] spawn A3A_fnc_tacBrain;

true
