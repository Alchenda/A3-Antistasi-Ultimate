#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_heatTierOf
    HEAT escalation tier with hysteresis (DESIGN.md 5.5). Pure.
      tier 0 Routine <20 | 1 Alert 20-40 | 2 Targeted 40-60 | 3 Lockdown 60-80 | 4 Hunt >=80
    A tier is entered at its threshold and only left when HEAT drops ASE_HEAT_HYST below it.

    Params:  0 _heat <NUMBER>  1 _tier <NUMBER> current tier (default 0 = no hysteresis memory)
    Returns: <NUMBER> new tier 0..4
*/

params ["_heat", ["_tier", 0]];

private _up = ASE_HEAT_TIERS;
private _t = (round _tier max 0) min 4;
while { _t < 4 && { _heat >= _up select _t } } do { _t = _t + 1 };
while { _t > 0 && { _heat < (_up select (_t - 1)) - ASE_HEAT_HYST } } do { _t = _t - 1 };
_t
