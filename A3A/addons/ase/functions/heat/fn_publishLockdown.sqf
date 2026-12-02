#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_publishLockdown
    Publishes A3U_ASE_lockdownMarkers: every marker in a region at HEAT tier >= 3 (Lockdown, HEAT
    flag on) or at COIN doctrine level 3 (domains flag on). One of the two ASE values sent to clients
    (the other is the doctrine map, D-52). Read by the fn_goUndercover ASE hook, which
    makes the checkpoint roll in those regions 20 points stricter. Broadcast only when it changes.
    Never set while ASE is off, so the client hook reads its default [] and upstream is unchanged.
*/

if (!ASE_READY) exitWith {};
// atomic: a scheduled caller suspended between building and sending the list could overwrite a newer one
if (canSuspend) exitWith { isNil { call A3U_ASE_fnc_publishLockdown } };
private _list = [];
// COIN doctrine L3 shares the checkpoint strictness (DESIGN.md 5.6)
private _coinOn = ASE_FLAG("A3U_ASE_domains");
private _heatOn = ASE_FLAG("A3U_ASE_heat");
private _fnc_strict = { (_heatOn && { (_this getOrDefault ["tier", 0]) >= 3 }) || { _coinOn && { ((_this getOrDefault ["doctrine", [0, 0, 0, 0, 0]]) select ASE_DOM_COIN) >= 3 } } };
{
    if (_y call _fnc_strict) then { _list append (_y get "markers") };
} forEach (ASE_STATE get "regions");
// roadblocks generated after init are not in a region's marker list: add them by lookup
{
    if !(_x in _list) then {
        private _r = (ASE_STATE get "regions") getOrDefault [[_x] call A3U_ASE_fnc_regionOf, createHashMap];
        if (_r call _fnc_strict) then { _list pushBack _x };
    };
} forEach (missionNamespace getVariable ["controlsX", []]);
_list sort true;

// compared with a server-only copy, then set locally and broadcast: reading back a public variable
// set moments earlier proved unreliable (D-57)
if !(_list isEqualTo (missionNamespace getVariable ["A3U_ASE_lockdownSent", []])) then {
    A3U_ASE_lockdownSent = +_list;
    A3U_ASE_lockdownMarkers = _list;
    publicVariable "A3U_ASE_lockdownMarkers";
    ASE_LOG_1("ASE lockdown markers published: %1",count _list);
};
