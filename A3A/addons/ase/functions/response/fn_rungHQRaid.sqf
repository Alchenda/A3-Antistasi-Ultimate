#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_rungHQRaid
    Ladder rung 5, HQ raid (DESIGN.md 5.3, D-6). Instantaneous, server only.
    ASE never spawns an HQ attack itself: it sets the upstream HQ knowledge A3A_curHQInfoOcc/Inv
    to 1, which makes upstream fn_findAttackTargets offer "Synd_HQ" to chooseAttack. Upstream keeps
    owning bigAttackInProgress, attack resources and the timing; relocating the HQ resets the
    knowledge exactly as before. One raid per side per ASE_RUNG_COOLDOWN select 5 seconds.

    Only called when the planner found it legal (tier 4 region, HQ inside the side's search circle).

    Params:  0 _record <ARRAY> incident record
    Returns: <BOOL> true
*/

params ["_record"];
_record params ["", "_type", "", "_side", "", "", "_regionId"];

private _state = ASE_STATE;
private _key = ["occ", "inv"] select (_side == Invaders);
private _var = ["A3A_curHQInfoOcc", "A3A_curHQInfoInv"] select (_side == Invaders);
private _old = missionNamespace getVariable [_var, 0];
missionNamespace setVariable [_var, _old max 1];
(_state get "hqRaidAt") set [_key, serverTime + (ASE_RUNG_COOLDOWN select 5)];

private _id = (_state get "responseCount") + 1;
_state set ["responseCount", _id];
private _entry = [_id, 5, _regionId, _side, _record select 2, "HQKNOWLEDGE", serverTime];
Info_5("ASE response #%1: rung 5 (HQ raid) for %2 in region %3 - %4 HQ knowledge %5 -> 1",_id,_type,_regionId,_side,_old toFixed 2);
[ASE_EVENT_RESPONSE, [_entry, true]] call A3U_ASE_fnc_raise;
true
