#define COMPONENT ase
#define COMPONENT_BEAUTIFIED ASE
#include "\x\A3A\addons\core\Includes\script_mod.hpp"

// ---------------------------------------------------------------------------
// Adaptive Strategy Engine (ASE) shared macros. See docs/ase/DESIGN.md.
// ---------------------------------------------------------------------------

// Current persistent schema version. Bump together with a step in fn_migrate.sqf.
#define ASE_SCHEMA_VERSION 1

// Save-data plugin key (CBA_EVENT_SERVER_GAME_SAVE / _LOAD payload hashmap).
#define ASE_SAVE_KEY "A3U_ASE_state"

// Domain indices into the 5-element domain/doctrine arrays.
#define ASE_DOM_AIR 0
#define ASE_DOM_LOGISTICS 1
#define ASE_DOM_BASE 2
#define ASE_DOM_COIN 3
#define ASE_DOM_ASYM 4
#define ASE_DOM_COUNT 5

// Internal (server-local) CBA event names.
#define ASE_EVENT_INCIDENT "A3U_ASE_incident"
#define ASE_EVENT_HEATTIER "A3U_ASE_heatTier"
#define ASE_EVENT_DOCTRINE "A3U_ASE_doctrine"
#define ASE_EVENT_RESPONSE "A3U_ASE_response"
#define ASE_EVENT_STATEREADY "A3U_ASE_stateReady"
#define ASE_EVENT_PERF "A3U_ASE_perfTier"

// Master switch and per-system flags. A system is effective only when the master is on.
#define ASE_MASTER (missionNamespace getVariable ["A3U_ASE_enabled", false])
#define ASE_FLAG(NAME) (ASE_MASTER && {missionNamespace getVariable [NAME, false]})
#define ASE_DEBUG (missionNamespace getVariable ["A3U_ASE_debug", false])

// Verbose logging only when the ASE debug setting is on. Messages must not contain commas.
#define ASE_LOG(MSG) if (ASE_DEBUG) then { Info(MSG) }
#define ASE_LOG_1(MSG,A) if (ASE_DEBUG) then { Info_1(MSG,A) }
#define ASE_LOG_2(MSG,A,B) if (ASE_DEBUG) then { Info_2(MSG,A,B) }
#define ASE_LOG_3(MSG,A,B,C) if (ASE_DEBUG) then { Info_3(MSG,A,B,C) }
#define ASE_LOG_4(MSG,A,B,C,D) if (ASE_DEBUG) then { Info_4(MSG,A,B,C,D) }

// Deep copy for arrays/hashmaps (anything else is returned as-is). Used so ASE never holds or
// hands out a reference to a compileFinal'd (read-only, non-reassignable) save hashmap.
#define ASE_COPY(VAL) (if ((VAL) isEqualTypeAny [[], createHashMap]) then { +(VAL) } else { VAL })

// Bounded transient buffers (not saved, D-8).
#define ASE_INCIDENT_CAP 50
#define ASE_AMBUSHLOG_CAP 40

// Response ladder rungs (DESIGN.md 5.3). Index = rung. Rungs 1-4 are dispatched responses;
// rung 5 (HQ raid) is instantaneous, map-wide per side and handled separately (fn_rungHQRaid).
#define ASE_RUNG_MAX 4
#define ASE_RUNG_COSTMUL [0, 0.25, 1, 2, 3.5, 0]
#define ASE_RUNG_THRESH [0, 0.8, 3, 6, 10, 10]
#define ASE_RUNG_COOLDOWN [0, 300, 480, 900, 1500, 3600]
#define ASE_RUNG_REGIONCAP [0, 1, 2, 1, 1, 1]
#define ASE_RUNG_DURATION [0, 900, 1800, 2700, 2700, 0]

// HEAT escalation tiers (DESIGN.md 5.5): entry thresholds for tiers 1..4, and the hysteresis.
#define ASE_HEAT_TIERS [20, 40, 60, 80]
#define ASE_HEAT_HYST 5
#define ASE_TIER_NAMES ["Routine", "Alert", "Targeted", "Lockdown", "Hunt"]
// HQ search: radius = max(A3U_ASE_hqMinRadius, ASE_HQ_K / sqrt(weight)).
#define ASE_HQ_K 6000

// Stealth (Phase 5)
#define ASE_BODY_CAP 40
#define ASE_BODYSCAN_PERIOD 10
#define ASE_QUIET_DEFER 2

// Doctrine (Phase 6)
#define ASE_DOCTRINE_T [25, 50, 75]
// Performance and auto-QRF (Phase 7)
#define ASE_FPS_PERIOD 5
#define ASE_PERF_DWELL 60
#define ASE_CRIT_DEFER 2
#define ASE_DOM_NAMES ["Air", "Logistics", "Base", "COIN", "Asymmetric"]

// Live server state (nil until A3U_ASE_fnc_init has run).
#define ASE_STATE (missionNamespace getVariable ["A3U_ASE_state", createHashMap])
#define ASE_READY (!isNil "A3U_ASE_state")
