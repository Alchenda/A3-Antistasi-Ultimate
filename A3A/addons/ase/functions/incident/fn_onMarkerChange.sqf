#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_onMarkerChange
    CBA_EVENT_SERVER_MARKER_CHANGE handler: an enemy side losing infrastructure to the rebels is
    an INFRA_LOST incident. Severity follows the marker's strategic weight.

    No ladder dispatch here: upstream markerChange already registers a TROOPS strike at the
    marker and runs its own counter-attack logic, so ASE only records the incident (it still
    feeds HEAT and doctrine in later phases).

    Params: [marker, winner, loser]
*/

params ["_marker", "_winner", "_loser"];

if (!ASE_READY) exitWith {};
if (_winner != teamPlayer || { !(_loser in [Occupants, Invaders]) }) exitWith {};

private _sev = call {
    if (_marker in airportsX) exitWith { 1.5 };
    if (_marker in milbases) exitWith { 1.2 };
    if (_marker in outposts || { _marker in seaports }) exitWith { 0.8 };
    if (_marker in factories || { _marker in resourcesX }) exitWith { 0.6 };
    -1
};
if (_sev < 0) exitWith {};

// the source is the captured marker: Logistics vs Base doctrine (A3U_ASE_fnc_domainAdd)
["INFRA_LOST", markerPos _marker, _loser, _sev, _marker, false] call A3U_ASE_fnc_reportIncident;
