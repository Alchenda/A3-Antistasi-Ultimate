/*
Author: Wurzel0701, Triada, jaj22, Spoffy, Barbolani
    Defines and executes the behaviour of enemy AI in case of a down or KIA in their group

Arguments:
    <OBJECT> The unit which was downed or killed.
    <GROUP> The group of the unit. May have changed since.
    <OBJECT> The unit which downed or killed the unit

Return Value:
    <NIL>

Scope: Server/HC, local to unit/group
Environment: Scheduled
Public: Yes
Dependencies:
    <ARRAY> allMachineGuns
    <HashMap> A3A_faction_all

Example:
[_unit, _group, _killer] spawn A3A_fnc_AIreactOnKill;
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

// TODO: what exactly should killer parameter be here?
params ["_unit", "_group", "_killer"];

if (_unit getVariable ["downedTimeout", 0] > time) exitWith {};         // only count each unit once, at least within timeout
_unit setVariable ["downedTimeout", time + 1200];

//If _killer is not set or the same side (collision for example), abort here
if((isNil "_killer") || {(isNull _killer) || {side (group _killer) == side _group}}) exitWith {};

// Add the unit to recent kills for reaction purposes
[side _group, getPosATL _unit, 10, _killer] remoteExec ["A3A_fnc_addRecentDamage", 2];

private _enemy = objNull;
private _activeGroupMembers = (units _group) select {_x call A3A_fnc_canFight};

//No group member left in fighting condition, no reaction possible
if(_activeGroupMembers isEqualTo []) exitWith {};

// Tactical brain (docs/TACTICAL_BRAIN.md): a man down is contact even if nobody saw the shooter.
_group setVariable ["A3A_tacLastHit", time];
[_group, "kill", _killer] call A3A_fnc_tacWake;

//Call help if possible
if(_group getVariable ["A3A_canCallSupportAt", -1] < time) then {
    if (radiomanSupport isEqualTo false) then { // use radioman
        [_group, _killer] spawn A3A_fnc_callForSupportInfantry;
    } else { // use SL
        [_group, _killer] spawn A3A_fnc_callForSupport;
    };
};

// Call for Local battery support.
// Mortars/artillery must rely on the enemy side's actual awareness of the killer (its "spotting
// network") instead of magically knowing the player's exact position. (side _group) knowsAbout
// _killer is the engine's side-wide knowledge value (0..4), fed by real line of sight/contact and
// decaying over time. A battery kilometres away with no spotter therefore cannot drop on top of
// you; a vague contact lands harassing fire in the wrong place; only a well-spotted target gets an
// accurate drop. See docs/ARCHITECTURE.md (system 1).
if (PATCOM_ARTILLERY_MANAGER) then {
    // Accuracy tunables live in fn_initVarUltimate.sqf (A3U_arty*).
    private _knowMin = missionNamespace getVariable ["A3U_artyKnowledgeMin", 0.2];
    private _knowledge = (side _group) knowsAbout _killer;
    if (_knowledge > _knowMin) then {                       // effectively blind to the killer: no fire mission
        // Aim-point error grows as knowledge drops: tightest when well spotted, widest on a vague contact.
        private _spread = linearConversion [_knowMin, (missionNamespace getVariable ["A3U_artyKnowledgeFull", 3.5]), _knowledge, (missionNamespace getVariable ["A3U_artySpreadMax", 350]), (missionNamespace getVariable ["A3U_artySpreadMin", 15]), true];
        private _targetPos = _killer getPos [_spread * (random 1), random 360];
        [_targetPos, (random (missionNamespace getVariable ["A3U_artyScatterMin", 150])) max _spread, "HE", (round (1 + tierWar / 2)), _group] call A3A_fnc_artilleryFireMission;
    };
};

if (!fleeing leader _group and random 1 < 0.5) then
{
    private _courage = leader _group skill "courage";
    private _flee = 2 - _courage - (count _activeGroupMembers / count units _group);
    // DCO-style "overrun" morale: also weigh the local force balance. A group badly outnumbered by
    // nearby enemies routs sooner; one that still holds the numbers stands and fights back. Conservative
    // nudge on the existing roll, clamped below. Tunables live in fn_initVarUltimate.sqf (A3U_overrun*,
    // toggle A3U_tacticalAI_overrun). See docs/TACTICAL_AI.md.
    if (missionNamespace getVariable ["A3U_tacticalAI_overrun", true]) then {
        private _anchor = leader _group;
        if (alive _anchor) then {
            private _enemySide = side _killer;
            private _nearEnemies = count ((_anchor nearEntities ["Man", (missionNamespace getVariable ["A3U_overrunRadius", 150])]) select {alive _x && {side _x == _enemySide}});
            private _ratio = _nearEnemies / (1 max count _activeGroupMembers);
            // even numbers: no change; heavily outnumbered: rout sooner; we dominate: hold.
            _flee = _flee + (((_ratio - 1) * (missionNamespace getVariable ["A3U_overrunRatioScale", 0.3])) max (missionNamespace getVariable ["A3U_overrunFleeMin", -0.3]) min (missionNamespace getVariable ["A3U_overrunFleeMax", 0.6]));
        };
    };
    _group allowFleeing (_flee max 0 min 1);
};

// DCO-style casualty morale: losing a man shakes the group's confidence; losing the LEADER hits harder.
// Purely additive to the existing flee logic above - we only read/write the A3A_groupConfidence state var
// (owned here where _group is local). Tunables live in fn_initVarUltimate.sqf (A3U_casualty_*,
// A3U_leaderDeath_*, toggle A3U_tacticalAI_casualtyMorale).
if (missionNamespace getVariable ["A3U_tacticalAI_casualtyMorale", true]) then {
    private _conf = [_group] call A3A_fnc_groupConfidence;  // recovers first, returns 0..1
    private _hit = missionNamespace getVariable ["A3U_casualty_confHit", 0.1];
    // Was the fallen unit the group's leader? Leadership may already have been reassigned by the engine,
    // so treat it as a leader loss if _unit IS still the current leader, OR a stored leader flag is set,
    // OR the dead _unit has been replaced by a different alive leader. Either way apply the heavier hit.
    private _curLeader = leader _group;
    private _wasLeader = (_unit isEqualTo _curLeader)
        || {_unit getVariable ["A3A_wasLeader", false]}
        || {!(alive _unit) && {!(isNull _curLeader)} && {_curLeader isNotEqualTo _unit} && {_unit getVariable ["isLeader", false]}};
    if (_wasLeader) then {
        _hit = _hit max (missionNamespace getVariable ["A3U_leaderDeath_confHit", 0.25]);
    };
    private _new = (_conf - _hit) max 0;
    // Write via the central setter so an HC-owned group's casualty-morale hit is mirrored
    // to the server for the morale contagion loop to read (see A3A_fnc_setGroupConfidence).
    [_group, _new, time] call A3A_fnc_setGroupConfidence;
};

if (_group getVariable ["A3A_reactingToKill", false]) exitWith {};      // don't spam this loop
_group setVariable ["A3A_reactingToKill", true];


{
    if !(_x call A3A_fnc_canFight) then { continue };
    private _enemy = _x findNearestEnemy _x;

    call {
        if (fleeing _x && {!isNull _enemy && (_x distance _enemy < 50) && (isNull objectParent _x)} ) exitWith {
            private _fleeChance = switch (true) do {
                case (_x getVariable ["isRival", false]): {
                    random 25
                };
                case (side _x == Occupants): {
                    sqrt aggressionOccupants * 2
                };
                default {
                    sqrt aggressionInvaders * 2
                };
            };

            if (_fleeChance < 8) then {
                _fleeChance = 8;
            } else {
                if (_fleeChance > 25) then {
                    _fleeChance = 25;
                };
            };

            if ((random 100) < _fleeChance) then {
                [_x] spawn SCRT_fnc_common_panicFlee;
            } else {
                [_x] spawn A3A_fnc_surrenderAction;
            };
        };
        if (_x getVariable ["helping", false]) exitWith {};
        if (!isNull _enemy && (primaryWeapon _x in allMachineGuns)) exitWith {
            if (random 100 < 40) then { [_x,_enemy] spawn A3A_fnc_suppressingFire };
        };
        private _noNvgIndex = (units _group) findIf {private _hmd = hmd _x; _hmd == "" || {_hmd in dummyNVGs}};
        if (sunOrMoon == 1 || _noNvgIndex == -1) exitWith {
            if (random 100 < 35) then { [_x,_x,_enemy] spawn A3A_fnc_chargeWithSmoke };
        };
        if (primaryWeapon _x in allGrenadeLaunchers) exitWith {
            [_x, side (group _x), _enemy] spawn A3A_fnc_useFlares;
        };
	};
    sleep (1 + random 1);
} forEach _activeGroupMembers;

_group setVariable ["A3A_reactingToKill", nil];
