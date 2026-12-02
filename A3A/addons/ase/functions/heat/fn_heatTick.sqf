#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_heatTick
    HEAT part of the 60 s ASE tick (DESIGN.md 4.3, 5.5). No-op unless A3U_ASE_heat is on.

      1. Decay: heat *= 2^(-dt / halfLife), halfLife = A3U_ASE_heatHalfLife minutes. dt is capped
         at 120 s, so time while the upstream aggression loop is paused (no players) is not decay.
      2. Tiers are re-derived (with hysteresis); this is also where debugSet heat values take effect.
      3. HQ search weights decay at half the HEAT rate (the enemy remembers longer than it worries),
         and the radius widens again accordingly.
      4. Hunt (DESIGN.md 5.5): for each side, if the region holding its search centre is at tier 4
         and Synd_HQ lies inside the search circle, A3A_curHQInfoOcc/Inv (the upstream variable)
         grows by A3U_ASE_hqInfoGain * (1 - dist/radius) per minute, up to 1. Upstream's own
         decay, its HQ-attack choice and its reset on HQ relocation are left untouched.

    Params: 0 _dt <NUMBER> seconds since the last tick
*/

params ["_dt"];

if (!ASE_FLAG("A3U_ASE_heat")) exitWith {};
private _state = ASE_STATE;
_dt = (_dt max 0) min 120;
private _halfLife = 60 * (missionNamespace getVariable ["A3U_ASE_heatHalfLife", 30]) max 60;
private _decay = 2 ^ (-_dt / _halfLife);

{
    _y set ["heat", (_y get "heat") * _decay];
    [_x, [_y get "heat", _y getOrDefault ["tier", 0]] call A3U_ASE_fnc_heatTierOf] call A3U_ASE_fnc_heatSetTier;
} forEach (_state get "regions");

private _wDecay = 2 ^ (-_dt / (2 * _halfLife));
private _minR = missionNamespace getVariable ["A3U_ASE_hqMinRadius", 500];
private _gainPerMin = missionNamespace getVariable ["A3U_ASE_hqInfoGain", 0.02];
private _hqPos = markerPos "Synd_HQ";
{
    ((_state get "hqSearch") get _x) params ["_centre", "_radius", "_weight"];
    if (_weight <= 0) then { continue };
    _weight = _weight * _wDecay;
    if (_weight < 0.05) then { _weight = 0 };
    _radius = if (_weight > 0) then { (ASE_HQ_K / sqrt _weight) max _minR } else { 0 };
    (_state get "hqSearch") set [_x, [_centre, _radius, _weight]];
    if (_weight <= 0) then { continue };

    private _hunt = ((_state get "regions") getOrDefault [[_centre] call A3U_ASE_fnc_regionOf, createHashMap]) getOrDefault ["tier", 0];
    private _dist = _hqPos distance2D _centre;
    if (_hunt < 4 || { _dist >= _radius } || { _hqPos isEqualTo [0, 0, 0] }) then { continue };

    private _gain = _gainPerMin * (1 - _dist / _radius) * _dt / 60;
    private _var = ["A3A_curHQInfoOcc", "A3A_curHQInfoInv"] select (_x == "inv");
    private _cur = missionNamespace getVariable [_var, 0];
    if (_cur < 1) then {
        missionNamespace setVariable [_var, (_cur + _gain) min 1];
        ASE_LOG_4("ASE hunt: %1 HQ knowledge %2 -> %3 (search radius %4 m)",_x,_cur toFixed 3,((_cur + _gain) min 1) toFixed 3,round _radius);
    };
} forEach (keys (_state get "hqSearch"));
