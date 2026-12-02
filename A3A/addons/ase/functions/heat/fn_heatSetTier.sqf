#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_heatSetTier
    Applies a region's HEAT tier change and its side effects. Server only.
      - raises ASE_EVENT_HEATTIER [regionId, oldTier, newTier]
      - republishes the lockdown marker list when tier 3 is crossed (A3U_ASE_fnc_publishLockdown)
      - optional player hint (A3U_ASE_heatNotify) on a rise
      - optional aggression pulse (A3U_ASE_heatFeedsAggression) when a rise reaches tier >= 3,
        credited to the side whose incident caused it

    Params:  0 _regionId <STRING>  1 _newTier <NUMBER>  2 _side <SIDE> optional, sideUnknown = decay
    Returns: <BOOL> true if the tier changed
*/

params ["_regionId", "_newTier", ["_side", sideUnknown]];

private _region = (ASE_STATE get "regions") getOrDefault [_regionId, createHashMap];
private _old = _region getOrDefault ["tier", 0];
if (_old == _newTier || { count _region == 0 }) exitWith { false };
_region set ["tier", _newTier];

private _names = ASE_TIER_NAMES;
private _oldName = _names select _old;
private _newName = _names select _newTier;
Info_4("ASE HEAT: region %1 tier %2 -> %3 (heat %4)",_regionId,_oldName,_newName,(_region get "heat") toFixed 1);
[ASE_EVENT_HEATTIER, [_regionId, _old, _newTier]] call A3U_ASE_fnc_raise;

if ((_old >= 3) isNotEqualTo (_newTier >= 3)) then { call A3U_ASE_fnc_publishLockdown };

if (_newTier > _old) then {
    if (missionNamespace getVariable ["A3U_ASE_heatNotify", false]) then {
        private _place = [_regionId] call A3A_fnc_localizar;
        ["Enemy security", format ["Enemy security around %1 raised to %2.", _place, _newName]] remoteExec ["A3A_fnc_customHint", 0];
    };
    if (_newTier >= 3 && { _side in [Occupants, Invaders] } && { missionNamespace getVariable ["A3U_ASE_heatFeedsAggression", false] }) then {
        [_side, 5, 45] call A3A_fnc_addAggression;
    };
};
true
