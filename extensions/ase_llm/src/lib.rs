//! ase_llm: asynchronous OpenRouter bridge for the Antistasi Ultimate ASE strategic advisor.
//!
//! Commands (`"ase_llm" callExtension [cmd, args]`):
//!   version                                   -> crate version
//!   status                                    -> "ok" | "nokey"
//!   request [id, model, timeoutMs, maxTokens, promptJson]
//!                                             -> "queued" | "nokey" | "busy" | "bad args"
//!
//! A queued request runs on its own thread and answers through the ExtensionCallback mission
//! event handler, name "ase_llm":
//!   "result" [id, choice, confidence, rank]   the model's JSON, schema-checked here
//!   "error"  [id, reason]                     http status, timeout, invalid output, ...
//!
//! The API key is read by this extension only (env `ASE_OPENROUTER_API_KEY`, else the file named
//! by `ASE_LLM_CONFIG`, else `ase_llm.toml` in the server's working directory). It is never
//! returned to SQF, never put in a callback and is scrubbed from every error text.

use arma_rs::{arma, Context, Extension};
use serde_json::{json, Value};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

/// At most this many requests in flight; more are refused with "busy" (the SQF side falls back).
const MAX_IN_FLIGHT: usize = 4;
const ENDPOINT: &str = "https://openrouter.ai/api/v1/chat/completions";
/// Longest text sent back to SQF in one callback field.
const MAX_FIELD: usize = 400;

static IN_FLIGHT: AtomicUsize = AtomicUsize::new(0);

pub const SYSTEM_PROMPT: &str = "You advise the commander of an occupying army in a military simulation. \
You receive a JSON summary of one region and a list of response options that are already legal and affordable. \
Choose exactly one option by its id. You may not invent options. \
Answer with one JSON object and nothing else: \
{\"choice\":\"<option id>\",\"rank\":[\"<option id>\",...],\"confidence\":<number 0..1>}";

#[arma]
fn init() -> Extension {
    Extension::build()
        .command("version", version)
        .command("status", status)
        .command("request", request)
        .finish()
}

pub fn version() -> &'static str {
    env!("CARGO_PKG_VERSION")
}

pub fn status() -> &'static str {
    if api_key().is_some() { "ok" } else { "nokey" }
}

pub fn request(ctx: Context, id: String, model: String, timeout_ms: u64, max_tokens: u32, prompt: String) -> &'static str {
    if id.is_empty() || model.is_empty() || prompt.is_empty() {
        return "bad args";
    }
    if let Some(mode) = test_mode(&model) {
        return fake_request(ctx, id, mode);
    }
    let Some(key) = api_key() else { return "nokey" };
    if IN_FLIGHT.fetch_add(1, Ordering::SeqCst) >= MAX_IN_FLIGHT {
        IN_FLIGHT.fetch_sub(1, Ordering::SeqCst);
        return "busy";
    }
    let timeout = Duration::from_millis(timeout_ms.clamp(1000, 60000));
    let max_tokens = max_tokens.clamp(16, 1000);
    std::thread::spawn(move || {
        let outcome = call_openrouter(&key, &model, timeout, max_tokens, &prompt)
            .and_then(|content| parse_answer(&content));
        let _ = match outcome {
            Ok(a) => ctx.callback_data(
                "ase_llm",
                "result",
                vec![id, clip(&a.choice), format!("{:.2}", a.confidence), clip(&a.rank.join(","))],
            ),
            Err(e) => ctx.callback_data("ase_llm", "error", vec![id, clip(&scrub(&e, &key))]),
        };
        IN_FLIGHT.fetch_sub(1, Ordering::SeqCst);
    });
    "queued"
}

/// Self-test only: with env `ASE_LLM_TEST=1`, models named `ase-test/<mode>` answer locally
/// without network or key: `choice:<id>`, `error`, `garbage` or `hang` (never answers).
fn test_mode(model: &str) -> Option<String> {
    if std::env::var("ASE_LLM_TEST").ok().as_deref() != Some("1") {
        return None;
    }
    model.strip_prefix("ase-test/").map(str::to_string)
}

