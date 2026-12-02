# ASE settings

Every ASE tunable is a CBA setting declared in **one file**, `A3A/addons/ase/functions/core/fn_settings.sqf` (decision Q1 = a).
In game you'll find them under **Options → Addon Options → `[Antistasi Ultimate] ASE`**.

- **Scope:** all settings are `isGlobal = true`. The server's value is forced and synchronised to every client and headless client, so nothing secret belongs here. The OpenRouter API key is deliberately not a CBA setting (D-14, see `LLM.md`).
- **Effective value of a system flag:** a system flag only takes effect while `A3U_ASE_enabled` is on.
- **Restart:** settings marked *Restart* take effect at the next mission start.

This file grows with each phase. The table lists what exists now.

## 1. General

| Variable | Type | Default | Range | Restart | Effect |
|---|---|---|---|---|---|
| `A3U_ASE_enabled` | checkbox | **false** | — | yes | Master switch. Off means stock behaviour. ASE save data is still carried through saves untouched, so turning it off never deletes ASE campaign data. Off by default until the first in-game smoke test passes (D-13). |
| `A3U_ASE_debug` | checkbox | false | — | no | Verbose `ASE …` lines in the server RPT. Needs the mission `LogLevel` param at *Info* or above. |

## 2. Systems (each needs the master switch)

| Variable | Default | System (phase) |
|---|---|---|
| `A3U_ASE_ladder` | true | Response ladder: police, light patrol, heavy QRF, combined arms (2). Rung 1 also needs `A3U_ASE_police`. |
| `A3U_ASE_domains` | true | 5-domain adaptive doctrine (6) |
| `A3U_ASE_budgets` | true | Regional budgets plus the `maxDefenceSpend` multiplier (4) |
| `A3U_ASE_heat` | true | Regional HEAT, escalation tiers, HQ narrowing (3) |
| `A3U_ASE_stealth` | true | Quiet kills and body discovery (5) |
| `A3U_ASE_police` | true | Police rung of the ladder (2); law-enforcement sweeps (5) |
| `A3U_ASE_perfPatrols` | true | FPS-scaled patrols and simulation tiers (7) |
| `A3U_ASE_autoQRF` | true | Base and roadblock auto-QRF (7) |
| `A3U_ASE_llm` | false | OpenRouter strategic advisor (8) |

The flags for systems from later phases are registered now so that saved CBA presets stay stable. They do nothing until their phase lands.

## 3. Regions

| Variable | Type | Default | Range | Restart | Effect |
|---|---|---|---|---|---|
| `A3U_ASE_useMapRegions` | checkbox | true | — | yes | Use the per-map `ase_regions[]` override when the map defines one. Off means always deriving regions from airports and military bases. |
| `A3U_ASE_minRegions` | slider | 2 | 1–6 | yes | If the map has fewer airports plus military bases than this, ASE adds the most widely spaced outposts and seaports as extra region anchors. |

### Per-map region override

Put the override in `maps/<map>/mapInfo.hpp` inside the map's class, or in a mission's `description.ext` under `class A3A { class mapInfo { class <world> { ... }; }; };`. The mission file wins.

```cpp
ase_regions[] = {
    {"North", {"airport", "outpost_3", "outpost_4", "Kavala"}},
    {"South", {"airport_2", "milbase_1", "resource_5"}}
};
```

- A region's centre is the mean position of its listed markers that actually exist.
- Markers that aren't listed go to the nearest region centre.
- Malformed entries, or entries that list no existing markers, are skipped with a `Warning` in the RPT.

## 4. Incidents and responses

| Variable | Type | Default | Range | Restart | Effect |
|---|---|---|---|---|---|
| `A3U_ASE_responseSensitivity` | slider | 1 | 0.25–3 | no | Multiplies the response score (DESIGN.md 5.3). Higher means the enemy climbs the ladder after fewer incidents. |
| `A3U_ASE_maxConcurrent` | slider | 4 | 1–10 | no | Map-wide cap on ASE ladder responses in flight. Upstream supports are not counted. |
| `A3U_ASE_ambushWindow` | slider | 60 | 20–180 s | no | Enemy losses in transit must fall within this window to count as one ambush. |
| `A3U_ASE_ambushMinLosses` | slider | 3 | 2–8 | no | Infantry losses within 200 m and the window that make an ambush. Two vehicle losses always do. |
| `A3U_ASE_ambushQuiet` | slider | 180 | 60–600 s | no | An ambush needs no prior contact within 300 m for this long before the first loss. |

The ladder's per-rung thresholds, costs, cooldowns, caps and hold times are fixed tables (macros `ASE_RUNG_*` in `ase/script_component.hpp`), documented in DESIGN.md 5.3. `A3U_ASE_responseSensitivity` is the single knob for them.

## 5. HEAT

| Variable | Type | Default | Range | Restart | Effect |
|---|---|---|---|---|---|
| `A3U_ASE_heatHalfLife` | slider | 30 | 5–180 min | no | Regional HEAT halves after this long without incidents. Time with no players on does not count. |
| `A3U_ASE_heatGain` | slider | 1 | 0.25–3 | no | Multiplies the HEAT each incident adds. Tier thresholds: Alert 20, Targeted 40, Lockdown 60, Hunt 80. |
| `A3U_ASE_heatNotify` | checkbox | false | — | no | Hint to players when a region's security tier rises. |
| `A3U_ASE_heatFeedsAggression` | checkbox | false | — | no | A rise into Lockdown or Hunt adds +5 aggression for 45 min to the side that caused it. |
| `A3U_ASE_hqInfoGain` | slider | 0.02 | 0–0.1 per min | no | In a Hunt region, the enemy's HQ knowledge (`A3A_curHQInfo`, 1 = the HQ can be attacked) grows by up to this much per minute while the HQ is inside the search circle. 0 disables discovery but keeps the tiers. |
| `A3U_ASE_hqMinRadius` | slider | 500 | 250–2000 m | no | The HQ search circle never narrows below this. |

