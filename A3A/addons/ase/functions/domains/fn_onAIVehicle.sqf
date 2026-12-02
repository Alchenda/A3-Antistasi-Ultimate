#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_onAIVehicle
    Upstream CBA_EVENT_SERVER_INIT_AI_VEHICLE handler [vehicle, side] (server; upstream AIVEHinit
    forwards it from headless clients). Both effects run on the vehicle's owner via remoteExec.

    - Explosive watch (always while ASE is on): ground vehicles of Occupants / Invaders get a
      Dammaged handler that tags them when hit by a mine, IED or satchel (A3U_ASE_fnc_watchExplosive),
      so their loss is classified EXPLOSIVE (D-55).
    - Air doctrine L1 (global level): enemy aircraft fly higher, helicopters 150 m and planes 375 m,
      i.e. +50% over the usual AI defaults of 100 m and 250 m (D-56).

    Params: 0 _veh <OBJECT>  1 _side <SIDE>
*/

params ["_veh", "_side"];
if (!ASE_READY || { isNull _veh } || { !(_side in [Occupants, Invaders]) }) exitWith {};

if (_veh isKindOf "Air") then {
    if (ASE_FLAG("A3U_ASE_domains") && { ((ASE_STATE get "globalDoctrine") select ASE_DOM_AIR) >= 1 }) then {
        [_veh, [150, 375] select (_veh isKindOf "Plane")] remoteExec ["flyInHeight", _veh];
        ASE_LOG_1("ASE doctrine Air L1: %1 flies higher",typeOf _veh);
    };
} else {
    if (_veh isKindOf "LandVehicle" || { _veh isKindOf "Ship" }) then {
        [_veh] remoteExecCall ["A3U_ASE_fnc_watchExplosive", _veh];
    };
};
