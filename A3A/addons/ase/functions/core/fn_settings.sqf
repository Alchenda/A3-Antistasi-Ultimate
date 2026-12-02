#include "..\..\script_component.hpp"
FIX_LINE_NUMBERS()
/*
    A3U_ASE_fnc_settings
    THE single home for every ASE tunable (maintainer decision Q1 = a, see docs/ase/DESIGN.md).
    Every value is a CBA setting: edit defaults here, or change them in-game via
    Options > Addon Options > "[Antistasi Ultimate] ASE". The CBA variable name IS the global
    the code reads (missionNamespace getVariable ["A3U_ASE_xxx", <same default>]).

    All settings are isGlobal = true (server value forced and synchronised to every machine,
    which is what headless clients need). Nothing secret may ever be added here: CBA settings
    are visible to clients. The OpenRouter API key is deliberately NOT a CBA setting (D-14).

    Every setting is documented in docs/ase/SETTINGS.md - keep the two in step.

    CBA_fnc_addSetting: [name, type, [title, tooltip], [category, subcategory], valueInfo, isGlobal, script, needRestart]
*/

private _cat = "[Antistasi Ultimate] ASE";

// --------------------------------------------------------------------------- General
private _sub = [_cat, "1. General"];

["A3U_ASE_enabled", "CHECKBOX",
    ["Enable Adaptive Strategy Engine", "Master switch. Off = stock Antistasi Ultimate behaviour (ASE saved data is preserved untouched). Takes effect on mission restart."],
    _sub, false, true, {}, true] call CBA_fnc_addSetting;

["A3U_ASE_debug", "CHECKBOX",
    ["Debug logging", "Verbose ASE logging to the server RPT (needs mission LogLevel >= Info)."],
    _sub, false, true, {}, false] call CBA_fnc_addSetting;

// --------------------------------------------------------------------------- Systems
_sub = [_cat, "2. Systems"];

["A3U_ASE_domains", "CHECKBOX", ["Adaptive doctrine (5 domains)", "Enemy doctrine adapts to how rebels fight (air / logistics / base / COIN / asymmetric)."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_budgets", "CHECKBOX", ["Regional budgets", "Regional commands get a share of the enemy defence pool tied to the infrastructure they hold."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_heat", "CHECKBOX", ["Regional HEAT", "Per-region 0-100 security index with escalation tiers and HQ discovery."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_stealth", "CHECKBOX", ["Stealth and body discovery", "Unwitnessed suppressed kills raise no alert until a patrol finds the body."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_police", "CHECKBOX", ["Law enforcement phase", "Gunfire in towns brings police first; they sweep and escalate."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_perfPatrols", "CHECKBOX", ["FPS-scaled patrols", "Ambient patrol density follows smoothed server/HC FPS."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_autoQRF", "CHECKBOX", ["Base/roadblock auto-QRF", "Critically damaged bases and checkpoints dispatch a QRF."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_llm", "CHECKBOX", ["LLM strategic advisor", "Optional OpenRouter ranking of the deterministic plan (needs the ase_llm server extension)."], _sub, false, true, {}, false] call CBA_fnc_addSetting;

// --------------------------------------------------------------------------- Regions
_sub = [_cat, "3. Regions"];

["A3U_ASE_useMapRegions", "CHECKBOX",
    ["Use per-map region override", "Use ase_regions[] from the map's mapInfo.hpp / description.ext when present. Off = always derive regions from airports and military bases. Restart."],
    _sub, true, true, {}, true] call CBA_fnc_addSetting;

["A3U_ASE_minRegions", "SLIDER",
    ["Minimum regions", "If a map has fewer airports + military bases than this, the most widely spaced outposts are added as extra region anchors. Restart."],
    _sub, [1, 6, 2, 0], true, {}, true] call CBA_fnc_addSetting;
