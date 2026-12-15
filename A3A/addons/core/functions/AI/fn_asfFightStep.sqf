/*
Author: Antistasi Ultimate
    One decision of the enemy fighter's fight (A3A_fnc_asfFight): given the state it is in and what is
    true right now, which state comes next. Pure: no game state is read, so the self-test can drive it
    with made-up numbers.

    States:
      INGRESS   closing on the aircraft at full speed (also how it comes back in after EXTEND or SEARCH)
      LONGSHOT  inside radar missile range with a radar shot available: nose on, building the lock
      MERGE     the close fight: heat seekers and guns
      EXTEND    running straight out after a pass - the hunted pilot's window to hide, run or shoot back
      SEARCH    it has lost sight of the aircraft and is looking where it last saw it
      RTB       the fight is over (see the reason); the fighter goes home

    Reasons returned with a change of state:
      to RTB:    "DAMAGED", "EVADED" (lost for too long), "TIME" (out of fuel/time), "WINCHESTER" (out of missiles)
      to SEARCH: "LOST"        to INGRESS: "FOUND", "REENGAGE", "SEPARATED"
      to EXTEND: "PASS", "MERGETIME"        to LONGSHOT / MERGE: "RANGE"

Arguments:
    0: <STRING> Current state
    1: <SCALAR> Seconds spent in it
    2: <ARRAY> What is true now:
        0: <SCALAR> Range to the hunted aircraft (m)
        1: <BOOL> Since entering MERGE the fighter has been inside the pass range
        2: <BOOL> The range is opening
        3: <SCALAR> Seconds without contact (A3A_fnc_asfContactStep)
        4: <SCALAR> Missiles left; -1 = not counted (guns only from the start, or fire control off)
        5: <SCALAR> Seconds since the fight began
        6: <SCALAR> Fighter's damage 0..1
        7: <BOOL> A radar shot is possible (radar missiles left and the aircraft is a valid radar target)
    3: <ARRAY> Rules:
        0: <SCALAR> Radar missile maximum range (m)
        1: <SCALAR> Merge range: inside it the close fight starts (m)
        2: <SCALAR> Pass range: having been inside it and opening again is a pass (m)
        3: <SCALAR> Longest stay in MERGE before extending anyway (s)
        4: <SCALAR> EXTEND ends at this range (m)
        5: <SCALAR> ... or after this long (s)
        6: <SCALAR> Fight time budget (s), 0 = none
        7: <SCALAR> Damage at which it breaks off, 0 = never
        8: <SCALAR> Seconds without contact before it starts searching, 0 = never
        9: <SCALAR> Seconds without contact before it gives up, 0 = never

Return Value:
    <ARRAY> [next state, reason ("" when the state does not change)]

Scope: Any
Environment: Any
Public: No

Example:
    ([_state, _stateTime, _facts, _rules] call A3A_fnc_asfFightStep) params ["_next", "_reason"];
*/
params ["_state", "_stateTime", "_facts", "_rules"];
_facts params ["_dist", "_wasInside", "_opening", "_lostFor", "_missiles", "_fightTime", "_hurt", "_radarOK"];
_rules params ["_radarMax", "_mergeRange", "_passRange", "_mergeTime", "_extendDist", "_extendTime", "_fightBudget", "_breakDamage", "_searchAfter", "_loseTime"];

if (_state == "RTB") exitWith { ["RTB", ""] };

// Reasons to go home, whatever it is doing.
if (_breakDamage > 0 && { _hurt >= _breakDamage }) exitWith { ["RTB", "DAMAGED"] };
if (_loseTime > 0 && { _lostFor >= _loseTime }) exitWith { ["RTB", "EVADED"] };
// Out of time or missiles: a pass already begun is finished first.
if (_state != "MERGE" && { _fightBudget > 0 } && { _fightTime >= _fightBudget }) exitWith { ["RTB", "TIME"] };
if (_state != "MERGE" && { _missiles == 0 }) exitWith { ["RTB", "WINCHESTER"] };

if (_state == "SEARCH") exitWith {
    if (_lostFor <= 0) then { ["INGRESS", "FOUND"] } else { ["SEARCH", ""] }
};
// Losing sight: it keeps running out if it was extending, otherwise it goes looking.
if (_state != "EXTEND" && { _searchAfter > 0 } && { _lostFor >= _searchAfter }) exitWith { ["SEARCH", "LOST"] };

switch (_state) do {
    case "INGRESS": {
        if (_dist <= _mergeRange) exitWith { ["MERGE", "RANGE"] };
        if (_radarOK && { _dist <= _radarMax }) exitWith { ["LONGSHOT", "RANGE"] };
        ["INGRESS", ""]
    };
    case "LONGSHOT": {
        if (_dist <= _mergeRange) exitWith { ["MERGE", "RANGE"] };
        if (!_radarOK || { _dist > _radarMax }) exitWith { ["INGRESS", "RANGE"] };
        ["LONGSHOT", ""]
    };
    case "MERGE": {
        private _pass = _wasInside && { _opening } && { _dist > _passRange };
        if (_pass || { _stateTime >= _mergeTime }) exitWith {
            if (_fightBudget > 0 && { _fightTime >= _fightBudget }) exitWith { ["RTB", "TIME"] };
            if (_missiles == 0) exitWith { ["RTB", "WINCHESTER"] };
            ["EXTEND", ["MERGETIME", "PASS"] select _pass]
        };
        // The aircraft got clean away from the close fight: come back in (and into radar range).
        if (_dist > _mergeRange * 1.5) exitWith { ["INGRESS", "SEPARATED"] };
        ["MERGE", ""]
    };
    case "EXTEND": {
        if (_dist >= _extendDist || { _stateTime >= _extendTime }) exitWith { ["INGRESS", "REENGAGE"] };
        ["EXTEND", ""]
    };
    default { ["INGRESS", ""] };
}
