//! 原生 UI 的本地 JSON-RPC 服务：`glassmc --rpc`。
//!
//! 四端（SwiftUI / AppKit / WinUI / GTK）都作为子进程拉起它，通过 stdin/stdout
//! 一行一个 JSON 通信；不占端口、不需要鉴权，进程退出即结束。
//! 这里只暴露启动器核心能力，重活仍然复用已有 domain 模块。

use std::io::{BufRead, Write};
use std::path::PathBuf;

use serde_json::{json, Value};

use crate::{account, commands, config, game, java, launch, manifest, paths, theme};

fn snapshot() -> Value {
    let cfg = config::load();
    let acc = commands::resolve_account(&cfg);
    let installed = manifest::scan_installed();
    let runtimes = java::installed(&cfg.java_path);
    json!({
        "version": env!("CARGO_PKG_VERSION"),
        "dataRoot": paths::paths().data_root.to_string_lossy(),
        "gameDir": paths::paths().game_dir.to_string_lossy(),
        "os": launch::os_name(),
        "arch": launch::arch_name(),
        "platform": if cfg!(target_os = "macos") { "macOS" } else if cfg!(target_os = "windows") { "Windows" } else { "Linux" },
        "installed": installed,
        "accounts": account::load_all(),
        "activeAccount": acc,
        "java": runtimes,
        "running": game::is_running(),
        "config": cfg,
        "theme": theme::load_raw(),
        "translocated": std::env::current_exe()
            .map(|p| p.to_string_lossy().contains("AppTranslocation"))
            .unwrap_or(false),
        "sandbox": "native-rpc"
    })
}

fn save_config(patch: Value) -> Result<Value, String> {
    let mut current = serde_json::to_value(config::load()).map_err(|e| e.to_string())?;
    if let (Some(cur), Some(p)) = (current.as_object_mut(), patch.as_object()) {
        for (k, v) in p {
            cur.insert(k.clone(), v.clone());
        }
    }
    let next: config::Config =
        serde_json::from_value(current).map_err(|e| format!("设置字段不合法：{e}"))?;
    config::save(&next)?;
    serde_json::to_value(next).map_err(|e| e.to_string())
}

fn launch_game(version_id: &str) -> Result<Value, String> {
    if version_id.trim().is_empty() {
        return Err("versionId 不能为空".into());
    }
    let cfg = config::load();
    let acc = commands::resolve_account(&cfg);
    let rt = tokio::runtime::Runtime::new().map_err(|e| e.to_string())?;
    let built = rt.block_on(async {
        let required = launch::required_java(version_id, &cfg).await;
        let java = java::best_for(required, &cfg.java_path)
            .ok_or_else(|| "没有找到可用的 Java，请先在设置里指定".to_string())?;
        launch::build_command(version_id, &acc, &java, &cfg).await
    })?;
    let pid = game::spawn_headless(&built)?;
    Ok(json!({ "pid": pid, "versionId": built.version_id, "javaVersion": built.java_version }))
}

fn read_log(lines: usize) -> Result<Value, String> {
    let path: PathBuf = paths::paths().log_dir.join("game-latest.log");
    let text = std::fs::read_to_string(&path).unwrap_or_default();
    let n = lines.clamp(1, 2000);
    let list: Vec<&str> = text
        .lines()
        .rev()
        .take(n)
        .collect::<Vec<_>>()
        .into_iter()
        .rev()
        .collect();
    Ok(json!({ "path": path.to_string_lossy(), "text": list.join("\n") }))
}