fn fake_request(ctx: Context, id: String, mode: String) -> &'static str {
    std::thread::spawn(move || {
        std::thread::sleep(Duration::from_millis(300));
        let content = match mode.as_str() {
            "hang" => return,
            "error" => {
                let _ = ctx.callback_data("ase_llm", "error", vec![id, "http 500: test".to_string()]);
                return;
            }
            "garbage" => "I would send the tanks".to_string(),
            m => format!("{{\"choice\":\"{}\",\"confidence\":0.9}}", m.strip_prefix("choice:").unwrap_or("")),
        };
        let _ = match parse_answer(&content) {
            Ok(a) => ctx.callback_data("ase_llm", "result", vec![id, a.choice, format!("{:.2}", a.confidence), a.rank.join(",")]),
            Err(e) => ctx.callback_data("ase_llm", "error", vec![id, e]),
        };
    });
    "queued"
}

/// The API key, from the environment or a server-side file. Never logged.
pub fn api_key() -> Option<String> {
    if let Ok(k) = std::env::var("ASE_OPENROUTER_API_KEY") {
        let k = k.trim().to_string();
        if !k.is_empty() {
            return Some(k);
        }
    }
    let path = std::env::var("ASE_LLM_CONFIG").unwrap_or_else(|_| "ase_llm.toml".to_string());
    let text = std::fs::read_to_string(path).ok()?;
    key_from_config(&text)
}

/// Reads `api_key = "..."` from a minimal TOML-style file (comments with #).
pub fn key_from_config(text: &str) -> Option<String> {
    for line in text.lines() {
        let line = line.trim();
        if line.starts_with('#') {
            continue;
        }
        let Some((k, v)) = line.split_once('=') else { continue };
        if k.trim() != "api_key" {
            continue;
        }
        let v = v.trim().trim_matches('"').trim_matches('\'').trim();
        if !v.is_empty() {
            return Some(v.to_string());
        }
    }
    None
}

fn call_openrouter(key: &str, model: &str, timeout: Duration, max_tokens: u32, prompt: &str) -> Result<String, String> {
    let body = json!({
        "model": model,
        "max_tokens": max_tokens,
        "temperature": 0.2,
        "response_format": { "type": "json_object" },
        "messages": [
            { "role": "system", "content": SYSTEM_PROMPT },
            { "role": "user", "content": prompt }
        ]
    });
    let agent = ureq::AgentBuilder::new().timeout(timeout).build();
    let resp = agent
        .post(ENDPOINT)
        .set("Authorization", &format!("Bearer {key}"))
        .set("X-Title", "Antistasi ASE")
        .send_json(body);
    let resp = match resp {
        Ok(r) => r,
        Err(ureq::Error::Status(code, r)) => {
            let detail = r.into_string().unwrap_or_default();
            return Err(format!("http {code}: {}", first_line(&detail)));
        }
        Err(ureq::Error::Transport(t)) => return Err(format!("transport: {}", t.kind())),
    };
    let v: Value = resp.into_json().map_err(|e| format!("bad response json: {e}"))?;
    v.pointer("/choices/0/message/content")
        .and_then(Value::as_str)
        .map(str::to_string)
        .ok_or_else(|| "no message content".to_string())
}

#[derive(Debug, PartialEq)]
pub struct Answer {
    pub choice: String,
    pub confidence: f64,
    pub rank: Vec<String>,
}

