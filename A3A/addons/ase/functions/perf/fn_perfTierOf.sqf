#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_perfTierOf
    Performance tier for an effective FPS, with hysteresis A3U_ASE_fpsHyst (3) around the
    thresholds A3U_ASE_fpsReduced (35) and A3U_ASE_fpsDynamic (25):
      0 FULL >= 35    1 REDUCED 25-35    2 DYNAMIC < 25
    A tier is left downwards below its threshold minus the hysteresis, upwards above it plus.

    Params:  0 _fps <NUMBER>  1 _tier <NUMBER> current tier
    Returns: <NUMBER> new tier (before the dwell rule)
*/

params ["_fps", ["_tier", 0]];
private _h = missionNamespace getVariable ["A3U_ASE_fpsHyst", 3];
private _t = [missionNamespace getVariable ["A3U_ASE_fpsReduced", 35], missionNamespace getVariable ["A3U_ASE_fpsDynamic", 25]];
// going down: tier i -> i+1 when fps < t_i - h ; going up: tier i -> i-1 when fps > t_(i-1) + h
while { _tier < 2 && { _fps < (_t select _tier) - _h } } do { _tier = _tier + 1 };
while { _tier > 0 && { _fps > (_t select (_tier - 1)) + _h } } do { _tier = _tier - 1 };
_tier
