#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_onCivFiredNear
    GUNFIRE_TOWN source (DESIGN.md 5.7). Sent to the server by the ASE hook in patcom
    fn_civilianFiredNearEH when rebels fire near a civilian (each civilian re-arms its FiredNear
    handler only after 60 s, so traffic is bounded).

    Reports GUNFIRE_TOWN (sev 1) for the enemy side holding the town, when:
      the police flag is on; the firer is a rebel; the civilian stands in a town that is not
      rebel-held; the town has not reported gunfire within A3U_ASE_townGunfireCooldown seconds.

    Params: 0 _pos <ARRAY> civilian position  1 _firer <OBJECT>
*/

params ["_pos", "_firer"];
if (!isServer) exitWith { _this remoteExecCall ["A3U_ASE_fnc_onCivFiredNear", 2] };
if (!ASE_READY || { !ASE_FLAG("A3U_ASE_police") }) exitWith {};
if (isNull _firer || { side group _firer != teamPlayer }) exitWith {};

private _idx = citiesX findIf { _pos inArea _x };
if (_idx == -1) exitWith {};
private _town = citiesX select _idx;
private _owner = sidesX getVariable [_town, sideUnknown];
if !(_owner in [Occupants, Invaders]) exitWith {};

private _last = ASE_STATE get "townGunfire";
if (serverTime < (_last getOrDefault [_town, -1e9]) + (missionNamespace getVariable ["A3U_ASE_townGunfireCooldown", 60])) exitWith {};
_last set [_town, serverTime];

["GUNFIRE_TOWN", _pos, _owner, 1, "civFiredNear"] call A3U_ASE_fnc_reportIncident;
