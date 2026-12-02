#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_onQuietKill
    Server side of a quiet kill (DESIGN.md 5.2). Sent by the fn_enemyUnitKilledEH ASE hook from the
    victim's owner after it skipped AIreactOnKill, the aggression bump, the city-support change and
    the captive strip.

    - Tags the body (A3U_ASE_quiet) so the delayed A3U_ASE_fnc_onEntityKilled pass ignores it:
      no KILL_INF, no ambush or base-assault count.
    - Tracks the body: [body, side, pos, killTime, killer, deferred] where deferred is what the
      upstream handler would have applied: [aggression amount, aggression minutes, citySupport].
    - Raises QUIET_KILL (HEAT base 0.4 = KILL_INF x0.2; value 0, never dispatched).

    Params: 0 _victim <OBJECT>  1 _killer <OBJECT>  2 _side <SIDE> victim side
*/

params ["_victim", "_killer", "_side"];
if (!isServer) exitWith { _this remoteExecCall ["A3U_ASE_fnc_onQuietKill", 2] };
if (!ASE_READY || { isNull _victim }) exitWith {};

_victim setVariable ["A3U_ASE_quiet", true];
private _pos = getPosATL _victim;
private _bodies = ASE_STATE get "bodies";
_bodies pushBack [_victim, _side, _pos, serverTime, _killer, [0.5, 45, true]];
if (count _bodies > ASE_BODY_CAP) then {
    // the oldest body is forgotten, i.e. never found (as if the GC had removed it)
    [_bodies deleteAt 0, objNull] call A3U_ASE_fnc_bodyResolve;
};

["QUIET_KILL", _pos, _side, 1, "quietKill", false] call A3U_ASE_fnc_reportIncident;
ASE_LOG_2("ASE stealth: quiet kill at %1 (%2 bodies tracked)",_pos,count _bodies);
