/*
Author: Antistasi Ultimate
    Client-side air threat display for the crew of a friendly aircraft. One text block low on the screen,
    created on the mission display the first time it is needed and faded out when the threat is over.

    Modes:
      ["TRACK", seeker, clock, elevation, timeToImpact, progress, advice, others]
          A missile is inbound: what it is, where it is coming from, how long until it arrives, what to
          do about it, and how far along the defeat is. Sent about twice a second by A3A_fnc_airMissileTrack.
      ["LOCK", clock, elevation, lock, clutterAltitude]
          An enemy fighter is building a radar lock (A3A_fnc_asfFireControl): where it is, how far the
          lock has got, and what breaks it. Sent about twice a second while the lock is building.
      ["END", reason]
          How that missile ended: beaten (and by what), evaded, or a hit. Also "UNLOCK": the pilot
          broke the fighter's lock before it could shoot.
      ["BANDIT", bearing, km]
          An enemy fighter is hunting this aircraft (A3A_fnc_airThreatCall). Shown as a radio notification.
      ["FIGHTER", what]
          What the fighter hunting this aircraft has just done (A3A_fnc_asfFight): "EXTEND" it is running
          out to set up another pass, "LOST" it has lost sight of the aircraft. Radio notification.
      ["FIGHTER_END", reason]
          The fighter has given up and is going home: "EVADED", "WINCHESTER", "DAMAGED" or "TIME". Sent to
          every rebel player, like the notice for a fighter shot down.

    Tunables: A3U_missileHUD_enabled, A3U_airThreatCall_enabled (fn_initVarUltimate.sqf).
    Player setting: A3U_setting_missileWarning (CBA, ultimate/functions/cba/fn_settings.sqf) hides TRACK / LOCK / END for that player.

Arguments:
    0: <STRING> Mode, then the values listed above

Return Value:
    <NIL>

Scope: Client
Environment: Any
Public: No

Example:
    ["END", "BEAM"] remoteExecCall ["A3A_fnc_airThreatHUD", _players];
*/
#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()

if (!hasInterface) exitWith {};
params [["_mode", "", [""]]];

if (_mode == "BANDIT") exitWith {
    if !(missionNamespace getVariable ["A3U_airThreatCall_enabled", true]) exitWith {};
    params ["", ["_bearing", 0], ["_km", 0]];
    ["RadioIntercepted", [format [localize "STR_A3U_air_bandit", _bearing, _km]]] call BIS_fnc_showNotification;
};
if (_mode == "FIGHTER") exitWith {
    if !(missionNamespace getVariable ["A3U_airThreatCall_enabled", true]) exitWith {};
    params ["", ["_what", "", [""]]];
    private _key = switch (_what) do {
        case "EXTEND": { "STR_A3U_air_fighter_extend" };
        case "LOST": { "STR_A3U_air_fighter_lost" };
        default { "" };
    };
    if (_key != "") then { ["RadioIntercepted", [localize _key]] call BIS_fnc_showNotification };
};
if (_mode == "FIGHTER_END") exitWith {
    params ["", ["_reason", "", [""]]];
    private _key = switch (_reason) do {
        case "WINCHESTER": { "STR_A3U_air_fighter_rtb_winchester" };
        case "DAMAGED": { "STR_A3U_air_fighter_rtb_damaged" };
        case "TIME": { "STR_A3U_air_fighter_rtb_time" };
        default { "STR_A3U_air_fighter_rtb_evaded" };
    };
    ["TaskSucceeded", ["", localize _key]] call BIS_fnc_showNotification;
};

// Server-wide switch, then the player's own choice (Options > Addon Options > [Antistasi Ultimate]).
if !(missionNamespace getVariable ["A3U_missileHUD_enabled", true]) exitWith {};
if !(missionNamespace getVariable ["A3U_setting_missileWarning", true]) exitWith {};

