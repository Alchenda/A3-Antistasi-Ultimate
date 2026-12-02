#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_patrolScale
    Scales a patrol count by the published performance multiplier (A3U_ASE_fnc_perfPublish), on any
    machine. Used by the upstream hooks in fn_reinforcementsAI (road patrol cap) and
    fn_location_createPatrols (base patrols), and by ASE's own detachments.
      - ASE or perfPatrols off: the count unchanged.
      - Otherwise round(count x multiplier), at least 1 if the count was at least 1.
      - _cap: if true, also at most A3U_ASE_maxAmbientPatrols (the road patrol hard cap).

    Params:  0 _count <NUMBER>  1 _cap <BOOL> default false
    Returns: <NUMBER>
*/

params [["_count", 0, [0]], ["_cap", false, [false]]];
if (!ASE_FLAG("A3U_ASE_perfPatrols")) exitWith { _count };
private _mul = missionNamespace getVariable ["A3U_ASE_patrolMul", 1];
private _n = (round (_count * _mul)) max (1 min _count);
if (_cap) then { _n = _n min (missionNamespace getVariable ["A3U_ASE_maxAmbientPatrols", 8]) };
_n
