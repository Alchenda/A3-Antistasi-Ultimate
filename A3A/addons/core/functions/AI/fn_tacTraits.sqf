#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    Lazily builds the lasting "personality" of a group for the tactical brain and returns it.
    Drawn once per group so the same squad behaves consistently over a fight, while two squads of
    the same type do not act identically (readable but not robotic).

    Keys:
        aggression <NUMBER> 0..1  willingness to close with the enemy (flank / assault)
        discipline <NUMBER> 0..1  fire discipline (how long an ambush is held)
        role       <STRING> "GARRISON" (Patrol_Defend), "PATROL" (Patrol_Area) or "ATTACK"
        home       <ARRAY>  position the group belongs to
        leash      <NUMBER> how far from home the group may maneuver (m)
        strength0  <NUMBER> head count when the brain first ran (for loss tracking)

Arguments:
    0: <GROUP>

Return Value:
    <HASHMAP>

Scope: Server/HC (where the group is local)
Environment: Any
Public: No

Example: private _traits = [_group] call A3A_fnc_tacTraits;
*/

params ["_group"];

private _traits = _group getVariable "A3A_tacTraits";
if (!isNil "_traits") exitWith {_traits};

private _leader = leader _group;
private _prefix = _leader getVariable ["unitPrefix", ""];

private _aggr = switch (true) do {
    case (_prefix in ["SF", "elite"]): { missionNamespace getVariable ["A3U_brain_aggrElite", 0.75] };
    case (_prefix isEqualTo "militia"): { missionNamespace getVariable ["A3U_brain_aggrMilitia", 0.3] };
    case (_prefix isEqualTo "police"): { missionNamespace getVariable ["A3U_brain_aggrPolice", 0.25] };
    default { missionNamespace getVariable ["A3U_brain_aggrRegular", 0.5] };
};
private _spread = missionNamespace getVariable ["A3U_brain_aggrSpread", 0.15];
_aggr = ((_aggr + (random (2 * _spread)) - _spread) max 0.05) min 0.95;

private _disc = 0.25 + 0.6 * (_leader skill "commanding");
if (_prefix in ["SF", "elite"]) then {_disc = _disc + 0.2};
if (_prefix in ["militia", "police"]) then {_disc = _disc - 0.15};
_disc = (_disc max 0.05) min 1;

private _params = _group getVariable ["PATCOM_Patrol_Params", []];
private _type = if (_params isEqualTo []) then {"Patrol_Area"} else {_params select 0};
private _role = switch (_type) do {
    case "Patrol_Defend": {"GARRISON"};
    case "Patrol_Attack": {"ATTACK"};
    default {"PATROL"};
};

private _home = getPosATL _leader;
if (count _params > 5 && {(_params select 5) isEqualType []} && {count (_params select 5) >= 2}) then {
    _home = +(_params select 5);
} else {
    private _patHome = _group getVariable ["PATCOM_Patrol_Home", []];
    if (_patHome isEqualType [] && {count _patHome >= 2}) then {_home = +_patHome};
};
if (count _home < 3) then {_home set [2, 0]};

private _leash = switch (_role) do {
    case "GARRISON": {
        private _patrolRadius = if (count _params > 2) then {_params select 2} else {50};
        (_patrolRadius max 50) + (missionNamespace getVariable ["A3U_brain_garrisonLeash", 120])
    };
    case "PATROL": { missionNamespace getVariable ["A3U_brain_patrolLeash", 500] };
    default {1e6};
};

_traits = createHashMapFromArray [
    ["aggression", _aggr],
    ["discipline", _disc],
    ["role", _role],
    ["home", _home],
    ["leash", _leash],
    ["strength0", (count ((units _group) select {alive _x})) max 1]
];
_group setVariable ["A3A_tacTraits", _traits];

_traits