private _text = "";
private _hold = 2;
switch (_mode) do {
    case "TRACK": {
        params ["", "_seeker", "_clock", "_elev", "_tti", "_progress", "_advice", ["_others", 0]];
        private _name = localize (switch (_seeker) do {
            case "RADAR": { "STR_A3U_air_missile_radar" };
            case "IR": { "STR_A3U_air_missile_ir" };
            default { "STR_A3U_air_missile_other" };
        });
        private _where = format [localize "STR_A3U_air_clock", _clock];
        if (_elev > 0) then { _where = _where + " " + localize "STR_A3U_air_high" };
        if (_elev < 0) then { _where = _where + " " + localize "STR_A3U_air_low" };
        private _when = "";
        if (_tti >= 0) then { _when = format ["   %1 s", ceil _tti] };
        private _more = "";
        if (_others > 0) then { _more = "   " + format [localize "STR_A3U_air_more", _others] };

        // Progress as twelve marks, lit from the left.
        private _lit = round ((_progress max 0 min 1) * 12);
        private _bar = "";
        if (_lit > 0) then { _bar = _bar + "<t color='#5bd75b'>" + ("||||||||||||" select [0, _lit]) + "</t>" };
        if (_lit < 12) then { _bar = _bar + "<t color='#606060'>" + ("||||||||||||" select [0, 12 - _lit]) + "</t>" };

        _text = format [
            "<t align='center' shadow='2'><t size='1.3' color='#ff4d3d' font='PuristaBold'>%1</t><t size='1.3'>   %2%3%4</t><br/><t size='1.05'>%5</t><br/><t size='1.2' font='PuristaBold'>%6</t></t>",
            _name, _where, _when, _more, localize ("STR_A3U_air_advice_" + _advice), _bar
        ];
        _hold = 2;
    };
    case "LOCK": {
        params ["", "_clock", "_elev", "_lock", ["_altMin", 70]];
        private _where = format [localize "STR_A3U_air_clock", _clock];
        if (_elev > 0) then { _where = _where + " " + localize "STR_A3U_air_high" };
        if (_elev < 0) then { _where = _where + " " + localize "STR_A3U_air_low" };
        // Twelve marks again, but this bar filling is bad news.
        private _lit = round ((_lock max 0 min 1) * 12);
        private _bar = "";
        if (_lit > 0) then { _bar = _bar + "<t color='#ffb000'>" + ("||||||||||||" select [0, _lit]) + "</t>" };
        if (_lit < 12) then { _bar = _bar + "<t color='#606060'>" + ("||||||||||||" select [0, 12 - _lit]) + "</t>" };
        _text = format [
            "<t align='center' shadow='2'><t size='1.3' color='#ffb000' font='PuristaBold'>%1</t><t size='1.3'>   %2</t><br/><t size='1.05'>%3</t><br/><t size='1.2' font='PuristaBold'>%4</t></t>",
            localize "STR_A3U_air_lock", _where, format [localize "STR_A3U_air_advice_lock", round _altMin], _bar
        ];
        _hold = 2;
    };
    case "END": {
        params ["", "_reason"];
        private _key = switch (_reason) do {
            case "UNLOCK": { "STR_A3U_air_end_unlock" };
            case "BEAM": { "STR_A3U_air_end_beam" };
            case "FLARE": { "STR_A3U_air_end_flare" };
            case "TERRAIN": { "STR_A3U_air_end_terrain" };
            case "DECK": { "STR_A3U_air_end_deck" };
            case "OUTRUN";
            case "SPENT": { "STR_A3U_air_end_outrun" };
            case "HIT": { "STR_A3U_air_end_hit" };
            default { "STR_A3U_air_end_missed" };
        };
        private _colour = ["#5bd75b", "#ff4d3d"] select (_reason == "HIT");
        _text = format ["<t align='center' shadow='2' size='1.3' color='%1' font='PuristaBold'>%2</t>", _colour, localize _key];
        _hold = 3.5;
    };
};
if (_text == "") exitWith {};

private _display = findDisplay 46;
if (isNull _display) exitWith {};
private _ctrl = uiNamespace getVariable ["A3U_threatHUD_ctrl", controlNull];
if (isNull _ctrl) then {
    _ctrl = _display ctrlCreate ["RscStructuredText", -1];
    _ctrl ctrlSetPosition [safeZoneX + safeZoneW * 0.25, safeZoneY + safeZoneH * 0.68, safeZoneW * 0.5, safeZoneH * 0.13];
    _ctrl ctrlSetBackgroundColor [0, 0, 0, 0.3];
    _ctrl ctrlCommit 0;
    uiNamespace setVariable ["A3U_threatHUD_ctrl", _ctrl];
};
_ctrl ctrlSetStructuredText parseText _text;
_ctrl ctrlSetFade 0;
_ctrl ctrlCommit 0;

// Fade out unless something newer has been shown in the meantime.
A3U_threatHUD_token = (missionNamespace getVariable ["A3U_threatHUD_token", 0]) + 1;
[A3U_threatHUD_token, _hold, _ctrl] spawn {
    params ["_token", "_hold", "_ctrl"];
    sleep _hold;
    if (A3U_threatHUD_token == _token && { !isNull _ctrl }) then {
        _ctrl ctrlSetFade 1;
        _ctrl ctrlCommit 0.5;
    };
};
