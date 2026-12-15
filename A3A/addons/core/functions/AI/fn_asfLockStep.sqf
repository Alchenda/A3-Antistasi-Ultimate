/*
Author: Antistasi Ultimate
    One step of an enemy fighter's radar lock on an aircraft, 0 (nothing) to 1 (lock, it may shoot).
    Reads no engine state, so it can be driven with made-up numbers (Tools\airdef_selftest).

    The lock builds while the fighter has a clear line to the target, the target is inside its radar
    cone, and the target is above the ground clutter; it builds slower the lower the target flies.
    It drains, faster than it builds, whenever one of those is broken - which is what the hunted pilot
    does to stay alive: terrain, the deck, or getting out from in front of the fighter.

Arguments:
    0: <SCALAR> Current lock, 0..1
    1: <SCALAR> Seconds since the previous step
    2: <BOOL>   Terrain blocks the line between fighter and target
    3: <SCALAR> Degrees the target is off the fighter's nose, 0..180
    4: <SCALAR> Target height above ground (m)
    5: <SCALAR> Radar cone half-angle (degrees)
    6: <SCALAR> Height at or below which the target cannot be locked (m)
    7: <SCALAR> Height at or above which the lock builds at full speed (m)
    8: <SCALAR> Seconds of perfect conditions for a full lock
    9: <SCALAR> Seconds of broken conditions that drain a full lock

Return Value:
    <SCALAR> New lock, 0..1

Scope: Any
Environment: Any
Public: No
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params ["_lock", "_dt", "_blocked", "_offNose", "_agl", "_cone", "_altMin", "_altFull", "_lockTime", "_lossTime"];

private _factor = [0, 1] select (_agl > _altMin);
if (_altFull > _altMin) then { _factor = linearConversion [_altMin, _altFull, _agl, 0, 1, true] };

if (_blocked || { _offNose > _cone } || { _factor <= 0 }) exitWith {
    if (_lossTime > 0) then { (_lock - _dt / _lossTime) max 0 } else { 0 }
};
if (_lockTime <= 0) exitWith { 1 };
(_lock + _dt * _factor / _lockTime) min 1
