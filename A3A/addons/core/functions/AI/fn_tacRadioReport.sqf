#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    The sending half of the radio net: a group in contact tells the friendly groups it can reach
    what it believes it is facing.

    How far the report carries depends on what the group carries:
        nobody has a radio     shouting distance only        (A3U_radio_rangeShout)
        personal radios        the squad net                 (A3U_radio_rangePersonal)
        a manpack / radioman   the long net                  (A3U_radio_rangeBackpack)
    The long net is relayed by a living radio tower on ground the side still holds
    (A3U_radio_towerMul within A3U_radio_towerRange), so knocking the towers down, or taking the
    ground they stand on, cuts the enemy's long-range coordination in that area. High ground
    carries further (A3U_radio_heightBonus).

    Sending takes time and the operator has to live through it: kill the man on the radio while he
    is talking and the report is never sent.

    What is shared is deliberately weak: only ground targets (never aircraft, see the air fairness
    notes in docs/ARCHITECTURE.md), only targets the sender itself knows well enough, and the
    receiver gets a fraction of the sender's knowledge capped at A3U_radio_shareMax. A report puts
    friends on alert and points them the right way; it does not hand them a firing solution.

    The nearest A3U_radio_reinforceMax receivers are additionally asked to respond; whether they
    do is their own decision (A3A_fnc_tacRadioReceive).

Arguments:
    0: <GROUP>   reporting group (local)
    1: <HASHMAP> (optional) situation from A3A_fnc_tacAssess; built here if not given

Return Value:
    <BOOL> a transmission was started

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: [_group, _sit] call A3A_fnc_tacRadioReport;
*/

params ["_group", ["_sit", createHashMap]];

if !(missionNamespace getVariable ["A3U_tacticalAI_radio", true]) exitWith {false};
if (isNull _group || {!local _group}) exitWith {false};
if (time < (_group getVariable ["A3A_tacRadioNext", 0])) exitWith {false};

private _interval = missionNamespace getVariable ["A3U_radio_interval", 25];
_group setVariable ["A3A_tacRadioNext", time + _interval + random 5];

if (count _sit == 0) then {_sit = [_group] call A3A_fnc_tacAssess};
if ((_sit get "enemyCount") == 0 && {!(_sit get "unknown")}) exitWith {false};

// --- Who is on the radio, and on which net --------------------------------------------------
private _men = (units _group) select {[_x] call A3A_fnc_canFight};
if (_men isEqualTo []) exitWith {false};

private _radiomen = if (isNil "A3A_faction_all") then {[]} else {A3A_faction_all getOrDefault ["Radiomen", []]};
private _radioPacks = missionNamespace getVariable ["allBackpacksRadio", []];
private _sender = objNull;
private _net = 0;
{
    if ((backpack _x) in _radioPacks || {(_x getVariable ["unitType", ""]) in _radiomen}) exitWith {_sender = _x; _net = 2};
    if (_net < 1 && {(_x getSlotItemName 611) isNotEqualTo ""}) then {_sender = _x; _net = 1};
} forEach _men;
if (isNull _sender) then {_sender = leader _group};
if !([_sender] call A3A_fnc_canFight) then {_sender = _men select 0};

private _spos = getPosATL _sender;
private _side = side _group;
private _range = [
    missionNamespace getVariable ["A3U_radio_rangeShout", 80],
    missionNamespace getVariable ["A3U_radio_rangePersonal", 600],
    missionNamespace getVariable ["A3U_radio_rangeBackpack", 2000]
] select _net;

if (_net > 0) then {
    // high ground carries further
    private _bonus = missionNamespace getVariable ["A3U_radio_heightBonus", 0.1];
    _range = _range * (1 + ((_bonus * (((getPosASL _sender) select 2) max 0) / 100) min 0.5));
};
if (_net == 2 && {!isNil "antennas"} && {!isNil "sidesX"} && {!isNil "markersX"}) then {
    // relay through a living tower standing on ground this side still holds
    private _towerRange = missionNamespace getVariable ["A3U_radio_towerRange", 2500];
    private _relay = (antennas inAreaArray [_spos, _towerRange, _towerRange]) findIf {
        alive _x && {(sidesX getVariable [[markersX, _x] call BIS_fnc_nearestPosition, sideUnknown]) isEqualTo _side}
    };
    if (_relay != -1) then {_range = _range * (missionNamespace getVariable ["A3U_radio_towerMul", 1.5])};
};

// --- What is reported ------------------------------------------------------------------------
private _minKnow = missionNamespace getVariable ["A3U_radio_minKnowledge", 1];
private _shareMul = missionNamespace getVariable ["A3U_radio_shareMul", 0.6];
private _shareMax = missionNamespace getVariable ["A3U_radio_shareMax", 1.5];
private _maxTargets = missionNamespace getVariable ["A3U_radio_maxTargets", 6];
private _reports = [];
{
    if (count _reports >= _maxTargets) exitWith {};
    if ((_x select 2) isEqualTo "AIR") then {continue};
    private _obj = _x select 3;
    private _know = _group knowsAbout _obj;
    if (_know < _minKnow) then {continue};
    _reports pushBack [_obj, (_know * _shareMul) min _shareMax];
} forEach (_sit get "enemies");

private _payload = [
    _group,
    _spos,
    _reports,
    _sit get "enemyCount",
    !isNull (_sit get "armor"),
    +(_sit get "threatPos")
];

// --- Transmit ----------------------------------------------------------------------------------
[_group, _sender, _range, _net, _payload] spawn {
    params ["_group", "_sender", "_range", "_net", "_payload"];

    // an audible cue for anyone close enough to hear the operator
    if (_net > 0 && {!isNil "radioSoundsIn"} && {random 1 < 0.5}) then {
        playSound3D [selectRandom radioSoundsIn, _sender, false, getPosASL _sender, 3, 1, 30];
    };

    sleep ([1, missionNamespace getVariable ["A3U_radio_delay", 6]] select (_net > 0));
    if !([_sender] call A3A_fnc_canFight) exitWith {};        // the operator went down mid-call: nothing was sent
    if (isNull _group) exitWith {};

    private _side = side _group;
    private _spos = getPosATL _sender;
    private _receivers = [];
    {
        if (_x isNotEqualTo _group && {(side _x) isEqualTo _side}) then {
            private _leader = leader _x;
            if (alive _leader) then {
                private _d = _leader distance2D _spos;
                if (_d <= _range) then {_receivers pushBack [_d, count _receivers, _x]};
            };
        };
    } forEach allGroups;
    if (_receivers isEqualTo []) exitWith {};
    _receivers sort true;

    private _askToRespond = [0, missionNamespace getVariable ["A3U_radio_reinforceMax", 2]] select (missionNamespace getVariable ["A3U_radio_reinforce", true]);
    private _asked = 0;
    {
        private _receiver = _x select 2;
        // Only roaming patrols respond, so garrisons are not counted against the limit. For a group
        // on another machine its orders are not readable from here: it is asked and decides itself.
        private _respond = false;
        if (_asked < _askToRespond) then {
            private _orders = _receiver getVariable ["PATCOM_Patrol_Params", []];
            if (!local _receiver || {_orders isNotEqualTo [] && {(_orders select 0) isEqualTo "Patrol_Area"}}) then {
                _respond = true;
                _asked = _asked + 1;
            };
        };
        private _args = [_receiver, _payload, _respond];
        if (local _receiver) then {
            _args call A3A_fnc_tacRadioReceive;
        } else {
            _args remoteExec ["A3A_fnc_tacRadioReceive", leader _receiver];
        };
    } forEach _receivers;
};

true
