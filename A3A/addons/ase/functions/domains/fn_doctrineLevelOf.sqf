#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_doctrineLevelOf
    Doctrine level 0..3 for a domain score, with hysteresis (DESIGN.md 5.6): a level is entered at
    ASE_DOCTRINE_T (25 / 50 / 75) and left only below its threshold minus A3U_ASE_doctrineHyst.

    Params:  0 _score <NUMBER>  1 _level <NUMBER> current level
    Returns: <NUMBER> new level
*/

params ["_score", ["_level", 0]];
private _t = ASE_DOCTRINE_T;
private _hyst = missionNamespace getVariable ["A3U_ASE_doctrineHyst", 10];
while { _level < 3 && { _score >= (_t select _level) } } do { _level = _level + 1 };
while { _level > 0 && { _score < (_t select (_level - 1)) - _hyst } } do { _level = _level - 1 };
_level
