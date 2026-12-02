#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_perfPublish
    Publishes A3U_ASE_patrolMul for the current performance tier (FULL 1, REDUCED 0.6, DYNAMIC 0.3),
    only when it changes (server-side copy, D-57). Locations spawn on headless clients too.
*/

if (!ASE_READY) exitWith {};
private _mul = [1, 0.6, 0.3] select ((ASE_STATE get "fps") select 2);
if (_mul isEqualTo (missionNamespace getVariable ["A3U_ASE_patrolMulSent", 1])) exitWith {};
A3U_ASE_patrolMulSent = _mul;
A3U_ASE_patrolMul = _mul;
publicVariable "A3U_ASE_patrolMul";
