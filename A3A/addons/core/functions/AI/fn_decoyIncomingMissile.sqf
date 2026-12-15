/*
Author: Antistasi Ultimate
    Actively decoys guided missiles inbound on a friendly/player aircraft so that deploying countermeasures
    reliably works, instead of depending on Arma's fragile IR-seeker geometry (which often lets a missile
    fly straight through a flare burst). Scans for guided missiles closing on the aircraft and repeatedly
    re-pins each one onto a decoy point offset from the airframe - roughly where the ejected flares sit - so
    the missile commits to empty air while the aircraft manoeuvres clear.

    Re-pinning every tick (rather than once at launch) drags back fire-and-forget seekers that would
    otherwise reacquire the hot airframe. Detection uses a type-filtered nearestObjects query, which is
    reliable for projectiles where a bare-radius nearObjects is not.

    Locality-safe: detection runs wherever this is spawned (projectiles are rendered on every machine); the
    retarget is applied on the machine that owns each missile (direct if local, otherwise remoteExec'd to its
    owner). CfgRemoteExec is open on this mission, so no whitelisting is required.

    Legacy path: only used while A3U_missileDefence_enabled is false. The default defence tracks each
    missile individually instead (A3A_fnc_airMissileTrack).

    Triggered by the caller (A3A_fnc_airDefenceInit: a countermeasure deployment that won its success roll,
    or the low-altitude look-down rule); once called, every qualifying inbound missile during the tracking
    window is redirected.

Arguments:
    <OBJECT> The aircraft being protected.

Return Value:
    <NIL>

Scope: Any
Environment: Scheduled (must be spawned)
Public: No

Example:
    [_veh] spawn A3A_fnc_decoyIncomingMissile;
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params ["_veh"];
if (isNull _veh) exitWith {};

// Tunables live in fn_initVarUltimate.sqf (A3U_decoy*). Read once here — constant for the lifetime of this activation.
private _trackTime  = missionNamespace getVariable ["A3U_decoyTrackTime",    6];
private _endTime    = time + _trackTime;                                             // keep catching late/second launches
private _scanRadius = missionNamespace getVariable ["A3U_decoyScanRadius",   1500];
private _tick       = missionNamespace getVariable ["A3U_decoyTickInterval", 0.25];

while {alive _veh && {time < _endTime}} do {
    private _missiles = nearestObjects [_veh, ["MissileBase"], _scanRadius];

    {
        private _m = _x;
        // Only decoy a missile that is actually closing on us: its velocity must point toward the aircraft.
        private _toVeh = (getPosASL _veh) vectorDiff (getPosASL _m);
        if ((velocity _m) vectorDotProduct _toVeh <= 0) then { continue };

        // Decoy point below/behind the CURRENT airframe position, where the flares are. Recomputed and
        // re-pinned each tick so a seeker that reacquires the hot airframe is dragged back off it.
        private _decoy = AGLToASL (_veh modelToWorld [(random 30) - 15, -20 - (random 30), -20 - (random 25)]);

        if (local _m) then {
            _m setMissileTarget objNull;
            _m setMissileTargetPos _decoy;
        } else {
            [_m, objNull] remoteExec ["setMissileTarget", _m];
            [_m, _decoy] remoteExec ["setMissileTargetPos", _m];
        };
    } forEach _missiles;

    sleep _tick;
};
