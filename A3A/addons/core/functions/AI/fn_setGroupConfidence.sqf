#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    Single source of truth for WRITING group "confidence" (morale under fire), 0.0 .. 1.0.
    The read/recover counterpart is A3A_fnc_groupConfidence.

    Why this exists (headless-client correctness): the confidence state vars
    (A3A_groupConfidence / A3A_confStamp) are group-LOCAL and non-public. They are
    decayed where the group is LOCAL - on a headless client for HC-owned groups
    (A3A_fnc_reactSuppression / A3A_fnc_AIreactOnKill run via the unit's local EHs).
    But A3A_fnc_moraleContagion runs on the SERVER and must READ every group's
    confidence to diffuse morale between neighbours. Without a mirror, the server's
    copy of an HC-owned group's confidence is never updated and reads as the 1.0
    default, so contagion silently does nothing for HC groups and feeds phantom
    "fully confident" values into the diffusion of server-local neighbours.

    This setter writes the vars locally (where the group is owned, so the local AI
    readers see them) and, when running on a headless client, mirrors the same
    {value, stamp} to the SERVER so the contagion loop reads a correct value. Mission
    time is MP-synchronised, so the server's lazy time-based recovery stays consistent
    with the owner's between mirrors - we only need to sync on an actual change, not
    continuously.

    Arguments:
        0: _group <GROUP>
        1: _conf  <NUMBER> new confidence 0.0 .. 1.0 (clamped)
        2: _stamp <NUMBER> (optional) mission time the value is as-of; defaults to current time

    Return Value:
        <NIL>

    Scope: Server or Headless Client (wherever the group is local)
    Environment: Any
    Public: No (also remoteExec'd owner<->server for the HC mirror)
*/

params ["_group", "_conf", ["_stamp", -1]];
if (isNull _group) exitWith {};
if (_stamp < 0) then { _stamp = time };
_conf = (_conf max 0) min 1;

_group setVariable ["A3A_groupConfidence", _conf];
_group setVariable ["A3A_confStamp", _stamp];

// Mirror to the server (machine 2) so the server-side morale contagion loop can read a
// correct value for groups owned by a headless client. Pass the ORIGINAL stamp so the
// server recovers from the right instant rather than from remoteExec arrival time.
if (!isServer) then {
    [_group, _conf, _stamp] remoteExec ["A3A_fnc_setGroupConfidence", 2];
};
