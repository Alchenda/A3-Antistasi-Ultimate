#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
Maintainer: Antistasi Ultimate
    The leader's decision: turns a situation (A3A_fnc_tacAssess) into ONE tactic.

    Every candidate tactic gets a utility score from the situation and the group's personality;
    the best one wins. Three things keep the result readable instead of twitchy:
      - commitment: a tactic is held for A3U_brain_commitTime unless something forces a rethink
        (armour or aircraft turn up, the group breaks, the tactic reports itself finished);
      - inertia: the tactic in progress gets a small bonus;
      - fuzz: a little noise on every score, so the "best" answer is not always the one chosen
        and two similar squads do not mirror each other.

    Tactics: HOLD, SUPPRESS, FLANK, ASSAULT, AMBUSH, HIDE, WITHDRAW (in contact),
             SEARCH, REINFORCE (no known enemy), VEHICLE (mounted leader).

    The shape constants below are deliberately not tunables; tilt the outcome with the
    A3U_brain_bias<TACTIC> knobs and the personality values in fn_initVarUltimate.sqf.

Arguments:
    0: <GROUP>
    1: <HASHMAP> situation from A3A_fnc_tacAssess
    2: <STRING>  tactic currently in progress ("" for none)
    3: <NUMBER>  seconds the current tactic has been running
    4: <BOOL>    the current tactic reported itself finished

Return Value:
    <STRING> the tactic to run

Scope: Any
Environment: Any
Public: No

Example: private _tactic = [_group, _sit, _tactic, time - _since, _done] call A3A_fnc_tacSelect;
*/

params ["_group", "_sit", ["_current", ""], ["_elapsed", 1e6], ["_done", false]];

// Answering a contact report (on foot or mounted): keep closing until the reported fight is near.
// The assessment drops the report the moment the group itself comes under fire.
if (_sit get "reinforcing" && {(_sit get "dist") > (missionNamespace getVariable ["A3U_radio_reinforceStandoff", 150])}) exitWith {"REINFORCE"};

if (_sit get "vehicleMode") exitWith {"VEHICLE"};

if ((_sit get "enemyCount") == 0) exitWith {
    if (_sit get "reinforcing") exitWith {"REINFORCE"};
    if (_sit get "unknown") exitWith {"HOLD"};          // shot at by someone we cannot place: get into cover
    "SEARCH"
};

private _traits = [_group] call A3A_fnc_tacTraits;
private _aggr = _traits get "aggression";
private _disc = _traits get "discipline";
private _role = _sit get "role";
private _garrison = _role isEqualTo "GARRISON";
private _now = time;

private _dist = _sit get "dist";
private _ratio = _sit get "ratio";
private _conf = _sit get "conf";
private _near = _dist < (missionNamespace getVariable ["A3U_brain_nearDist", 80]);
private _far = _dist > (missionNamespace getVariable ["A3U_brain_farDist", 250]);
private _mid = !_near && {!_far};
private _adv = linearConversion [0.6, 2.2, _ratio, 0, 1, true];         // 0 = outmatched, 1 = we clearly have the numbers

private _armorNear = !isNull (_sit get "armor") && {(_sit get "armorDist") < 500};
private _armorThreat = _armorNear && {!(_sit get "haveAT")};             // armour we cannot hurt
private _airThreat = !isNull (_sit get "air") && {(_sit get "airDist") < 600};
private _confBreak = missionNamespace getVariable ["A3U_withdraw_confThreshold", 0.2];
private _broken = _conf < _confBreak
    || {_ratio < 0.3 && {_sit get "underFire"}}
    || {(_sit get "losses") > 0.65 && {_conf < 0.5}};

// A garrison standing on its own ground has nowhere better to go; it holds (the existing
// surrender / flee logic still applies to it).
private _canWithdraw = _now >= (_group getVariable ["A3A_tacNoWithdrawUntil", 0])
    && {!(_garrison && {(_sit get "homeDist") < 40})};
private _outsideLeash = (_sit get "threatHomeDist") > (_sit get "leash");

// --- Commitment -----------------------------------------------------------------------------
private _interrupt = _done
    || {_current in ["", "SEARCH", "REINFORCE", "VEHICLE"]}
    || {(_armorNear || {_airThreat}) && {!(_current in ["HIDE", "WITHDRAW"])}}
    || {_broken && {_canWithdraw} && {_current isNotEqualTo "WITHDRAW"}}
    || {_current isEqualTo "HIDE" && {!_armorNear} && {!_airThreat} && {_ratio >= 0.4}};

