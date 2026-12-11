/*
Author: Antistasi Ultimate
    Gives rebel-owned SAM launchers (MIM-145 Defender, S-750 Rhea and their modded/template variants)
    unlimited ammunition. Rebels have no practical way to rearm these launchers, so once the vehicle's
    ownerSide is teamPlayer (captured with its base, pulled from the garage, or flipped by a rebel getting
    in) any expended missiles are topped back up.

    Ownership, not control: the check is the vehicle's "ownerSide" variable, so merely connecting to an
    enemy-owned launcher with a UAV terminal does not grant free ammo. If the launcher is later lost to the
    enemy again, refilling stops until rebels own it again.

    Runs on the server for the vehicle's whole lifetime (so it survives HC/client disconnects). The refill
    itself is applied where the vehicle is local (setVehicleAmmo has a local argument).

Arguments:
    <OBJECT> The SAM launcher vehicle.

Return Value:
    <NIL>

Scope: Server
Environment: Any (spawns its own loop)
Public: No

Example:
    [_veh] remoteExecCall ["A3A_fnc_SUP_SAMRebelAmmo", 2];
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params ["_veh"];
if (!isServer) exitWith {};
if (isNull _veh) exitWith {};
if (_veh getVariable ["A3U_samRebelAmmoLoop", false]) exitWith {};     // one loop per launcher
_veh setVariable ["A3U_samRebelAmmoLoop", true];                        // server-local guard

_veh spawn {
    private _veh = _this;
    while {alive _veh} do {
        // Tunables live in fn_initVarUltimate.sqf (A3U_samRebel*). Re-read each tick so they can be changed live.
        sleep (missionNamespace getVariable ["A3U_samRebelAmmoInterval", 2]);
        if (!alive _veh) exitWith {};
        if !(missionNamespace getVariable ["A3U_samRebelUnlimitedAmmo", true]) then { continue };
        if (_veh getVariable ["ownerSide", sideUnknown] != teamPlayer) then { continue };

        // magazinesAllTurrets includes emptied magazines, so a fully spent launcher is still detected.
        private _needsAmmo = (magazinesAllTurrets _veh) findIf {
            _x params ["_mag", "", "_ammo"];
            _ammo < getNumber (configFile >> "CfgMagazines" >> _mag >> "count")
        } != -1;
        if (!_needsAmmo) then { continue };

        if (local _veh) then {
            _veh setVehicleAmmo 1;
        } else {
            [_veh, 1] remoteExecCall ["setVehicleAmmo", _veh];
        };
    };
};
