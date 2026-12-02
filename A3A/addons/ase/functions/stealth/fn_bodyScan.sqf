#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_bodyScan
    Body discovery (DESIGN.md 5.2). Server, unscheduled; reschedules itself every ASE_BODYSCAN_PERIOD
    seconds with CBA_fnc_waitAndExecute (started by A3U_ASE_fnc_startSystems). Does nothing while
    the stealth flag is off, apart from rescheduling.

    For each tracked body:
      - deleted (GC, despawn) or older than A3U_ASE_bodyTimeout minutes -> never found
      - a living, conscious unit of the body's side within A3U_ASE_bodySpotRadius with
        checkVisibility > 0.3 from its eyes to the corpse's torso (spine3) -> found by that unit
    Resolution: A3U_ASE_fnc_bodyResolve.

    Params: 0 _once <BOOL> default false: scan once without rescheduling (tests)
*/

params [["_once", false]];

if (!_once) then { [{ call A3U_ASE_fnc_bodyScan }, [], ASE_BODYSCAN_PERIOD] call CBA_fnc_waitAndExecute };
if (!ASE_READY || { !ASE_FLAG("A3U_ASE_stealth") }) exitWith {};

private _bodies = ASE_STATE get "bodies";
if (_bodies isEqualTo []) exitWith {};

private _radius = missionNamespace getVariable ["A3U_ASE_bodySpotRadius", 120];
private _timeout = 60 * (missionNamespace getVariable ["A3U_ASE_bodyTimeout", 30]);
private _now = serverTime;
private _resolved = [];

{
    _x params ["_body", "_side", "_pos", "_t"];
    if (isNull _body || { _now - _t > _timeout }) then { _resolved pushBack [_x, objNull]; continue };
    // the torso of the (ragdolled) corpse: points near the ground are hidden by grass and clutter
    private _target = _body modelToWorldWorld (_body selectionPosition "spine3");
    private _finderIdx = (units _side inAreaArray [getPosATL _body, _radius, _radius]) findIf {
        alive _x && { !(_x getVariable ["incapacitated", false]) } && {
            ([_x, "VIEW", _body] checkVisibility [eyePos _x, _target]) > 0.3
        }
    };
    if (_finderIdx != -1) then {
        _resolved pushBack [_x, (units _side inAreaArray [getPosATL _body, _radius, _radius]) select _finderIdx];
    };
} forEach _bodies;

{
    _x params ["_entry", "_finder"];
    _bodies deleteAt (_bodies find _entry);
    [_entry, _finder] call A3U_ASE_fnc_bodyResolve;
} forEach _resolved;
