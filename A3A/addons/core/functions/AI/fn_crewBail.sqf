#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    Ejects the living crew of a disabled enemy vehicle and hands them to the
    foot-combat AI so they continue fighting on the ground.

    Must be spawned where the vehicle (and its crew) is LOCAL.

    Arguments:
        0: _vehicle <OBJECT>  the disabled enemy vehicle whose crew should bail

    Return Value:
        none
*/

params ["_vehicle"];

// Master toggle
if !(missionNamespace getVariable ["A3U_tacticalAI_crewBail", true]) exitWith {};

// Null / destroyed guard
if (isNull _vehicle) exitWith {};
if !(alive _vehicle) exitWith {};

// Enemy-only guard: must be Occupants or Invaders
private _vehSide = _vehicle getVariable ["ownerSide", side _vehicle];
if (_vehSide == teamPlayer || _vehSide == civilian) exitWith {};

// Once-only guard per vehicle
if (_vehicle getVariable ["A3A_crewBailed", false]) exitWith {};
_vehicle setVariable ["A3A_crewBailed", true];

// Collect living crew (excludes already-dead seats)
private _crew = crew _vehicle select {alive _x};
if (_crew isEqualTo []) exitWith {};

// Eject each crew member (mirror fn_moveOutCrew; skip UAV deleteVehicle branch)
{
	unassignVehicle _x;
	moveOut _x;
	_x leaveVehicle _vehicle;
} forEach _crew;

// Give the engine a moment to settle positions before issuing AI orders
sleep 1;

// Collect the groups that bailed crew belong to after dismounting.
// Several crew members may share a group; deduplicate.
private _grpsHandled = [];
{
	if (!alive _x) then { continue };
	private _grp = group _x;
	if (isNull _grp) then { continue };
	if (_grp in _grpsHandled) then { continue };
	_grpsHandled pushBack _grp;

	// Hand the group to foot-combat AI if not already scripted
	if (isNil {_grp getVariable "A3A_AIScriptHandle"}) then {
		_grp spawn A3A_fnc_attackDrillAI;
	};
} forEach _crew;
