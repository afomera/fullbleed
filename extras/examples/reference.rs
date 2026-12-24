// Baseline for tests/syntax.py only. Never linked by the app.
use std::ffi::{c_char, CStr, CString};

use serde_json::json;
use std::sync::LazyLock;
use syntect::parsing::{ParseState, ScopeStack, SyntaxSet};
static LANGS: LazyLock<SyntaxSet> = LazyLock::new(two_face::syntax::extra_newlines);

fn color(scopes: &ScopeStack) -> Option<&'static str> {
    for scope in scopes.as_slice().iter().rev() {
        let name = scope.to_string();
        let key = name.split('.').next()?;
        match key {
            "keyword" | "storage" => return Some("violet"),
            "entity" | "support" | "variable" => return Some("blue"),
            "constant" => return Some("gold"),
            "comment" => return Some("muted"),
            "string" => return Some("green"),
            _ => (),
        }
    }
    None
}
pub fn highlight(lang: &str, code: &str) -> Option<String> {
    if code.len() > 250_000 {
        return None;
    }
    let syntax = LANGS.find_syntax_by_token(lang)?;
    let mut parser = ParseState::new(syntax);
    let mut stack = ScopeStack::new();
    let mut result = Vec::new();
    let mut position = 0;
    for line in code.split_inclusive('\n') {
        let mut start = 0;
        for (end, op) in parser.parse_line(line, &LANGS).ok()? {
            if end > start {
                let n = line[start..end].encode_utf16().count();
                if let Some(role) = color(&stack) {
                    result.push(json!([position, n, role]))
                }
                position += n;
            }
            stack.apply(&op).ok()?;
            start = end;
        }
        let n = line[start..].encode_utf16().count();
        if n > 0 {
            if let Some(role) = color(&stack) {
                result.push(json!([position, n, role]))
            }
        }
        position += n;
    }
    serde_json::to_string(&result).ok()
}
pub fn catalog() -> String {
    serde_json::Value::Array(
        LANGS
            .syntaxes()
            .iter()
            .filter(|s| !s.hidden)
            .map(|s| json!([s.name, s.file_extensions]))
            .collect(),
    )
    .to_string()
}

fn extra(kind: &str, text: &str, _dark: bool) -> Option<String> {
    if kind == ":languages" {
        Some(catalog())
    } else {
        highlight(kind, text)
    }
}
#[no_mangle]
pub unsafe extern "C" fn fb_extra(
    kind: *const c_char,
    text: *const c_char,
    dark: bool,
) -> *mut c_char {
    std::panic::catch_unwind(|| {
        let k = CStr::from_ptr(kind).to_str().ok()?;
        let s = CStr::from_ptr(text).to_str().ok()?;
        Some(CString::new(extra(k, s, dark)?).ok()?.into_raw())
    })
    .ok()
    .flatten()
    .unwrap_or(std::ptr::null_mut())
}
#[no_mangle]
pub unsafe extern "C" fn fb_release(ptr: *mut c_char) {
    drop(CString::from_raw(ptr))
}
