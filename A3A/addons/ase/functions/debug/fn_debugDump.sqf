#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_debugDump
    Dev tool: dumps the full ASE server state to the server RPT and returns it as text.
    Debug console (any machine, LOCAL EXEC):   [] remoteExec ["A3U_ASE_fnc_debugDump", 2];
      -> full dump in the server RPT ("[ASE dump]" lines) and a hint on the calling client.
    Debug console SERVER EXEC:                 call A3U_ASE_fnc_debugDump   (RPT only)

    Params: 0 _regionFilter <STRING> optional region id; "" = all regions
    Returns: <STRING> the dump (newline separated)
*/

params [["_regionFilter", "", [""]]];

if (!isServer) exitWith { "ASE debugDump: run with SERVER EXEC" };

private _lines = [];
private _flags = ["A3U_ASE_ladder", "A3U_ASE_domains", "A3U_ASE_budgets", "A3U_ASE_heat", "A3U_ASE_stealth", "A3U_ASE_police", "A3U_ASE_perfPatrols", "A3U_ASE_autoQRF", "A3U_ASE_llm"];

_lines pushBack format ["=== ASE state dump @ serverTime %1 ===", round serverTime];
_lines pushBack format ["master=%1 debug=%2 ready=%3", ASE_MASTER, ASE_DEBUG, ASE_READY];
_lines pushBack ("flags: " + ((_flags apply { format ["%1=%2", _x select [8], missionNamespace getVariable [_x, false]] }) joinString " "));

if (!isNil "A3U_ASE_preservedBlob") then { _lines pushBack "WARNING: unreadable saved ASE data is being preserved; this session's state will not be saved" };

if (!ASE_READY) exitWith {
    _lines pushBack "state not initialised (master off or before SERVER_INIT_DONE)";
    { diag_log text ("[ASE dump] " + _x) } forEach _lines;
    private _text = _lines joinString endl;
    if (isRemoteExecuted) then { [_text] remoteExec ["hintSilent", remoteExecutedOwner] };
    _text
};

private _state = ASE_STATE;
_lines pushBack format ["schema=%1 world=%2 regions=%3 markers=%4 wStart=%5",
    _state get "schemaVersion", _state get "worldName", count (_state get "regions"), count (_state get "markerRegion"), _state get "wStart"];
private _llmS = _state getOrDefault ["llm", createHashMap];
_lines pushBack format ["llm: ready %1 | calls last hour %2 | pending %3 | last decision %4",
    missionNamespace getVariable ["A3U_ASE_llmReady", "not probed"], count ((_llmS getOrDefault ["calls", []]) select { _x > serverTime - 3600 }),
    keys (_llmS getOrDefault ["pending", createHashMap]), _llmS getOrDefault ["lastDecision", []]];
private _fpsS = _state getOrDefault ["fps", [0, createHashMap, 0, 0, 0]];
_lines pushBack format ["perf: tier %1 (%2) effective fps %3 server %4 HCs %5 | patrol mul %6 | auto-QRF cooldowns %7",
    _fpsS select 2, ["FULL", "REDUCED", "DYNAMIC"] select (_fpsS select 2), (_fpsS select 4) toFixed 1, (_fpsS select 0) toFixed 1,
    (_fpsS select 1) apply { [_x, (_y select 0) toFixed 1] }, missionNamespace getVariable ["A3U_ASE_patrolMul", 1],
    (keys (_state getOrDefault ["baseQRF", createHashMap])) select { ((_state get "baseQRF") get _x) > serverTime }];
_lines pushBack format ["globalDomains [air log base coin asym]=%1 globalDoctrine=%2 | doctrine published for %3 markers | detachments %4 | effect cooldowns %5",
    (_state get "globalDomains") apply { round _x }, _state get "globalDoctrine", count (missionNamespace getVariable ["A3U_ASE_doctrinePub", createHashMap]),
    (missionNamespace getVariable ["A3U_ASE_extraGroups", createHashMap]) apply { [_x, count _y] },
    (keys (_state getOrDefault ["doctrineCd", createHashMap])) select { ((_state get "doctrineCd") get _x) > serverTime }];
{ _lines pushBack format ["hqSearch %1: centre=%2 radius=%3 weight=%4", _x, _y select 0, round (_y select 1), (_y select 2) toFixed 2] } forEach (_state get "hqSearch");
_lines pushBack format ["HQ knowledge occ=%1 inv=%2 (1 = HQ attackable) | Synd_HQ at %3 | hqRaid ready at %4 | lockdown markers %5",
    (missionNamespace getVariable ["A3A_curHQInfoOcc", 0]) toFixed 3, (missionNamespace getVariable ["A3A_curHQInfoInv", 0]) toFixed 3,
    (markerPos "Synd_HQ") apply { round _x }, _state getOrDefault ["hqRaidAt", createHashMap], count (missionNamespace getVariable ["A3U_ASE_lockdownMarkers", []])];

{
    if (_regionFilter isNotEqualTo "" && { _x isNotEqualTo _regionFilter }) then { continue };
    private _r = _y;
    private _cool = (keys (_r get "cooldowns")) apply { format ["%1:%2s", _x, round (((_r get "cooldowns") get _x) - serverTime) max 0] };
    _lines pushBack format ["-- region %1 (%2 markers) heat=%3 tier=%9 budget[occ inv]=%4 domains=%5 doctrine=%6 baseDamage=%7 cooldowns=%8",
        _x, count (_r get "markers"), (_r get "heat") toFixed 1,
        format ["%1 cap %2 inc/min %3 weight %4", (_r get "budget") apply { round _x }, (_r getOrDefault ["budgetCap", [0, 0]]) apply { round _x }, (_r getOrDefault ["budgetIncome", [0, 0]]) apply { _x toFixed 1 }, _r getOrDefault ["budgetWeight", [0, 0]]],
        (_r get "domains") apply { round _x }, _r get "doctrine", count (_r get "baseDamage"), _cool, _r getOrDefault ["tier", 0]];
} forEach (_state get "regions");

private _inc = _state get "incidents";
_lines pushBack format ["incidents (buffered %1) last 5:", count _inc];
{ _lines pushBack format ["   %1", _x] } forEach (_inc select [(count _inc - 5) max 0, 5]);
_lines pushBack format ["tracked bodies: %1 (found %2 never found %3) | police sweeps judged %4", count (_state get "bodies"), _state getOrDefault ["bodiesFound", 0], _state getOrDefault ["bodiesLost", 0], _state getOrDefault ["policeSweeps", createHashMap]];
{ _lines pushBack format ["   body %1 side %2 at %3 age %4 s", typeOf (_x select 0), _x select 1, (_x select 2) apply { round _x }, round (serverTime - (_x select 3))] } forEach (_state get "bodies");
_lines pushBack format ["active responses (%1):", count (_state get "activeResponses")];
{ _lines pushBack format ["   %1", _x] } forEach (_state get "activeResponses");
_lines pushBack "=== end ASE dump ===";

{ diag_log text ("[ASE dump] " + _x) } forEach _lines;
private _text = _lines joinString endl;
if (isRemoteExecuted) then { [_text] remoteExec ["hintSilent", remoteExecutedOwner] };
_text
