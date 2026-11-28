#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    A dismounted unit frags a target holed up in cover/a building. The unit must
    actually hold a hand-grenade magazine (one is consumed); the grenade is
    spawned as a projectile and given a lobbed, slightly-upward ballistic arc
    toward the target so it clears cover. Heavily guarded against fratricide.

    HIGH RISK: the lob velocity is computed analytically and needs in-game
    validation (see risks). All guards fail safe to "do nothing".

Arguments:
    <OBJECT> _unit the grenadier (must be alive, local, on foot)
    <ARRAY>  _targetPos world position [x,y,z] to frag

Return Value:
    <BOOL> true if a grenade was thrown, false otherwise

Scope: Server/HC (must run where _unit is LOCAL)
Environment: Any (call)

Example: [_unit, _targetPos] call A3A_fnc_tacticalGrenade;
*/

params ["_unit", "_targetPos"];

// --- Guards (all fail safe) -------------------------------------------------
if (!(missionNamespace getVariable ["A3U_tacticalAI_grenades", true])) exitWith {false};
if (isNil "_unit" || {isNull _unit}) exitWith {false};
if (!local _unit) exitWith {false};                     // must act where unit is local
if (!([_unit] call A3A_fnc_canFight)) exitWith {false};
if (!(isNull objectParent _unit)) exitWith {false};     // on foot only
if (isNil "_targetPos" || {!(_targetPos isEqualType [])} || {_targetPos isEqualTo []}) exitWith {false};
if (count _targetPos < 2) exitWith {false};
if (count _targetPos < 3) then {_targetPos set [2, 0]};  // normalise to a 3D pos

// Per-unit cooldown so a unit doesn't spam grenades.
private _cd = missionNamespace getVariable ["A3U_grenade_cooldown", 20];
if (time < (_unit getVariable ["A3A_nadeCd", 0])) exitWith {false};

// Defensive probability gate (the CALLER is expected to gate too).
private _chance = missionNamespace getVariable ["A3U_grenade_chance", 0.25];
if (random 1 > _chance) exitWith {false};

// Range window: never frag yourself, and don't lob beyond a sane throw.
private _minRange = missionNamespace getVariable ["A3U_grenade_minRange", 12];
private _maxRange = missionNamespace getVariable ["A3U_grenade_maxRange", 35];
private _origin = eyePos _unit;
private _dist2D = _origin distance2D _targetPos;
if (_dist2D < _minRange) exitWith {false};              // too close -> fratricide risk
if (_dist2D > _maxRange) exitWith {false};              // out of throwing range

// Rough LOS / arc sanity: we deliberately DON'T require a clear straight LOS
// (the whole point is to arc over cover), but we do require the target to be in
// front of where the unit is facing so the lob goes "forward", not behind us.
private _dirToTarget = _unit getDir _targetPos;
private _relDir = abs ((_dirToTarget - (getDir _unit) + 180) % 360 - 180);
if (_relDir > 110) exitWith {false};                    // target well behind the unit

// --- Find and consume a hand-grenade magazine -------------------------------
// A grenade magazine is one whose CfgMagazines 'ammo' isKindOf "GrenadeHand".
private _mag = "";
{
    private _ammoCfg = getText (configFile >> "CfgMagazines" >> _x >> "ammo");
    if (_ammoCfg != "" && {_ammoCfg isKindOf ["GrenadeHand", configFile >> "CfgAmmo"]}) exitWith {_mag = _x};
} forEach (magazines _unit);
if (_mag isEqualTo "") exitWith {false};                // no frag -> bail

private _ammo = getText (configFile >> "CfgMagazines" >> _mag >> "ammo");
if (_ammo isEqualTo "") exitWith {false};

_unit removeMagazine _mag;                              // consume one grenade

// Set the cooldown now that we're committed.
_unit setVariable ["A3A_nadeCd", time + _cd];

// --- Spawn the grenade projectile -------------------------------------------
private _g = createVehicle [_ammo, _origin, [], 0, "CAN_COLLIDE"];
if (isNull _g) exitWith {false};
_g setPosASL _origin;  // eyePos is already ASL
_g setShotParents [_unit, _unit];                      // kill credit to the thrower

// --- Ballistic lob toward _targetPos ----------------------------------------
// We solve a simple projectile throw. Horizontal components are straightforward;
// the vertical component is biased UP so the grenade arcs over cover instead of
// skimming into it. We pick a flight time scaled by distance, then derive the
// launch velocity that lands the grenade at the target in that time under
// gravity g (approx 9.81 m/s^2).
//
//   horizontal:  vxy = horizontalDist / t
//   vertical:    dz  = vz*t - 0.5*g*t^2   =>   vz = (dz + 0.5*g*t^2) / t
//
// t grows gently with range so near throws are flat-ish and far throws arc more.
private _g0 = 9.81;
private _delta = _targetPos vectorDiff _origin;        // [dx, dy, dz] (AGL-relative is fine for velocity)
private _dx = _delta select 0;
private _dy = _delta select 1;
private _dz = _delta select 2;
private _flatDist = sqrt (_dx*_dx + _dy*_dy);
if (_flatDist < 0.1) exitWith {false};                 // degenerate; already consumed but safe

// Flight time: ~0.9s minimum, scaling with range (clamped) so the arc stays sane.
private _t = 0.9 + (_flatDist / 18);
_t = _t max 0.9 min 3.0;

// Horizontal velocity split along the bearing.
private _ux = _dx / _flatDist;                         // unit horizontal direction
private _uy = _dy / _flatDist;
private _vxy = _flatDist / _t;
private _vx = _ux * _vxy;
private _vy = _uy * _vxy;

// Vertical velocity to hit target height in time _t under gravity.
private _vz = (_dz + 0.5 * _g0 * _t * _t) / _t;
// Bias the arc a little higher so it reliably clears low cover / window sills.
_vz = _vz + 2;

_g setVelocity [_vx, _vy, _vz];

true
