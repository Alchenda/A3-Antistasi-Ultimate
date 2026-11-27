/*
Author: Antistasi Ultimate
    Night air-stealth deception (mechanic c). Runs on the enemy group's owner: spawns a hidden, inert,
    disposable decoy of the aircraft's side (so it reads as hostile to the group) at a false air position,
    then reveals it so the group slews/aims onto empty air instead of the real aircraft. The decoy is
    frozen (simulation off) so it holds altitude without falling, cannot be damaged (no kill credit), and
    self-deletes after a short window. Uses only validated commands so it works on every Antistasi map and
    engine build - unlike the old createTarget call, which is unimplemented in the engine.

    A per-machine active-decoy counter caps how many may exist at once, so a long firefight can't spawn a
    swarm. The decoy group is created with deleteWhenEmpty, so it cleans up when the unit is removed.

Arguments:
    0: OBJECT  - leader of the enemy group to deceive (defines the local group) <GROUP OWNER>
    1: OBJECT  - the real player aircraft (used only for its side)
    2: ARRAY   - false position (ATL) to plant the decoy at
    3: NUMBER  - decoy time-to-live (s) before self-delete
    4: NUMBER  - reveal accuracy 0..4 handed to the enemy group
    5: NUMBER  - max concurrent decoys allowed on this machine

Return Value:
    <NIL>

Scope: Server or Headless Client (the enemy group's owner)
Environment: Any (spawns its own cleanup thread)
Public: No (remoteExec'd from A3A_fnc_nightAirStealth to the group owner)
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params ["_leader", "_ac", "_falsePos", "_ttl", "_accuracy", "_cap"];

if (isNull _leader || {isNull _ac}) exitWith {};
private _grp = group _leader;
if (isNull _grp) exitWith {};

// Per-machine concurrency cap - abort quietly if we are already at the ceiling.
private _active = missionNamespace getVariable ["A3U_nightAir_decoyActive", 0];
if (_active >= _cap) exitWith {};
missionNamespace setVariable ["A3U_nightAir_decoyActive", _active + 1];

// Disposable throwaway group of the aircraft's side (enemy to the deceived group); auto-deletes when empty.
private _dGrp = createGroup [side _ac, true];
private _decoy = _dGrp createUnit ["B_Soldier_F", _falsePos, [], 0, "CAN_COLLIDE"];
if (isNull _decoy) exitWith {
    deleteGroup _dGrp;
    missionNamespace setVariable ["A3U_nightAir_decoyActive", 0 max ((missionNamespace getVariable ["A3U_nightAir_decoyActive", 1]) - 1)];
};

_decoy setVariable ["A3U_nightAirDecoy", true];     // tag so other systems can ignore it
_decoy hideObjectGlobal true;                        // invisible - it exists only as a radar/awareness ghost
_decoy allowDamage false;                            // survives its window, never grants a kill
_decoy disableAI "ALL";                              // never moves, aims or fires
_decoy setPosATL _falsePos;                          // hold the false air position...
_decoy enableSimulationGlobal false;                 // ...and freeze so it doesn't fall out of the sky

// Feed the false contact: the group now "knows" an enemy at the wrong spot and swings onto empty air.
_grp reveal [_decoy, _accuracy];

// Self-clean after the slew window; release the concurrency slot.
[_decoy, _ttl] spawn {
    params ["_decoy", "_ttl"];
    sleep _ttl;
    if (!isNull _decoy) then { deleteVehicle _decoy };
    missionNamespace setVariable ["A3U_nightAir_decoyActive", 0 max ((missionNamespace getVariable ["A3U_nightAir_decoyActive", 1]) - 1)];
};