/// Strict schema check of the model's answer. SQF still checks the choice against its options.
pub fn parse_answer(content: &str) -> Result<Answer, String> {
    let text = content.trim();
    let text = text
        .strip_prefix("```json")
        .or_else(|| text.strip_prefix("```"))
        .map(|t| t.trim_end().trim_end_matches("```").trim())
        .unwrap_or(text);
    let v: Value = serde_json::from_str(text).map_err(|_| "invalid json output".to_string())?;
    let obj = v.as_object().ok_or("output is not an object")?;
    let choice = obj
        .get("choice")
        .and_then(Value::as_str)
        .filter(|c| is_option_id(c))
        .ok_or("missing or invalid choice")?
        .to_string();
    let confidence = match obj.get("confidence") {
        None => 0.5,
        Some(c) => c.as_f64().filter(|c| (0.0..=1.0).contains(c)).ok_or("invalid confidence")?,
    };
    let rank = match obj.get("rank") {
        None => vec![],
        Some(r) => r
            .as_array()
            .ok_or("invalid rank")?
            .iter()
            .map(|x| x.as_str().filter(|s| is_option_id(s)).map(str::to_string))
            .collect::<Option<Vec<_>>>()
            .ok_or("invalid rank")?,
    };
    Ok(Answer { choice, confidence, rank })
}

/// Option ids are short and plain ("r1".."r9"), so nothing odd can travel back to SQF.
fn is_option_id(s: &str) -> bool {
    !s.is_empty() && s.len() <= 8 && s.chars().all(|c| c.is_ascii_alphanumeric())
}

fn first_line(s: &str) -> String {
    s.lines().next().unwrap_or("").chars().take(200).collect()
}

fn clip(s: &str) -> String {
    s.chars().filter(|c| !c.is_control()).take(MAX_FIELD).collect()
}

/// Removes the key from any text that could reach SQF or the RPT.
pub fn scrub(text: &str, key: &str) -> String {
    if key.len() < 4 {
        return text.to_string();
    }
    text.replace(key, "<key>")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn answer_valid() {
        let a = parse_answer(r#"{"choice":"r2","rank":["r2","r3"],"confidence":0.8}"#).unwrap();
        assert_eq!(a, Answer { choice: "r2".into(), confidence: 0.8, rank: vec!["r2".into(), "r3".into()] });
    }

    #[test]
    fn answer_fenced_and_defaults() {
        let a = parse_answer("```json\n{\"choice\":\"r1\"}\n```").unwrap();
        assert_eq!(a.choice, "r1");
        assert_eq!(a.confidence, 0.5);
        assert!(a.rank.is_empty());
    }

    #[test]
    fn answer_invalid() {
        assert!(parse_answer("I pick r2").is_err());
        assert!(parse_answer(r#"["r2"]"#).is_err());
        assert!(parse_answer(r#"{"rank":["r2"]}"#).is_err());
        assert!(parse_answer(r#"{"choice":"r2\"]; hint \"x"}"#).is_err());
        assert!(parse_answer(r#"{"choice":"r2","confidence":7}"#).is_err());
        assert!(parse_answer(r#"{"choice":"r2","rank":"r2"}"#).is_err());
    }

    #[test]
    fn config_key() {
        assert_eq!(key_from_config("# c\napi_key = \"sk-abc\"\n"), Some("sk-abc".into()));
        assert_eq!(key_from_config("other = 1\n"), None);
        assert_eq!(key_from_config("api_key = \"\""), None);
    }

    #[test]
    fn scrubbed() {
        assert_eq!(scrub("bad key sk-secret-1", "sk-secret-1"), "bad key <key>");
    }

    #[test]
    fn commands_without_key() {
        std::env::remove_var("ASE_OPENROUTER_API_KEY");
        std::env::set_var("ASE_LLM_CONFIG", "does-not-exist.toml");
        let ext = init().testing();
        let (out, code) = ext.call("status", None);
        assert_eq!((out.as_str(), code), ("nokey", 0));
        let (out, _) = ext.call("version", None);
        assert_eq!(out, env!("CARGO_PKG_VERSION"));
        let args = ["r1", "openai/gpt-4o-mini", "8000", "200", "{}"].iter().map(|s| s.to_string()).collect();
        let (out, _) = ext.call("request", Some(args));
        assert_eq!(out, "nokey");
    }
}
