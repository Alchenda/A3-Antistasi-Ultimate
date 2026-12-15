/*
Author: Antistasi Ultimate
    One tick of the skill-based missile-defeat rules for a single inbound missile. Reads no engine state:
    every input is an argument, so the rules can be driven with made-up vectors (Tools\airdef_selftest).

    A missile is defeated when the pilot does the right thing for long enough:
      BEAM     radar seeker - fly across the missile's line of sight (within notchAngle of a perfect
               beam) while countermeasures are in the air, for notchTime seconds.
      FLARE    heat seeker - countermeasures in the air while the missile is inside flareMaxDist and the
               aircraft is not flying straight at or away from it, for flareTime seconds.
      TERRAIN  any seeker - terrain between missile and aircraft for maskTime seconds.
      DECK     plane-launched - aircraft below deckAlt (ground clutter) for deckTime seconds.
      OUTRUN   any seeker - the missile has stopped gaining on the aircraft for outrunTime seconds.
      MISSED   as OUTRUN, but it happened at close range: the missile flew past.
      SPENT    older than maxFlight seconds.
    Countermeasures do nothing once the missile is inside minDefeatDist.

Arguments:
    0: <STRING> Seeker: "RADAR", "IR" or "OTHER" (see A3A_fnc_airMissileSeeker)
    1: <BOOL>   Launched by a plane (enables the DECK rule)
    2: <ARRAY>  Missile position ASL
    3: <ARRAY>  Missile velocity
    4: <ARRAY>  Aircraft position ASL
    5: <ARRAY>  Aircraft velocity
    6: <SCALAR> Aircraft height above ground (m)
    7: <BOOL>   Terrain blocks the line between missile and aircraft
    8: <SCALAR> Seconds since the aircraft last released countermeasures
    9: <SCALAR> Seconds this missile has been tracked
    10: <SCALAR> Seconds since the previous tick
    11: <ARRAY> Accumulators [cmProgress 0..1, maskTime, deckTime, outrunTime] - updated in place
    12: <ARRAY> Tunables from A3A_fnc_airMissileCfg

Return Value:
    <ARRAY> [reason ("" while still a threat), progress 0..1, advice code, distance (m), time to impact (s, -1 unknown)]

Scope: Any
Environment: Any
Public: No
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

params ["_seeker", "_airLaunched", "_mPos", "_mVel", "_vPos", "_vVel", "_agl", "_masked", "_cmAge", "_flightTime", "_dt", "_state", "_cfg"];
_cfg params ["_cmWindow", "_minDist", "_notchAngle", "_notchMinSpeed", "_notchTime", "_flareAngle", "_flareMaxDist",
    "_flareTime", "_decay", "_maskTime", "_deckAlt", "_deckTime", "_outGrace", "_outClosing", "_outTime", "_maxFlight"];
_state params ["_cmProg", "_maskT", "_deckT", "_outT"];

// A fly-past inside this range is reported as "missed" rather than "outran". Label only, not balance.
#define PASS_DIST 600

private _los = _vPos vectorDiff _mPos;
private _dist = vectorMagnitude _los;
private _losDir = vectorNormalized _los;
private _closing = (_mVel vectorDiff _vVel) vectorDotProduct _losDir;
private _tti = -1;
if (_closing > 1) then { _tti = _dist / _closing };

// Terrain mask and ground clutter build while the condition holds and drain when it lapses.
if (_masked) then { _maskT = _maskT + _dt } else { _maskT = (_maskT - _dt) max 0 };
private _inClutter = _airLaunched && { _deckAlt > 0 } && { _agl < _deckAlt };
if (_inClutter) then { _deckT = _deckT + _dt } else { _deckT = (_deckT - _dt) max 0 };
// Energy: a missile that is no longer gaining has to stay that way; one good tick resets it.
if (_flightTime > _outGrace && { _closing < _outClosing }) then { _outT = _outT + _dt } else { _outT = 0 };

// Degrees between the aircraft's flight path and a perfect beam (0 = missile exactly on the wing,
// 90 = flying straight at it or straight away from it).
private _vSpeed = vectorMagnitude _vVel;
private _offBeam = 90;
if (_vSpeed > 1) then {
    _offBeam = 90 - acos ((abs ((vectorNormalized _vVel) vectorDotProduct _losDir)) min 1);
};

private _cmActive = _cmAge <= _cmWindow;
private _late = _dist < _minDist;
private _inPos = false;
private _inRange = true;
private _need = 0;
switch (_seeker) do {
    case "RADAR": {
        _inPos = _offBeam <= _notchAngle && { _vSpeed >= _notchMinSpeed };
        _need = _notchTime;
    };
    case "IR": {
        _inPos = _offBeam <= _flareAngle;
        _inRange = _dist <= _flareMaxDist;
        _need = _flareTime;
    };
};
if (_need > 0 && { !_late } && { _inPos } && { _inRange } && { _cmActive }) then {
    _cmProg = (_cmProg + _dt / _need) min 1;
} else {
    if (_decay > 0) then { _cmProg = (_cmProg - _dt / _decay) max 0 };
};

_state set [0, _cmProg];
_state set [1, _maskT];
_state set [2, _deckT];
_state set [3, _outT];

private _reason = switch (true) do {
    case (_maxFlight > 0 && { _flightTime > _maxFlight }): { "SPENT" };
    case (_cmProg >= 1): { ["FLARE", "BEAM"] select (_seeker == "RADAR") };
    // a time of 0 switches that rule off
    case (_maskTime > 0 && { _maskT >= _maskTime }): { "TERRAIN" };
    case (_deckTime > 0 && { _deckT >= _deckTime }): { "DECK" };
    case (_outTime > 0 && { _outT >= _outTime }): { ["OUTRUN", "MISSED"] select (_dist < PASS_DIST) };
    default { "" };
};

// What the pilot is told to do, and how far along the furthest-advanced defeat is.
private _maskFrac = 0;
if (_maskTime > 0) then { _maskFrac = (_maskT / _maskTime) min 1 };
private _deckFrac = 0;
if (_deckTime > 0) then { _deckFrac = (_deckT / _deckTime) min 1 };
private _progress = selectMax [_cmProg, _maskFrac, _deckFrac];

private _advice = switch (true) do {
    case (_masked): { "masked" };
    case (_inClutter): { "deck" };
    case (_seeker == "OTHER"): { "other" };
    case (_late): { "late" };
    case (_seeker == "RADAR"): {
        if (_inPos) then { ["radar_cm", "radar_hold"] select _cmActive } else { "radar_turn" }
    };
    default {
        if !(_inPos) then { "ir_turn" } else {
            if !(_inRange) then { "ir_wait" } else { ["ir_cm", "ir_hold"] select _cmActive }
        }
    };
};

[_reason, _progress, _advice, _dist, _tti]
