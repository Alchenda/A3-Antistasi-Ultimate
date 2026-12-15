/*
Author: Antistasi Ultimate
    Flies a beaten missile away: keeps its seeker empty and turns it, a few degrees at a time, onto a
    fixed direction, then holds it there until it runs out of life or hits the ground.

    Why by hand: measured on a dedicated server with an AMRAAM-D (Tools\airdef_selftest), clearing the
    target and then calling setMissileTargetPos does NOT send the missile to that position - it keeps
    pointing at the aircraft and passes within a few metres. Turning the velocity does work, and a missile
    pointed away from the aircraft does not pick it up again. The seeker is still cleared every tick,
    because a fire-and-forget missile left alone re-acquires within a few seconds.

    Must run where the missile is local (setVelocity and setMissileTarget are local-argument commands).

Arguments:
    0: <OBJECT> The missile
    1: <ARRAY>  Unit vector of the direction to hold
    2: <SCALAR> Turn rate in degrees per second

Return Value:
    <NIL>

Scope: Machine that owns the missile
Environment: Scheduled (must be spawned)
Public: No

Example:
    [_missile, _aimDir, 60] remoteExec ["A3A_fnc_airMissileSteer", _missile];
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params [["_missile", objNull, [objNull]], ["_aimDir", [0, 0, -1], [[]], 3], ["_turnRate", 60, [0]]];

if (!local _missile) exitWith {};

// Fast enough to look like a turn, not a snap.
#define STEER_TICK 0.05

private _last = time - STEER_TICK;
private _until = time + 60;
while { alive _missile && { time < _until } } do {
    _missile setMissileTarget objNull;

    private _vel = velocity _missile;
    private _speed = vectorMagnitude _vel;
    if (_speed > 1) then {
        private _cur = vectorNormalized _vel;
        private _angle = acos (((_cur vectorDotProduct _aimDir) min 1) max -1);
        if (_angle > 0.2) then {
            private _frac = ((_turnRate * ((time - _last) max STEER_TICK)) / _angle) min 1;
            private _mix = (_cur vectorMultiply (1 - _frac)) vectorAdd (_aimDir vectorMultiply _frac);
            // Only degenerate when asked to reverse; any sideways nudge gets the turn started.
            if (vectorMagnitude _mix < 0.01) then { _mix = _cur vectorAdd [0, 0, -0.1] };
            private _new = vectorNormalized _mix;
            private _up = [[0, 0, 1], [0, 1, 0]] select (abs (_new select 2) > 0.95);
            _missile setVectorDirAndUp [_new, _up];
            _missile setVelocity (_new vectorMultiply _speed);
        };
    };
    _last = time;
    sleep STEER_TICK;
};
