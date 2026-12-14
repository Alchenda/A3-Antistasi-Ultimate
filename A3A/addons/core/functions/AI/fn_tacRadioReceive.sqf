#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    The receiving half of the radio net (see A3A_fnc_tacRadioReport). Runs where the receiving
    group is local. Three effects, in rising order of consequence:

      1 knowledge: the reported targets are revealed to the group at the (weak, capped) level the
        sender passed on. Never lowers what the group already knows.
      2 alert: a group that was strolling about goes to AWARE. PATCOM puts it back on its next
        tick if nothing comes of it.
      3 response: if the sender asked this group to respond AND it is a roaming patrol (garrisons
        stay on their ground; A3A_fnc_garrisonMutualSupport handles garrison-to-garrison help),
        not already fighting, close enough and off cooldown, it rolls A3U_radio_reinforceChance
        (elite units are keener) and, if it passes, heads for the reported position under the
        tactical brain (tactic REINFORCE).

Arguments:
    0: <GROUP> receiving group
    1: <ARRAY> payload: [senderGroup, senderPos, [[target, knowledge], ...], enemyCount, armour, believedThreatPos]
    2: <BOOL>  the sender asks this group to respond

Return Value:
    <NIL>

Scope: Server/HC (where the receiving group is local); remoteExec'd by the sender
Environment: Any
Public: No

Example: [_receiver, _payload, true] remoteExec ["A3A_fnc_tacRadioReceive", leader _receiver];
*/

params ["_group", "_payload", ["_respond", false]];

if !(missionNamespace getVariable ["A3U_tacticalAI_radio", true]) exitWith {};
if (isNull _group || {!local _group}) exitWith {};

private _leader = leader _group;
if !([_leader] call A3A_fnc_canFight) exitWith {};
if ((units _group) findIf {isPlayer _x} != -1) exitWith {};

_payload params ["_from", "_fromPos", "_reports", "_count", "_armor", "_threatPos"];

// 1 --- knowledge ---------------------------------------------------------------------------------
{
    _x params ["_target", "_know"];
    if (!isNull _target && {alive _target} && {(_group knowsAbout _target) < _know}) then {
        _group reveal [_target, _know];
    };
} forEach _reports;

_group setVariable ["A3A_tacReport", [_threatPos, time, _count, _armor]];

// Already fighting: the brain picks the new knowledge up on its next assessment.
if (_group getVariable ["A3A_tacBrainActive", false]) exitWith {};

// 2 --- alert -------------------------------------------------------------------------------------
if ((behaviour _leader) in ["SAFE", "CARELESS"]) then {
    _group setBehaviour "AWARE";
};

// 3 --- response ----------------------------------------------------------------------------------
if (!_respond) exitWith {};
if !(missionNamespace getVariable ["A3U_radio_reinforce", true]) exitWith {};
if !(missionNamespace getVariable ["A3U_tacticalAI_brain", true]) exitWith {};
if (time < (_group getVariable ["A3A_tacReinforceCd", 0])) exitWith {};

private _params = _group getVariable ["PATCOM_Patrol_Params", []];
if (_params isEqualTo [] || {(_params select 0) isNotEqualTo "Patrol_Area"}) exitWith {};
if ((_leader distance2D _threatPos) > (missionNamespace getVariable ["A3U_radio_reinforceRange", 700])) exitWith {};
if ((_leader distance2D _threatPos) < (missionNamespace getVariable ["A3U_radio_reinforceStandoff", 150])) exitWith {};

// Do not walk a rifle squad onto reported armour.
if (_armor && {isNull objectParent _leader}) exitWith {};

private _chance = missionNamespace getVariable ["A3U_radio_reinforceChance", 0.35];
if ((_leader getVariable ["unitPrefix", ""]) in ["SF", "elite"]) then {_chance = _chance * 1.5};
if ((_leader getVariable ["unitPrefix", ""]) in ["militia", "police"]) then {_chance = _chance * 0.6};

_group setVariable ["A3A_tacReinforceCd", time + (missionNamespace getVariable ["A3U_radio_reinforceCooldown", 240])];
if (random 1 > _chance) exitWith {};

// The position passed on is what the sender believed, plus the error of saying it over a radio.
private _err = missionNamespace getVariable ["A3U_radio_reinforceError", 60];
private _p = _threatPos getPos [random _err, random 360];
private _dest = [_p select 0, _p select 1, 0];
if (surfaceIsWater _dest) exitWith {};

_group setVariable ["A3A_tacReinforce", [_dest, time + (missionNamespace getVariable ["A3U_radio_reinforceTimeout", 240])]];
[_group, "reinforce", _dest] call A3A_fnc_tacWake;

nil
