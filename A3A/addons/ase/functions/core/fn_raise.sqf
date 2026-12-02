#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_raise
    Raises an ASE event on the server from any machine (event bus entry point).
    On the server it is a local CBA event; on a headless client / player it is forwarded with
    A3A_fnc_triggerServerEvent, so groups owned by an HC can report without assuming locality.

    Params: 0 event name <STRING> (ASE_EVENT_*), 1 arguments <ARRAY>
    Example: [ASE_EVENT_INCIDENT, [_type, _pos, _side, _severity, _value, "", "test", []]] call A3U_ASE_fnc_raise;
*/

params [["_event", "", [""]], ["_args", [], [[]]]];

if (_event isEqualTo "" || { !ASE_MASTER }) exitWith {};

if (isServer) then {
    [_event, _args] call FUNCMAIN(triggerLocalEvent);
} else {
    [_event, _args] call FUNCMAIN(triggerServerEvent);
};
