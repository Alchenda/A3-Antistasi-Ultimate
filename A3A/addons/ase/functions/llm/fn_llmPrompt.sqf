#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_llmPrompt
    The user message for the advisor: a JSON summary of the region and the deterministic options.
    Contains only game state (no player names or chat). Option ids are "r<rung>".

    Params:  0 _record <ARRAY> incident  1 _options <ARRAY> [[rung, cost], ...]  2 _default <NUMBER> rung
    Returns: <STRING> JSON
*/

params ["_record", "_options", "_default"];
_record params ["", "_type", "_pos", "_side", "_sev", "", "_regionId"];
private _state = ASE_STATE;
private _region = (_state get "regions") getOrDefault [_regionId, createHashMap];
private _names = ["none", "police patrol", "light patrol (1 vehicle)", "heavy QRF (2 vehicles)", "combined arms (3 vehicles and artillery)"];
private _now = serverTime;
private _recent = { _x select 3 == _side && { (_x select 2) distance2D _pos < 1000 } && { (_x select 0) > _now - 1800 } } count (_state get "incidents");
private _budget = ((_region getOrDefault ["budget", [0, 0]]) select ([0, 1] select (_side == Invaders))) max 0;
private _pool = missionNamespace getVariable [["A3A_resourcesDefenceInv", "A3A_resourcesDefenceOcc"] select (_side == Occupants), 0];

private _opts = _options apply {
    _x params ["_r", "_c"];
    format ['{"id":"r%1","rung":%1,"action":"%2","cost":%3}', _r, _names select _r, round _c]
};
format ['{"region":"%1","side":"%2","heat":%3,"heatTier":%4,"doctrine":%5,"regionBudget":%6,"defencePool":%7,"incident":{"type":"%8","severity":%9,"recentNearby":%10},"options":[%11],"default":"r%12"}',
    _regionId, ["occupants", "invaders"] select (_side == Invaders), round (_region getOrDefault ["heat", 0]), _region getOrDefault ["tier", 0],
    _region getOrDefault ["doctrine", [0, 0, 0, 0, 0]], round _budget, round _pool, _type, _sev toFixed 2, _recent, _opts joinString ",", _default]
