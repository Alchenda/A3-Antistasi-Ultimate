# ASE LLM advisor

> **Currently locked off (D-74).** Ticking `A3U_ASE_llm` in Addon Options does nothing on its own. To use the advisor later: build and install the DLL, set the key (below), tick the checkbox, and set `A3U_ASE_llmUnlocked = true;` on the server (for example in the debug console, server exec, after each mission start), or change the default in `A3A/addons/ase/functions/llm/fn_llmRequest.sqf`.

The advisor is optional. With it off, missing, misconfigured or offline, ASE plays exactly as without it: the deterministic planner's choice is dispatched at once.

## What it does

When an incident gets a ladder response (rungs 1-4) and the planner found **at least two** legal, affordable options, ASE can ask a language model, through OpenRouter, to pick one of them.

- **Deterministic first.** The planner runs as always and its default is **reserved** at once (cap, cooldown and ledger hold). The model only re-chooses among the planner's options; it cannot invent an action, a unit or a cost.
- **Validated twice.**
  - The extension parses the answer strictly: one JSON object `{"choice":"<id>","rank":["<id>",...],"confidence":0..1}`; option ids are short alphanumerics.
  - SQF then accepts the choice only if it is one of the offered ids and is still affordable now (defence pool, and the region ledger plus this response's hold when budgets are on).
- **Fallbacks.** Anything else (timeout, HTTP or network error, invalid output, an invented option, an option no longer affordable, a reply after the timeout) dispatches the reserved default and logs why.
- **Never asked for:** rung 5 (HQ raid), doctrine effects, the auto-QRF, police escalation.
- **Delay:** the response waits for the reply at most `A3U_ASE_llmTimeout` (8 s).

## Limits (cost control)

| Setting | Default | Meaning |
|---|---|---|
| `A3U_ASE_llm` | off | The advisor (needs the master switch). |
| `A3U_ASE_llmModel` | `openai/gpt-4o-mini` | OpenRouter model id. |
| `A3U_ASE_llmTimeout` | 8 s | Longest wait; also the HTTP timeout. |
| `A3U_ASE_llmInterval` | 10 min | Each region asks at most once per interval. |
| `A3U_ASE_llmMaxPerHour` | 12 | Hard limit on calls per hour. |
| `A3U_ASE_llmMaxTokens` | 200 | `max_tokens` per call. |

The extension also refuses a fifth simultaneous request ("busy", the default is used).

## The extension (`extensions/ase_llm`)

Rust, [`arma-rs`](https://github.com/BrettMayson/arma-rs) 1.x, `ureq` 2 with rustls, `serde_json`. No other runtime dependency.

**Build** (Rust stable, `x86_64-pc-windows-msvc`):

```powershell
cd extensions\ase_llm
.\build.ps1                      # cargo test + cargo build --release, copies build\A3A-Plus\ase_llm_x64.dll
.\build.ps1 -Dest "D:\server\@A3A-Plus"
```

**Install:** put `ase_llm_x64.dll` in the root of a mod folder loaded by the **server** (for example `@A3A-Plus\ase_llm_x64.dll`), or in the Arma 3 server folder. Clients do not need it and never call it.

**Commands** (`"ase_llm" callExtension [cmd, args]`):

| Command | Args | Returns |
|---|---|---|
| `version` | none | crate version, e.g. `0.1.0` |
| `status` | none | `ok` if a key is configured, else `nokey` |
| `request` | `[id, model, timeoutMs, maxTokens, promptJson]` | `queued` at once, or `nokey` / `busy` / `bad args` |

A queued request runs on its own thread. It answers through the `ExtensionCallback` mission event handler with name `ase_llm`: `result` with `[id, choice, confidence, rank]`, or `error` with `[id, reason]`. The game thread never waits on the network.

## API key

**The key is not a CBA setting.** CBA settings are synchronised to every client and shown in their Addon Options, so a key there would leak to every player (D-14). Instead the extension reads it itself, on the server, in this order:

1. the environment variable `ASE_OPENROUTER_API_KEY` of the server process;
2. the file named by the environment variable `ASE_LLM_CONFIG`;
3. `ase_llm.toml` in the server's working directory (the Arma 3 server folder).

The file format is one line:

```toml
api_key = "sk-or-..."
```

Example for a dedicated server started from a batch file:

```bat
set ASE_OPENROUTER_API_KEY=sk-or-...
arma3server_x64.exe -mod=... -serverMod=...
```

**What protects the key:**
- It never passes through SQF: there is no command that returns it, and `status` only says `ok` or `nokey`.
- It is never part of a callback, and every error text is scrubbed of it before it reaches SQF.
- So it can't appear in the RPT, in a `publicVariable`, in a save or in a CBA setting.
- The request carries only `Authorization` and `X-Title: Antistasi ASE` headers. The prompt holds game state only: region, HEAT, doctrine levels, budget, the incident type and the options. No player names, no chat.

Keep `ase_llm.toml` out of version control (`extensions/ase_llm/.gitignore` already ignores it) and readable only by the server account.

## Without the DLL, without a key

- **No DLL:** `callExtension` returns `""`. ASE logs one `Warning` (`the ase_llm extension is not loaded`) and the advisor stays off for the session.
- **No key:** `status` is `nokey`. One `Warning` (`has no API key`), advisor off for the session.
- **Retry:** both are checked once per mission, on the first request. Restart the mission after fixing either.

## BattlEye and signing

- **Signing:** the DLL is not signed. Only the server loads it; clients never need it, so client signature checks (`verifySignatures`) are not affected. Do not put it in a client-required mod.
- **BattlEye:** the BattlEye *client* blocks unknown DLLs. So a listen-server host playing with BattlEye on will not load the extension; the advisor then reports "not loaded" and stays off.
- **Dedicated server:** a dedicated server normally loads server-side extensions with BattlEye enabled. This has not been verified for this DLL; check the RPT for `ASE LLM: extension 0.1.0 ready` (with `A3U_ASE_llm` on). Whitelisting with BattlEye is possible for widely used extensions but is not needed for a server-only one.

## Testing

- `cargo test` covers the answer parser (valid, fenced, invalid shapes, invented ids, bad confidence), the key file reader, key scrubbing, and the commands without a key.
- The runtime self-test (`Tools/ase_selftest/run_selftest.ps1`) copies the built DLL into its throw-away server mod and sets `ASE_LLM_TEST=1`. In that mode, models named `ase-test/choice:<id>`, `ase-test/error`, `ase-test/garbage` and `ase-test/hang` answer locally, without network or key. The full asynchronous loop and every fallback run on the real engine (TESTING.md, Phase 8). The runner hides any real key in its shell from the test server.
- A real OpenRouter call needs your key; see TESTING.md checklist 8.x.