if (!_interrupt && {_elapsed < (missionNamespace getVariable ["A3U_brain_commitTime", 25])}) exitWith {_current};

// --- Scores ---------------------------------------------------------------------------------
private _fuzz = missionNamespace getVariable ["A3U_brain_fuzz", 0.2];
private _inertia = missionNamespace getVariable ["A3U_brain_inertia", 0.15];
private _best = "HOLD";
private _bestScore = -1e6;

private _fnc_offer = {
    params ["_name", "_score"];
    if (_score <= -1) exitWith {};                      // not available in this situation
    _score = _score + (missionNamespace getVariable ["A3U_brain_bias" + _name, 0]) + (random _fuzz) - (_fuzz / 2);
    if (_name isEqualTo _current && {!_done}) then {_score = _score + _inertia};
    if (_score > _bestScore) then {_bestScore = _score; _best = _name};
};

// HOLD: fight from cover where we stand. The garrison default.
["HOLD",
    0.45
    + ([0, 0.35] select _garrison)
    + (1 - _aggr) * 0.2
    + ([0, 0.15] select _far)
    + ([0, 0.1] select ((_sit get "buildingsNear") > 0))
    - ([_adv * 0.2, 0] select _garrison)
    + ([0, 0.4] select (_now < (_group getVariable ["A3A_tacNoWithdrawUntil", 0])))
] call _fnc_offer;

// SUPPRESS: win the firefight from a distance before anything else.
["SUPPRESS",
    if (_dist > 550) then {-1} else {
        0.35
        + ([0, 0.2] select (_sit get "haveMG"))
        + ([0, 0.15] select (_sit get "visible"))
        + ([0, 0.2] select _mid)
        + ([0, 0.1] select _far)
        - ([0, 0.3] select _near)
        + ([0, 0.1] select (_sit get "enemyInBuilding"))
    }
] call _fnc_offer;

// FLANK: fix them with fire, send the riflemen round the side.
["FLANK",
    if ((_sit get "moveCount") < (missionNamespace getVariable ["A3U_brain_flankMinUnits", 2])
        || {_now < (_group getVariable ["A3A_tacNoFlankUntil", 0])}
        || {_outsideLeash}
        || {_dist < 40}
        || {_dist > 400}) then {-1} else {
        0.2
        + _aggr * 0.35
        + _adv * 0.25
        + ([0, 0.2] select _mid)
        + (_conf - 0.5) * 0.4
        - ([0, 0.35] select _garrison)
    }
] call _fnc_offer;

// ASSAULT: close with them by bounds (or clear the building they are in).
["ASSAULT",
    if (_now < (_group getVariable ["A3A_tacNoAssaultUntil", 0]) || {_outsideLeash} || {_dist > 350}) then {-1} else {
        0.1
        + _aggr * 0.4
        + _adv * 0.45
        + ([0, 0.3] select _near)
        + (_conf - 0.5) * 0.4
        - ([0, 0.5] select _far)
        - ([0, 0.3] select _garrison)
        + ([0, 0.2] select (_role isEqualTo "ATTACK"))
    }
] call _fnc_offer;

// AMBUSH: they have not engaged us yet. Hold fire, let them come, open up together.
["AMBUSH",
    if (!(_sit get "initiative") || {_dist < 60}) then {-1} else {
        0.65
        + _disc * 0.3
        + ([0, 0.15] select (_sit get "night"))
        + ([0, 0.1] select _garrison)
        + ([-0.2, 0.1] select (_dist > 120))
    }
] call _fnc_offer;

// HIDE: armour or aircraft. Everybody breaks line of sight; the men with a launcher that can
// hurt it go hunting (A3A_fnc_tacHide). Without such a launcher it is the only sane answer.
["HIDE",
    call {
        if (_armorThreat) exitWith {1.6};
        if (_airThreat) exitWith {1.2};
        if (_armorNear) exitWith {1.3};
        if (_ratio < 0.4) exitWith {0.55};
        -1
    }
] call _fnc_offer;

// WITHDRAW: broken or hopelessly outmatched. Smoke and fall back by bounds.
["WITHDRAW",
    if (!_canWithdraw) then {-1} else {
        private _s = ([0, 1.2] select (_conf < _confBreak))
            + ([0, 0.5] select (_ratio < 0.35))
            + ([0, 0.4] select ((_sit get "losses") > 0.6))
            + ([0, 0.5] select (_armorThreat && {_near}))
            - ([0, 0.1] select _garrison)
            - _aggr * 0.2;
        if (_s <= 0.3) then {-1} else {_s}
    }
] call _fnc_offer;

_best
