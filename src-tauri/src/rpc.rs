//! 原生 UI 的本地 JSON-RPC 服务：`glassmc --rpc`。
//!
//! 一行一个 JSON；响应与通知都从 `core::stdout` 单写者输出。读线程只解析请求，
//! 实际执行放到独立线程，避免安装/下载这类长任务堵死心跳与取消。

use std::io::BufRead;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::Arc;
use std::time::Duration;

use serde_json::{json, Value};

use crate::core;
use crate::core::events::RpcSink;
use crate::{
    account, autoupdate, commands, community, config, diagnostics, game, install, java, javadl,
    launch, loader, manifest, modpack, modrinth, mods_advanced, paths, saves, servers, terracotta,
    theme, tweaks, update,
};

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
    let built = core::boot::runtime().block_on(async {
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

fn method_list() -> Value {
    json!([
        "ping",
        "bootstrap",
        "list_versions",
        "list_accounts",
        "list_java",
        "get_config",
        "save_config",
        "add_offline_account",
        "remove_account",
        "set_active_account",
        "launch",
        "game_status",
        "kill_game",
        "read_log",
        "theme_get",
        "theme_save",
        "theme_reset",
        "theme_market_list",
        "theme_market_get",
        "rpc_methods",
        "tasks_list",
        "task_status",
        "tasks_cancel",
        "install_start",
        "versions_remote",
        "list_remote",
        "version_detail",
        "version_delete",
        "loader_versions",
        "java_candidates",
        "loader_install_start",
        "java_install_start",
        "java_remove",
        "mods_scan",
        "mods_dir",
        "mods_toggle",
        "mods_delete",
        "mods_conflicts",
        "saves_list",
        "saves_list_backups",
        "saves_backup",
        "saves_restore",
        "saves_delete_backup",
        "saves_datapacks",
        "screenshots_list",
        "modpack_inspect",
        "modpack_list",
        "modpack_export",
        "modpack_import_start",
        "frp_status",
        "frp_config_get",
        "frp_config_save",
        "frp_start",
        "frp_stop",
        "frp_log",
        "frp_download",
        "tweaks_get",
        "tweaks_set",
        "memory_recommend",
        "tweaks_assist_list",
        "tweaks_fast_bench",
        "community_share_export",
        "community_share_text",
        "community_mcbbs_template",
        "community_mcbbs_set",
        "update_check",
        "autoupdate_config",
        "autoupdate_status",
        "diagnostics_crash",
        "diagnostics_cleanup_scan",
        "diagnostics_logs_export",
        "tc_snapshot",
        "tc_refresh",
        "tc_create_room",
        "tc_join_room",
        "tc_leave",
        "servers_list",
        "servers_add",
        "servers_remove",
        "servers_pin",
        "servers_ping_all",
        "modrinth_search",
        "modrinth_versions",
        "modrinth_install_start",
        "shutdown"
    ])
}

fn task_notify(method: &str, task_id: &str, extra: Value) {
    let mut params = serde_json::Map::new();
    params.insert("taskId".into(), Value::String(task_id.to_string()));
    if let Some(obj) = extra.as_object() {
        for (k, v) in obj {
            params.insert(k.clone(), v.clone());
        }
    }
    let _ = crate::core::stdout::write_line(&json!({
        "jsonrpc": "2.0",
        "method": method,
        "params": Value::Object(params),
    }));
}

fn start_install(version_id: String) -> Result<Value, (i64, String)> {
    if version_id.trim().is_empty() {
        return Err((-32602, "versionId 不能为空".into()));
    }
    let task_id = crate::core::tasks::new_id("install");
    let cancel = crate::core::tasks::register(&task_id, "install_start");
    let sink = std::sync::Arc::new(RpcSink {
        task_id: task_id.clone(),
    });
    task_notify("task.started", &task_id, json!({"method": "install_start"}));
    let cfg = config::load();
    let id_for_task = task_id.clone();
    crate::core::boot::runtime().spawn(async move {
        let fut = install::install_version_with_sink(sink, &version_id, &cfg);
        tokio::select! {
            res = fut => {
                match res {
                    Ok(outcome) => {
                        crate::core::tasks::finish(&id_for_task, "done", None);
                        task_notify("task.done", &id_for_task, serde_json::to_value(outcome).unwrap_or(Value::Null));
                    }
                    Err(e) => {
                        crate::core::tasks::finish(&id_for_task, "error", Some(&e));
                        task_notify("task.error", &id_for_task, json!({"code": -32000, "message": e}));
                    }
                }
            }
            _ = crate::core::tasks::wait_cancelled(cancel.clone()) => {
                crate::core::tasks::finish(&id_for_task, "cancelled", Some("已取消"));
                task_notify("task.error", &id_for_task, json!({"code": -32010, "message": "已取消"}));
            }
        }
    });
    Ok(json!({"taskId": task_id}))
}

fn start_loader(
    kind: String,
    game: String,
    loader_version: String,
) -> Result<Value, (i64, String)> {
    if kind.trim().is_empty() || game.trim().is_empty() || loader_version.trim().is_empty() {
        return Err((-32602, "kind/game/loaderVersion 不能为空".into()));
    }
    let task_id = crate::core::tasks::new_id("loader");
    let cancel = crate::core::tasks::register(&task_id, "loader_install_start");
    let sink = std::sync::Arc::new(RpcSink {
        task_id: task_id.clone(),
    });
    task_notify(
        "task.started",
        &task_id,
        json!({"method": "loader_install_start"}),
    );
    let cfg = config::load();
    let id_for_task = task_id.clone();
    crate::core::boot::runtime().spawn(async move {
        let fut = loader::install_with_sink(sink, &kind, &game, &loader_version, &cfg);
        tokio::select! {
            res = fut => match res {
                Ok(version_id) => {
                    crate::core::tasks::finish(&id_for_task, "done", None);
                    task_notify("task.done", &id_for_task, json!({"versionId": version_id}));
                }
                Err(e) => {
                    crate::core::tasks::finish(&id_for_task, "error", Some(&e));
                    task_notify("task.error", &id_for_task, json!({"code": -32000, "message": e}));
                }
            },
            _ = crate::core::tasks::wait_cancelled(cancel.clone()) => {
                crate::core::tasks::finish(&id_for_task, "cancelled", Some("已取消"));
                task_notify("task.error", &id_for_task, json!({"code": -32010, "message": "已取消"}));
            }
        }
    });
    Ok(json!({"taskId": task_id}))
}

fn start_java(feature: u32) -> Result<Value, (i64, String)> {
    if feature == 0 {
        return Err((-32602, "feature 不合法".into()));
    }
    let task_id = crate::core::tasks::new_id("java");
    let cancel = crate::core::tasks::register(&task_id, "java_install_start");
    let sink = std::sync::Arc::new(RpcSink {
        task_id: task_id.clone(),
    });
    task_notify(
        "task.started",
        &task_id,
        json!({"method": "java_install_start"}),
    );
    let cfg = config::load();
    let id_for_task = task_id.clone();
    crate::core::boot::runtime().spawn(async move {
        let fut = javadl::install_with_sink(sink, feature, &cfg.java_mirror);
        tokio::select! {
            res = fut => match res {
                Ok(java) => {
                    crate::core::tasks::finish(&id_for_task, "done", None);
                    task_notify("task.done", &id_for_task, serde_json::to_value(java).unwrap_or(Value::Null));
                }
                Err(e) => {
                    crate::core::tasks::finish(&id_for_task, "error", Some(&e));
                    task_notify("task.error", &id_for_task, json!({"code": -32000, "message": e}));
                }
            },
            _ = crate::core::tasks::wait_cancelled(cancel.clone()) => {
                crate::core::tasks::finish(&id_for_task, "cancelled", Some("已取消"));
                task_notify("task.error", &id_for_task, json!({"code": -32010, "message": "已取消"}));
            }
        }
    });
    Ok(json!({"taskId": task_id}))
}

fn start_modpack_import(params: &Value) -> Result<Value, (i64, String)> {
    let path = params
        .get("path")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_string();
    if path.is_empty() {
        return Err((-32602, "path 不能为空".into()));
    }
    let name = params
        .get("name")
        .and_then(Value::as_str)
        .map(str::to_string);
    let task_id = crate::core::tasks::new_id("modpack");
    let cancel = crate::core::tasks::register(&task_id, "modpack_import_start");
    let sink = std::sync::Arc::new(RpcSink {
        task_id: task_id.clone(),
    });
    task_notify(
        "task.started",
        &task_id,
        json!({"method": "modpack_import_start"}),
    );
    let id_for_task = task_id.clone();
    crate::core::boot::runtime().spawn(async move {
        let fut = modpack::import_with_sink(sink, &path, name);
        tokio::select! {
            res = fut => match res {
                Ok(record) => {
                    crate::core::tasks::finish(&id_for_task, "done", None);
                    task_notify("task.done", &id_for_task, serde_json::to_value(record).unwrap_or(Value::Null));
                }
                Err(e) => {
                    crate::core::tasks::finish(&id_for_task, "error", Some(&e));
                    task_notify("task.error", &id_for_task, json!({"code": -32000, "message": e}));
                }
            },
            _ = crate::core::tasks::wait_cancelled(cancel.clone()) => {
                crate::core::tasks::finish(&id_for_task, "cancelled", Some("已取消"));
                task_notify("task.error", &id_for_task, json!({"code": -32010, "message": "已取消"}));
            }
        }
    });
    Ok(json!({"taskId": task_id}))
}

fn start_mod_install(params: &Value) -> Result<Value, (i64, String)> {
    let get = |k: &str| {
        params
            .get(k)
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_string()
    };
    let version_id = get("versionId");
    let project_id = get("projectId");
    if version_id.is_empty() || project_id.is_empty() {
        return Err((-32602, "versionId/projectId 不能为空".into()));
    }
    let game = get("game");
    let loader = get("loader");
    let mr_version = params
        .get("mrVersion")
        .and_then(Value::as_str)
        .map(str::to_string);
    let include_optional = params
        .get("includeOptional")
        .and_then(Value::as_bool)
        .unwrap_or(false);

    let task_id = crate::core::tasks::new_id("mod");
    let cancel = crate::core::tasks::register(&task_id, "modrinth_install_start");
    let sink = std::sync::Arc::new(RpcSink {
        task_id: task_id.clone(),
    });
    task_notify(
        "task.started",
        &task_id,
        json!({"method": "modrinth_install_start"}),
    );
    let id_for_task = task_id.clone();
    crate::core::boot::runtime().spawn(async move {
        let fut = modrinth::install_mod_with_sink(
            sink,
            &version_id,
            &project_id,
            &game,
            &loader,
            mr_version.as_deref(),
            include_optional,
        );
        tokio::select! {
            res = fut => match res {
                Ok(report) => {
                    crate::core::tasks::finish(&id_for_task, "done", None);
                    task_notify("task.done", &id_for_task, serde_json::to_value(report).unwrap_or(Value::Null));
                }
                Err(e) => {
                    crate::core::tasks::finish(&id_for_task, "error", Some(&e));
                    task_notify("task.error", &id_for_task, json!({"code": -32000, "message": e}));
                }
            },
            _ = crate::core::tasks::wait_cancelled(cancel.clone()) => {
                crate::core::tasks::finish(&id_for_task, "cancelled", Some("已取消"));
                task_notify("task.error", &id_for_task, json!({"code": -32010, "message": "已取消"}));
            }
        }
    });
    Ok(json!({"taskId": task_id}))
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
        "rpc_methods" => Ok(method_list()),
        "tasks_list" => {
            serde_json::to_value(crate::core::tasks::list()).map_err(|e| bad(e.to_string()))
        }
        "task_status" => match crate::core::tasks::info(&s("taskId")) {
            Some(info) => serde_json::to_value(info).map_err(|e| bad(e.to_string())),
            None => Err(bad("没有这个任务".into())),
        },
        "tasks_cancel" => {
            let id = s("taskId");
            Ok(json!({"ok": crate::core::tasks::cancel(&id), "taskId": id}))
        }
        "install_start" => start_install(s("versionId")),
        "loader_install_start" => start_loader(s("kind"), s("game"), s("loaderVersion")),
        "java_install_start" => {
            start_java(params.get("feature").and_then(Value::as_u64).unwrap_or(0) as u32)
        }
        "java_remove" => {
            javadl::remove(params.get("feature").and_then(Value::as_u64).unwrap_or(0) as u32)
                .map_err(bad)?;
            Ok(json!({"ok": true}))
        }
        "versions_remote" | "list_remote" => {
            let cfg = config::load();
            let include_snapshots = params
                .get("includeSnapshots")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let list = core::boot::runtime()
                .block_on(manifest::fetch_manifest(&cfg))
                .map_err(bad)?
                .versions
                .into_iter()
                .filter(|v| include_snapshots || v.kind == "release")
                .collect::<Vec<_>>();
            serde_json::to_value(list).map_err(|e| bad(e.to_string()))
        }
        "version_detail" => {
            let cfg = config::load();
            core::boot::runtime()
                .block_on(install::version_detail(&s("versionId"), &cfg))
                .map_err(bad)
                .and_then(|v| serde_json::to_value(v).map_err(|e| bad(e.to_string())))
        }
        "version_delete" => {
            install::delete_version(&s("versionId")).map_err(bad)?;
            Ok(json!({"ok": true}))
        }
        "loader_versions" => core::boot::runtime()
            .block_on(loader::versions(&s("kind"), &s("game")))
            .map_err(bad)
            .and_then(|v| serde_json::to_value(v).map_err(|e| bad(e.to_string()))),
        "java_candidates" => {
            serde_json::to_value(javadl::candidates()).map_err(|e| bad(e.to_string()))
        }
        "mods_scan" => serde_json::to_value(modrinth::scan_mods(&s("versionId")))
            .map_err(|e| bad(e.to_string())),
        "mods_dir" => Ok(json!(modrinth::mods_dir(&s("versionId")).to_string_lossy())),
        "mods_toggle" => {
            let path = s("path");
            let enabled = params
                .get("enabled")
                .and_then(Value::as_bool)
                .unwrap_or(true);
            let next = modrinth::set_mod_enabled(&path, enabled).map_err(bad)?;
            Ok(json!({"path": next}))
        }
        "mods_delete" => {
            modrinth::delete_mod(&s("path")).map_err(bad)?;
            Ok(json!({"ok": true}))
        }
        "mods_conflicts" => serde_json::to_value(mods_advanced::mods_conflicts(s("versionId")))
            .map_err(|e| bad(e.to_string())),
        "saves_list" => {
            serde_json::to_value(saves::saves_list(s("versionId"))).map_err(|e| bad(e.to_string()))
        }
        "saves_list_backups" => serde_json::to_value(saves::saves_list_backups(s("versionId")))
            .map_err(|e| bad(e.to_string())),
        "screenshots_list" => serde_json::to_value(saves::screenshots_list(s("versionId")))
            .map_err(|e| bad(e.to_string())),
        "modpack_inspect" => {
            serde_json::to_value(modpack::inspect(&s("path"))).map_err(|e| bad(e.to_string()))
        }
        "modpack_list" => {
            serde_json::to_value(modpack::list_imported()).map_err(|e| bad(e.to_string()))
        }
        "modpack_export" => {
            let out = modpack::export(
                &s("versionId"),
                &s("destination"),
                &s("name"),
                &s("summary"),
            )
            .map_err(bad)?;
            Ok(json!({"path": out}))
        }
        "modpack_import_start" => start_modpack_import(params),
        "frp_status" => serde_json::to_value(servers::frp_status()).map_err(|e| bad(e.to_string())),
        "frp_config_get" => {
            serde_json::to_value(servers::frp_config_get()).map_err(|e| bad(e.to_string()))
        }
        "frp_config_save" => {
            let cfg: servers::FrpConfig =
                serde_json::from_value(p("config")).map_err(|e| bad(e.to_string()))?;
            serde_json::to_value(servers::frp_config_save(cfg).map_err(bad)?)
                .map_err(|e| bad(e.to_string()))
        }
        "frp_start" => Ok(json!({"pid": servers::frp_start().map_err(bad)?})),
        "frp_stop" => Ok(json!({"stopped": servers::frp_stop().map_err(bad)?})),
        "frp_log" => Ok(json!({"log": servers::frp_log()})),
        "frp_download" => core::boot::runtime()
            .block_on(servers::frp_download())
            .map(|p| json!({"path": p}))
            .map_err(bad),
        "tweaks_get" => {
            serde_json::to_value(tweaks::tweak_prefs_get()).map_err(|e| bad(e.to_string()))
        }
        "tweaks_set" => serde_json::to_value(tweaks::tweak_prefs_set(p("patch")).map_err(bad)?)
            .map_err(|e| bad(e.to_string())),
        "memory_recommend" => {
            serde_json::to_value(tweaks::memory_recommend(s("versionId")).map_err(bad)?)
                .map_err(|e| bad(e.to_string()))
        }
        "tweaks_assist_list" => {
            serde_json::to_value(tweaks::assist_packs_list()).map_err(|e| bad(e.to_string()))
        }
        "tweaks_fast_bench" => {
            serde_json::to_value(tweaks::fast_core_bench()).map_err(|e| bad(e.to_string()))
        }
        "community_share_export" => {
            serde_json::to_value(community::share_export(s("versionId")).map_err(bad)?)
                .map_err(|e| bad(e.to_string()))
        }
        "community_share_text" => {
            Ok(json!({"text": community::share_text(s("versionId")).map_err(bad)?}))
        }
        "community_mcbbs_template" => Ok(json!({"text": community::mcbbs_template_get()})),
        "community_mcbbs_set" => {
            community::mcbbs_template_set(s("template")).map_err(bad)?;
            Ok(json!({"ok": true}))
        }
        "update_check" => core::boot::runtime()
            .block_on(update::check())
            .map_err(bad)
            .and_then(|v| serde_json::to_value(v).map_err(|e| bad(e.to_string()))),
        "autoupdate_config" => {
            serde_json::to_value(autoupdate::auto_config_get()).map_err(|e| bad(e.to_string()))
        }
        "autoupdate_status" => {
            serde_json::to_value(autoupdate::auto_status()).map_err(|e| bad(e.to_string()))
        }
        "diagnostics_crash" => serde_json::to_value(diagnostics::crash_explain(s("versionId")))
            .map_err(|e| bad(e.to_string())),
        "diagnostics_cleanup_scan" => {
            serde_json::to_value(diagnostics::cleanup_scan(s("versionId")))
                .map_err(|e| bad(e.to_string()))
        }
        "diagnostics_logs_export" => {
            Ok(json!({"path": diagnostics::logs_export(s("versionId")).map_err(bad)?}))
        }
        "tc_snapshot" => {
            serde_json::to_value(terracotta::snapshot()).map_err(|e| bad(e.to_string()))
        }
        "tc_refresh" => core::boot::runtime()
            .block_on(terracotta::refresh())
            .map_err(bad),
        "tc_create_room" => {
            let player = s("player");
            core::boot::runtime()
                .block_on(terracotta::create_room(&player))
                .map_err(bad)
        }
        "tc_join_room" => {
            let room = s("room");
            let player = s("player");
            core::boot::runtime()
                .block_on(terracotta::join_room(&room, &player))
                .map_err(bad)
        }
        "tc_leave" => core::boot::runtime()
            .block_on(terracotta::leave())
            .map_err(bad),
        "servers_list" => {
            serde_json::to_value(servers::servers_list()).map_err(|e| bad(e.to_string()))
        }
        "servers_add" => serde_json::to_value(servers::servers_add(
            s("name"),
            s("address"),
            params.get("port").and_then(Value::as_u64).unwrap_or(25565) as u16,
        ))
        .map_err(|e| bad(e.to_string())),
        "servers_remove" => {
            serde_json::to_value(servers::servers_remove(s("id"))).map_err(|e| bad(e.to_string()))
        }
        "servers_pin" => serde_json::to_value(servers::servers_pin(
            s("id"),
            params
                .get("pinned")
                .and_then(Value::as_bool)
                .unwrap_or(false),
        ))
        .map_err(|e| bad(e.to_string())),
        "servers_ping_all" => core::boot::runtime()
            .block_on(servers::servers_ping_all())
            .into_iter()
            .map(|v| serde_json::to_value(v).map_err(|e| bad(e.to_string())))
            .collect::<Result<Vec<_>, _>>()
            .map(Value::Array),
        "modrinth_search" => {
            let query = s("query");
            let game = params
                .get("game")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string();
            let loader = params
                .get("loader")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string();
            let offset = params.get("offset").and_then(Value::as_u64).unwrap_or(0) as u32;
            let (hits, total) = core::boot::runtime()
                .block_on(modrinth::search(&query, &game, &loader, offset, 20))
                .map_err(bad)?;
            Ok(json!({"hits": hits, "total": total}))
        }
        "modrinth_install_start" => start_mod_install(params),
        "modrinth_versions" => {
            let game = params
                .get("game")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string();
            let loader = params
                .get("loader")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_string();
            core::boot::runtime()
                .block_on(modrinth::versions(&s("projectId"), &game, &loader))
                .map_err(bad)
                .and_then(|v| serde_json::to_value(v).map_err(|e| bad(e.to_string())))
        }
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
            let v = theme::normalize(p("theme"));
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
        "theme_market_list" => core::boot::runtime()
            .block_on(theme::theme_market_list())
            .map_err(bad),
        "theme_market_get" => core::boot::runtime()
            .block_on(theme::theme_market_get(s("id")))
            .map(theme::normalize)
            .map_err(bad),
        "shutdown" => Ok(json!({"ok": true, "shutdown": true})),
        _ => Err((-32601, format!("未知方法：{method}"))),
    }
}

fn handle(req: Value) -> (Value, bool) {
    let id = req.get("id").cloned().unwrap_or(Value::Null);
    let method = req.get("method").and_then(Value::as_str).unwrap_or("");
    let params = req.get("params").cloned().unwrap_or_else(|| json!({}));
    match dispatch(method, &params) {
        Ok(v) => {
            let shutdown = method == "shutdown";
            (json!({"jsonrpc":"2.0","id":id,"result":v}), shutdown)
        }
        Err((code, msg)) => (
            json!({"jsonrpc":"2.0","id":id,"error":{"code":code,"message":msg}}),
            false,
        ),
    }
}

/// 一行一个 JSON 请求；响应可乱序，客户端按 id 匹配。每行都由单写者输出。
pub fn serve() -> Result<(), String> {
    core::boot::ensure_ready();

    let stdin = std::io::stdin();
    let running = Arc::new(AtomicBool::new(true));
    let inflight = Arc::new(AtomicUsize::new(0));

    for line in stdin.lock().lines() {
        if !running.load(Ordering::Relaxed) {
            break;
        }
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
                let _ = core::stdout::write_line(&resp);
                continue;
            }
        };

        // shutdown 必须先同步回包，否则主线程还阻塞在读 stdin，客户端会一直等。
        if req.get("method").and_then(Value::as_str) == Some("shutdown") {
            let (resp, _) = handle(req);
            let _ = core::stdout::write_line(&resp);
            running.store(false, Ordering::Relaxed);
            break;
        }

        inflight.fetch_add(1, Ordering::Relaxed);
        let running = running.clone();
        let inflight = inflight.clone();
        std::thread::spawn(move || {
            let (resp, _shutdown) = handle(req);
            let _ = core::stdout::write_line(&resp);
            let _ = running;
            inflight.fetch_sub(1, Ordering::Relaxed);
        });
    }

    // 给正在执行的请求一点收尾时间，避免直接退出截断响应。
    let deadline = std::time::Instant::now() + Duration::from_secs(3);
    while inflight.load(Ordering::Relaxed) > 0 && std::time::Instant::now() < deadline {
        std::thread::sleep(Duration::from_millis(10));
    }
    Ok(())
}

/// 给 `--dump-contract` / CI 用的稳定方法清单。
pub fn methods_json() -> Value {
    method_list()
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
