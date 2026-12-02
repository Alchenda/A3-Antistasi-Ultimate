#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_doctrinePublish
    Broadcasts the doctrine levels that spawn-side code needs (D-52), because locations and convoys
    spawn on headless clients too:
      A3U_ASE_doctrinePub  HASHMAP marker -> [air, logistics, base, coin, asym] for every marker of a
                           region with any level > 0, plus "#global" -> the global levels.
    Sent only when the content changes. Also refreshes the lockdown list (COIN L3 shares it).
    With the domains flag off the map is published empty.
*/

if (!ASE_READY) exitWith {};
if (canSuspend) exitWith { isNil { call A3U_ASE_fnc_doctrinePublish } };   // atomic, as publishLockdown
private _pub = createHashMap;
if (ASE_FLAG("A3U_ASE_domains")) then {
    {
        private _lv = _y get "doctrine";
        if ((_lv findIf { _x > 0 }) != -1) then {
            private _copy = +_lv;
            { _pub set [_x, _copy] } forEach (_y get "markers");
        };
    } forEach (ASE_STATE get "regions");
    // roadblocks created after init are not in a region's marker list
    {
        if !(_x in _pub) then {
            private _r = (ASE_STATE get "regions") getOrDefault [[_x] call A3U_ASE_fnc_regionOf, createHashMap];
            private _lv = _r getOrDefault ["doctrine", [0, 0, 0, 0, 0]];
            if ((_lv findIf { _x > 0 }) != -1) then { _pub set [_x, +_lv] };
        };
    } forEach (missionNamespace getVariable ["controlsX", []]);
    private _g = ASE_STATE get "globalDoctrine";
    if ((_g findIf { _x > 0 }) != -1) then { _pub set ["#global", +_g] };
};

private _old = missionNamespace getVariable ["A3U_ASE_doctrineSent", createHashMap];   // server-only copy (D-57)
private _same = (count _old == count _pub) && { (keys _pub) findIf { !(_x in _old) || { (_old get _x) isNotEqualTo (_pub get _x) } } == -1 };
if (!_same) then {
    A3U_ASE_doctrineSent = +_pub;
    A3U_ASE_doctrinePub = _pub;
    publicVariable "A3U_ASE_doctrinePub";
    ASE_LOG_1("ASE doctrine published for %1 markers",count _pub);
};
call A3U_ASE_fnc_publishLockdown;