fn dispatch(method: &str, params: &Value) -> Result<Value, (i64, String)> {
    let p = |k: &str| params.get(k).cloned().unwrap_or(Value::Null);
    let s = |k: &str| {
        params
            .get(k)
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_string()
    };
    let bad = |m: String| (i64::from(-32602), m);
    match method {
        "ping" => Ok(json!({"ok": true, "version": env!("CARGO_PKG_VERSION")})),
        "bootstrap" => Ok(snapshot()),
        "list_versions" => Ok(json!(manifest::scan_installed())),
        "list_accounts" => Ok(json!(account::load_all())),
        "list_java" => Ok(json!(java::installed(&config::load().java_path))),
        "get_config" => serde_json::to_value(config::load()).map_err(|e| bad(e.to_string())),
        "save_config" => save_config(p("patch")).map_err(bad),
        "add_offline_account" => {
            let name = s("name");
            if name.trim().is_empty() {
                return Err(bad("name 不能为空".into()));
            }
            let acc = account::Account::offline(name.trim());
            let list = account::upsert(acc.clone()).map_err(bad)?;
            let mut cfg = config::load();
            cfg.active_account = acc.id.clone();
            let _ = config::save(&cfg);
            Ok(json!({ "account": acc, "accounts": list }))
        }
        "remove_account" => {
            let id = s("id");
            let list = account::remove(&id).map_err(bad)?;
            Ok(json!(list))
        }
        "set_active_account" => {
            let id = s("id");
            let mut cfg = config::load();
            cfg.active_account = id;
            config::save(&cfg).map_err(bad)?;
            Ok(json!(cfg))
        }
        "launch" => launch_game(&s("versionId")).map_err(bad),
        "game_status" => Ok(json!({ "running": game::is_running() })),
        "kill_game" => {
            game::kill().map_err(bad)?;
            Ok(json!({"ok": true}))
        }
        "read_log" => {
            let n = params.get("lines").and_then(Value::as_u64).unwrap_or(300) as usize;
            read_log(n).map_err(bad)
        }
        "theme_get" => Ok(theme::load_raw().unwrap_or(Value::Null)),
        "theme_save" => {
            let v = p("theme");
            theme::save_raw(&v).map_err(bad)?;
            Ok(v)
        }
        "theme_reset" => {
            let path = crate::store::json_path("theme");
            if path.is_file() {
                std::fs::remove_file(path).map_err(|e| bad(e.to_string()))?;
            }
            Ok(json!({"ok": true}))
        }
        "theme_market_list" => {
            let rt = tokio::runtime::Runtime::new().map_err(|e| bad(e.to_string()))?;
            rt.block_on(theme::theme_market_list()).map_err(bad)
        }
        "theme_market_get" => {
            let rt = tokio::runtime::Runtime::new().map_err(|e| bad(e.to_string()))?;
            rt.block_on(theme::theme_market_get(s("id"))).map_err(bad)
        }
        "shutdown" => Ok(json!({"ok": true, "shutdown": true})),
        _ => Err((-32601, format!("未知方法：{method}"))),
    }
}

/// 一行一个 JSON 请求；响应也是一行。错误放在 error 字段，不让客户端解析 stderr。
pub fn serve() -> Result<(), String> {
    let stdin = std::io::stdin();
    let mut stdout = std::io::stdout();
    let mut shutdown = false;
    for line in stdin.lock().lines() {
        let line = match line {
            Ok(l) => l,
            Err(_) => break,
        };
        let line = line.trim();
        if line.is_empty() {
            continue;
        }
        let req: Value = match serde_json::from_str(line) {
            Ok(v) => v,
            Err(e) => {
                let resp = json!({"jsonrpc":"2.0","id":null,"error":{"code":-32700,"message":format!("JSON 解析失败：{e}")}});
                writeln!(stdout, "{}", serde_json::to_string(&resp).unwrap()).ok();
                stdout.flush().ok();
                continue;
            }
        };
        let id = req.get("id").cloned().unwrap_or(Value::Null);
        let method = req.get("method").and_then(Value::as_str).unwrap_or("");
        let params = req.get("params").cloned().unwrap_or_else(|| json!({}));
        let (result, error) = match dispatch(method, &params) {
            Ok(v) => (Some(v), None),
            Err((code, msg)) => (None, Some(json!({"code": code, "message": msg}))),
        };
        let resp = match (result, error) {
            (Some(v), _) => {
                if method == "shutdown" {
                    shutdown = true;
                }
                json!({"jsonrpc":"2.0","id":id,"result":v})
            }
            (_, Some(e)) => json!({"jsonrpc":"2.0","id":id,"error":e}),
            _ => unreachable!(),
        };
        writeln!(stdout, "{}", serde_json::to_string(&resp).unwrap()).ok();
        stdout.flush().ok();
        if shutdown {
            break;
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::dispatch;
    use serde_json::json;

    #[test]
    fn ping_and_unknown_method() {
        assert!(dispatch("ping", &json!({})).is_ok());
        assert_eq!(dispatch("nope", &json!({})).unwrap_err().0, -32601);
    }

    #[test]
    fn launch_requires_version() {
        assert!(dispatch("launch", &json!({})).is_err());
    }
}