## 6. Regional budgets

| Variable | Type | Default | Range | Restart | Effect |
|---|---|---|---|---|---|
| `A3U_ASE_budgetIncomeMul` | slider | 1 | 0.25–3 | no | Multiplies how fast regional ledgers refill. The average region refills at the enemy's global defence income rate, and regions holding more or less infrastructure scale with it. |
| `A3U_ASE_budgetCapMul` | slider | 1 | 0.25–3 | no | A ledger is capped at this × its income × 100. The average region can bank about one full upstream defence pool. |
| `A3U_ASE_budgetMulMin` | slider | 0.5 | 0.1–1 | no | Multiplier on upstream support spending near a caller whose region ledger is empty, or where the enemy holds no infrastructure. |
| `A3U_ASE_budgetMulMax` | slider | 1.2 | 1–2 | no | Multiplier on upstream support spending when the region ledger is full. With the defaults, a ledger at 70% gives about 1.0. |

## 7. Stealth and police

| Variable | Type | Default | Range | Restart | Effect |
|---|---|---|---|---|---|
| `A3U_ASE_suppressedAudible` | slider | 0.3 | 0–1 | no | A muzzle device counts as a suppressor when its `AmmoCoef audibleFire` is at or below this. Vanilla suppressors are about 0.04-0.1. |
| `A3U_ASE_noticeRadius` | slider | 35 | 10–100 m | no | A suppressed kill is quiet only when no enemy within this radius can see the victim or the killer. |
| `A3U_ASE_bodySpotRadius` | slider | 120 | 30–300 m | no | Enemy units within this distance with a line of sight find a quiet-kill body. |
| `A3U_ASE_bodyTimeout` | slider | 30 | 5–120 min | no | A body nobody finds within this time is never found. |
| `A3U_ASE_townGunfireCooldown` | slider | 60 | 15–300 s | no | Each town reports rebel gunfire near civilians at most once per this interval. |
| `A3U_ASE_sweepTime` | slider | 6 | 2–20 min | no | How long police search after arriving. ×1.5 at HEAT Alert or above. |
| `A3U_ASE_evidenceThreshold` | slider | 3 | 1–10 | no | Police escalate to a heavy QRF at this much evidence. Bodies found and quiet kills count 2, other incidents 1 (300 m, last 30 min). |

## 8. Adaptive doctrine

| Variable | Type | Default | Range | Restart | Effect |
|---|---|---|---|---|---|
| `A3U_ASE_domainGain` | slider | 1 | 0.25–3 | no | Multiplies how much each incident adds to the five domain scores. Levels start at 25, 50 and 75 (DESIGN 5.6). |
| `A3U_ASE_domainHalfLife` | slider | 90 | 10–600 min | no | Domain scores halve after this long without matching incidents. Time only passes while players are on. |
| `A3U_ASE_doctrineHyst` | slider | 10 | 0–20 | no | A level is left only when its score falls this far below the level's threshold. |
| `A3U_ASE_doctrineMinDwell` | slider | 10 | 0–60 min | no | A region (or the global doctrine) keeps a level at least this long before it changes again. |

## 9. Performance and auto-QRF

| Variable | Type | Default | Range | Restart | Effect |
|---|---|---|---|---|---|
| `A3U_ASE_fpsReduced` | slider | 35 | 15–60 | no | Below this smoothed FPS (server or worst headless client) ambient patrols are cut to 60%. |
| `A3U_ASE_fpsDynamic` | slider | 25 | 10–50 | no | Below this, ambient patrols are cut to 30%. |
| `A3U_ASE_fpsHyst` | slider | 3 | 0–10 | no | The FPS must pass a threshold by this much before the tier changes. Each tier also lasts at least 60 s. |
| `A3U_ASE_maxAmbientPatrols` | slider | 8 | 1–20 | no | Hard cap on enemy road patrols while FPS-scaled patrols are on. |
| `A3U_ASE_baseCritLoss` | slider | 0.4 | 0.1–0.9 | no | A spawned base that has lost this share of its full garrison calls a QRF. |
| `A3U_ASE_baseCritDamage` | slider | 60 | 10–300 | no | A base or roadblock whose side took this much recent damage (upstream resource units) within 300 m calls a QRF. |
| `A3U_ASE_baseQRFCooldown` | slider | 15 | 5–60 min | no | Each site calls at most one auto-QRF per this interval. |

Debug only (not a setting): `A3U_ASE_fpsForce = 20;` on the server replaces the FPS sample; `A3U_ASE_fpsForce = nil;` ends it.

## 10. LLM advisor

The advisor itself is the `A3U_ASE_llm` flag in section 2 (default off). The API key is **not** a setting: see `LLM.md`.

| Variable | Type | Default | Range | Restart | Effect |
|---|---|---|---|---|---|
| `A3U_ASE_llmModel` | text | `openai/gpt-4o-mini` | any OpenRouter model id | no | The model the server extension asks. |
| `A3U_ASE_llmTimeout` | slider | 8 | 2–30 s | no | A response waits at most this long for the model, then the deterministic choice is dispatched. |
| `A3U_ASE_llmInterval` | slider | 10 | 1–120 min | no | Each region asks the model at most once per this interval. |
| `A3U_ASE_llmMaxPerHour` | slider | 12 | 1–120 | no | Hard limit on model calls per hour. |
| `A3U_ASE_llmMaxTokens` | slider | 200 | 50–1000 | no | `max_tokens` of each call. |
