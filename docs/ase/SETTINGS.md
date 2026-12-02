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
| `A3U_ASE_domains` | true | 5-domain adaptive doctrine (6) |
| `A3U_ASE_budgets` | true | Regional budgets plus the `maxDefenceSpend` multiplier (4) |
| `A3U_ASE_heat` | true | Regional HEAT, escalation tiers, HQ narrowing (3) |
| `A3U_ASE_stealth` | true | Quiet kills and body discovery (5) |
| `A3U_ASE_police` | true | Law-enforcement phase (5) |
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
