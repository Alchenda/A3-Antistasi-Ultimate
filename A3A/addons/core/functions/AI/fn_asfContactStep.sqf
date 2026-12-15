/*
Author: Antistasi Ultimate
    One step of the enemy fighter's contact with the aircraft it hunts: how long it has gone without
    seeing it. Pure: no game state is read, so the self-test can drive it with made-up numbers.

    The fighter has contact when nothing solid is in the way and the aircraft is either above the ground
    clutter (its radar sees it) or close enough to be seen by eye. Any moment of contact resets the count.

Arguments:
    0: <SCALAR> Seconds without contact so far
    1: <SCALAR> Seconds since the last step
    2: <BOOL> Terrain blocks the line of sight
    3: <SCALAR> Hunted aircraft's height above ground (m)
    4: <SCALAR> Range between the two (m)
    5: <SCALAR> Ground clutter height: at or below it the radar cannot see the aircraft (m)
    6: <SCALAR> Visual range: inside it height does not matter (m)

Return Value:
    <SCALAR> Seconds without contact after this step (0 = in contact)

Scope: Any
Environment: Any
Public: No

Example:
    _lostFor = [_lostFor, _dt, _blocked, _agl, _dist, 70, 1500] call A3A_fnc_asfContactStep;
*/
params ["_lostFor", "_dt", "_blocked", "_agl", "_dist", "_altMin", "_visual"];

if (!_blocked && { _agl > _altMin || { _dist <= _visual } }) exitWith { 0 };
_lostFor + _dt
