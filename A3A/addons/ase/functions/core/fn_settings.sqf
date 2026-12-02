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

["A3U_ASE_ladder", "CHECKBOX", ["Response ladder", "Regional threat-proportional responses to rebel incidents: police, light patrol, heavy QRF, combined arms. Uses upstream supports and the enemy defence pool."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_domains", "CHECKBOX", ["Adaptive doctrine (5 domains)", "Enemy doctrine adapts to how rebels fight (air / logistics / base / COIN / asymmetric)."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_budgets", "CHECKBOX", ["Regional budgets", "Regional commands get a share of the enemy defence pool tied to the infrastructure they hold."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_heat", "CHECKBOX", ["Regional HEAT", "Per-region 0-100 security index with escalation tiers and HQ discovery."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_stealth", "CHECKBOX", ["Stealth and body discovery", "Unwitnessed suppressed kills raise no alert until a patrol finds the body."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_police", "CHECKBOX", ["Law enforcement phase", "Gunfire in towns brings police first; they sweep and escalate."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_perfPatrols", "CHECKBOX", ["FPS-scaled patrols", "Ambient patrol density follows smoothed server/HC FPS."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_autoQRF", "CHECKBOX", ["Base/roadblock auto-QRF", "Critically damaged bases and checkpoints dispatch a QRF."], _sub, true, true, {}, false] call CBA_fnc_addSetting;
["A3U_ASE_llm", "CHECKBOX", ["LLM strategic advisor", "Optional OpenRouter ranking of the deterministic plan (needs the ase_llm server extension). Locked off in this build: see docs/ase/LLM.md."], _sub, false, true, {}, false] call CBA_fnc_addSetting;

// --------------------------------------------------------------------------- Regions
_sub = [_cat, "3. Regions"];

["A3U_ASE_useMapRegions", "CHECKBOX",
    ["Use per-map region override", "Use ase_regions[] from the map's mapInfo.hpp / description.ext when present. Off = always derive regions from airports and military bases. Restart."],
    _sub, true, true, {}, true] call CBA_fnc_addSetting;

["A3U_ASE_minRegions", "SLIDER",
    ["Minimum regions", "If a map has fewer airports + military bases than this, the most widely spaced outposts are added as extra region anchors. Restart."],
    _sub, [1, 6, 2, 0], true, {}, true] call CBA_fnc_addSetting;

// --------------------------------------------------------------------------- Incidents and responses (Phase 2)
_sub = [_cat, "4. Incidents and responses"];

["A3U_ASE_responseSensitivity", "SLIDER",
    ["Response sensitivity", "Multiplies the response score. Higher = the enemy escalates up the ladder (police, patrol, QRF, combined arms) after fewer incidents."],
    _sub, [0.25, 3, 1, 2], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_maxConcurrent", "SLIDER",
    ["Max concurrent ASE responses", "Map-wide cap on ASE ladder responses in flight at once (upstream supports are not counted)."],
    _sub, [1, 10, 4, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_ambushWindow", "SLIDER",
    ["Ambush window (s)", "Enemy losses in transit must fall within this many seconds to count as one ambush."],
    _sub, [20, 180, 60, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_ambushMinLosses", "SLIDER",
    ["Ambush minimum infantry losses", "Infantry losses within 200 m and the window that make an ambush (2 vehicle losses always do)."],
    _sub, [2, 8, 3, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_ambushQuiet", "SLIDER",
    ["Ambush quiet period (s)", "An ambush needs no prior contact within 300 m for this many seconds before the first loss."],
    _sub, [60, 600, 180, 0], true, {}, false] call CBA_fnc_addSetting;

// --------------------------------------------------------------------------- HEAT (Phase 3)
_sub = [_cat, "5. HEAT"];

["A3U_ASE_heatHalfLife", "SLIDER",
    ["HEAT half-life (min)", "Regional HEAT halves after this many minutes without incidents (only while players are on)."],
    _sub, [5, 180, 30, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_heatGain", "SLIDER",
    ["HEAT gain", "Multiplies the HEAT every incident adds. Tiers: Alert 20, Targeted 40, Lockdown 60, Hunt 80."],
    _sub, [0.25, 3, 1, 2], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_heatNotify", "CHECKBOX",
    ["Announce HEAT rises", "Show players a hint when a region's enemy security tier rises."],
    _sub, false, true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_heatFeedsAggression", "CHECKBOX",
    ["HEAT feeds aggression", "A region reaching Lockdown or Hunt adds a small aggression pulse (+5 for 45 min) to the enemy side that caused it."],
    _sub, false, true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_hqInfoGain", "SLIDER",
    ["HQ discovery rate (per min)", "In a Hunt region, enemy HQ knowledge grows by up to this much per minute while the rebel HQ is inside the search circle. 1.0 = the enemy may attack the HQ."],
    _sub, [0, 0.1, 0.02, 3], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_hqMinRadius", "SLIDER",
    ["HQ search minimum radius (m)", "The enemy's HQ search circle never narrows below this radius."],
    _sub, [250, 2000, 500, 0], true, {}, false] call CBA_fnc_addSetting;

// --------------------------------------------------------------------------- Regional budgets (Phase 4)
_sub = [_cat, "6. Regional budgets"];

["A3U_ASE_budgetIncomeMul", "SLIDER",
    ["Regional income rate", "Multiplies how fast regional ledgers refill from the enemy defence income. Each region's share follows the infrastructure the enemy holds there."],
    _sub, [0.25, 3, 1, 2], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_budgetCapMul", "SLIDER",
    ["Regional ledger cap", "A region's ledger is capped at this x its income x 100 (the same shape as the upstream defence pool cap)."],
    _sub, [0.25, 3, 1, 2], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_budgetMulMin", "SLIDER",
    ["Drained region spend multiplier", "Upstream support spending near a caller is multiplied by this when the region's ledger is empty (or the enemy holds no infrastructure there)."],
    _sub, [0.1, 1, 0.5, 2], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_budgetMulMax", "SLIDER",
    ["Full region spend multiplier", "Upstream support spending near a caller is multiplied by this when the region's ledger is full. A ledger at 70% gives about 1.0 with the defaults."],
    _sub, [1, 2, 1.2, 2], true, {}, false] call CBA_fnc_addSetting;

// --------------------------------------------------------------------------- Stealth and police (Phase 5)
_sub = [_cat, "7. Stealth and police"];

["A3U_ASE_suppressedAudible", "SLIDER",
    ["Suppressed: max audibility", "A muzzle device counts as a suppressor when its AmmoCoef audibleFire is at or below this (vanilla suppressors are about 0.04-0.1)."],
    _sub, [0, 1, 0.3, 2], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_noticeRadius", "SLIDER",
    ["Witness radius (m)", "A suppressed kill is quiet only when no enemy within this radius can see the victim or the killer."],
    _sub, [10, 100, 35, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_bodySpotRadius", "SLIDER",
    ["Body spotting radius (m)", "Enemy units within this distance that can see a quiet-kill body find it and raise the alarm."],
    _sub, [30, 300, 120, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_bodyTimeout", "SLIDER",
    ["Body tracking time (min)", "A body nobody finds within this time is never found."],
    _sub, [5, 120, 30, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_townGunfireCooldown", "SLIDER",
    ["Town gunfire report interval (s)", "Each town reports rebel gunfire near civilians at most once per this interval."],
    _sub, [15, 300, 60, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_sweepTime", "SLIDER",
    ["Police sweep time (min)", "How long police search around an incident after arriving (x1.5 in regions at HEAT Alert or above)."],
    _sub, [2, 20, 6, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_evidenceThreshold", "SLIDER",
    ["Police evidence threshold", "Police escalate to a heavy QRF when the evidence near the sweep reaches this: bodies found and quiet kills count 2, other incidents 1 (last 30 min, 300 m)."],
    _sub, [1, 10, 3, 0], true, {}, false] call CBA_fnc_addSetting;

// --------------------------------------------------------------------------- Adaptive doctrine (Phase 6)
_sub = [_cat, "8. Adaptive doctrine"];

["A3U_ASE_domainGain", "SLIDER",
    ["Doctrine learning rate", "Multiplies how much each incident adds to the five domain scores (air, logistics, base, COIN, asymmetric). Levels at 25 / 50 / 75."],
    _sub, [0.25, 3, 1, 2], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_domainHalfLife", "SLIDER",
    ["Doctrine memory half-life (min)", "Domain scores halve after this long without matching incidents (only while players are on)."],
    _sub, [10, 600, 90, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_doctrineHyst", "SLIDER",
    ["Doctrine hysteresis", "A doctrine level is left only when its score falls this far below the level's threshold."],
    _sub, [0, 20, 10, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_doctrineMinDwell", "SLIDER",
    ["Doctrine minimum dwell (min)", "A region keeps a doctrine level at least this long before it changes again."],
    _sub, [0, 60, 10, 0], true, {}, false] call CBA_fnc_addSetting;

// --------------------------------------------------------------------------- Performance and auto-QRF (Phase 7)
_sub = [_cat, "9. Performance and auto-QRF"];

["A3U_ASE_fpsReduced", "SLIDER",
    ["FPS for reduced patrols", "Below this smoothed FPS (server or worst headless client) ambient patrols are cut to 60%."],
    _sub, [15, 60, 35, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_fpsDynamic", "SLIDER",
    ["FPS for minimal patrols", "Below this smoothed FPS ambient patrols are cut to 30%."],
    _sub, [10, 50, 25, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_fpsHyst", "SLIDER",
    ["FPS hysteresis", "The FPS must pass a threshold by this much before the patrol tier changes (and each tier lasts at least 60 s)."],
    _sub, [0, 10, 3, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_maxAmbientPatrols", "SLIDER",
    ["Road patrol hard cap", "At most this many enemy road patrols at once while FPS-scaled patrols are on."],
    _sub, [1, 20, 8, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_baseCritLoss", "SLIDER",
    ["Auto-QRF garrison loss", "A spawned base that has lost this share of its full garrison calls a QRF."],
    _sub, [0.1, 0.9, 0.4, 2], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_baseCritDamage", "SLIDER",
    ["Auto-QRF recent damage", "A base or roadblock whose side took this much recent damage within 300 m calls a QRF (upstream resource units)."],
    _sub, [10, 300, 60, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_baseQRFCooldown", "SLIDER",
    ["Auto-QRF cooldown (min)", "Each base or roadblock calls at most one auto-QRF per this interval."],
    _sub, [5, 60, 15, 0], true, {}, false] call CBA_fnc_addSetting;

// --------------------------------------------------------------------------- LLM advisor (Phase 8)
// The API key is deliberately NOT a setting (CBA settings reach every client): see docs/ase/LLM.md.
_sub = [_cat, "10. LLM advisor"];

["A3U_ASE_llmModel", "EDITBOX",
    ["OpenRouter model", "Model id the ase_llm server extension asks, e.g. openai/gpt-4o-mini."],
    _sub, "openai/gpt-4o-mini", true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_llmTimeout", "SLIDER",
    ["Advisor timeout (s)", "The response waits at most this long for the model, then the deterministic choice is dispatched."],
    _sub, [2, 30, 8, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_llmInterval", "SLIDER",
    ["Advisor interval per region (min)", "Each region asks the model at most once per this interval."],
    _sub, [1, 120, 10, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_llmMaxPerHour", "SLIDER",
    ["Advisor calls per hour", "Hard limit on model calls per hour (cost control)."],
    _sub, [1, 120, 12, 0], true, {}, false] call CBA_fnc_addSetting;

["A3U_ASE_llmMaxTokens", "SLIDER",
    ["Advisor max tokens", "max_tokens of each model call (cost control; the answer is a short JSON object)."],
    _sub, [50, 1000, 200, 0], true, {}, false] call CBA_fnc_addSetting;
