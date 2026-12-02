#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_onLocationSpawn
    Upstream CBA_EVENT_SERVER_SPAWN_LOCATION handler [marker, locationType, isSpawning], registered
    on the server and on headless clients (locations spawn wherever A3A_fnc_scheduler sent them).
    Adds doctrine detachments to a spawning enemy location, from the published doctrine map
    (D-50, D-52); removes them again when the location despawns.

      Milbase / Airport / Outpost (Base doctrine of the region)
        L1  +1 fireteam, military tier            (groupTierFireteam, forced tier 1)
        L2  +1 fireteam, elite tier               (groupTierFireteam, forced tier 2)
        L3  +1 special forces group               (groupSpecOpsRandom; none -> elite fireteam)
      Control (roadblock, Logistics doctrine)
        L3  +1 fireteam                           (groupTierFireteam, normal tier choice)

    Detachment units are not garrison: they carry A3U_ASE_extraMarker instead of markerX, so they
    never change upstream garrison counts, and their deaths still count as base assault for ASE.
*/

params ["_marker", "_type", "_spawning"];
if (!ASE_MASTER) exitWith {};

if (isNil "A3U_ASE_extraGroups") then { A3U_ASE_extraGroups = createHashMap };

if (!_spawning) exitWith {
    private _groups = A3U_ASE_extraGroups getOrDefault [_marker, []];
    A3U_ASE_extraGroups deleteAt _marker;
    {
        { deleteVehicle _x } forEach units _x;
        deleteGroup _x;
    } forEach (_groups select { !isNull _x });
};

if (!ASE_FLAG("A3U_ASE_domains")) exitWith {};
private _side = sidesX getVariable [_marker, sideUnknown];
if !(_side in [Occupants, Invaders]) exitWith {};
private _lv = [_marker] call A3U_ASE_fnc_doctrineAt;
private _faction = [A3A_faction_occ, A3A_faction_inv] select (_side == Invaders);
private _fireteam = _faction getOrDefault ["groupTierFireteam", []];

private _types = [];
if (_type in ["Milbase", "Airport", "Outpost"]) then {
    private _base = _lv select ASE_DOM_BASE;
    if (_base >= 1 && { _fireteam isNotEqualTo [] }) then { _types pushBack ([_fireteam, 1] call SCRT_fnc_unit_getTiered) };
    if (_base >= 2 && { _fireteam isNotEqualTo [] }) then { _types pushBack ([_fireteam, 2] call SCRT_fnc_unit_getTiered) };
    if (_base >= 3) then {
        private _sf = _faction getOrDefault ["groupSpecOpsRandom", []];
        call {
            if (_sf isNotEqualTo []) exitWith { _types pushBack (selectRandom _sf) };
            if (_fireteam isNotEqualTo []) exitWith { _types pushBack ([_fireteam, 2] call SCRT_fnc_unit_getTiered) };
        };
    };
};
if (_type == "Control" && { (_lv select ASE_DOM_LOGISTICS) >= 3 } && { _fireteam isNotEqualTo [] }) then {
    _types pushBack ([_fireteam] call SCRT_fnc_unit_getTiered);
};
_types = _types select { _x isEqualType [] && { _x isNotEqualTo [] } };
_types = _types select [0, [count _types] call A3U_ASE_fnc_patrolScale];     // FPS tier (Phase 7)
if (_types isEqualTo []) exitWith {};

[_marker, _side, _types] spawn A3U_ASE_fnc_spawnExtras;
