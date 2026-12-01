//! RPC 长任务：taskId、进度、取消、状态查询。
//!
//! 取消采用 tokio::sync::watch；任务体在 select! 里被 drop，从而停止后续下载。
//! 完成的任务保留状态，供原生端断线重连/轮询读取。

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex, OnceLock};

use serde::Serialize;
use tokio::sync::watch;

#[derive(Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct TaskInfo {
    pub task_id: String,
    pub method: String,
    pub status: String,
    pub label: String,
    pub frac: f64,
    pub done: u64,
    pub total: u64,
    pub error: String,
}

struct Entry {
    cancel: watch::Sender<bool>,
    info: Mutex<TaskInfo>,
}

struct Registry {
    seq: AtomicU64,
    tasks: Mutex<HashMap<String, Arc<Entry>>>,
}

fn registry() -> &'static Registry {
    static R: OnceLock<Registry> = OnceLock::new();
    R.get_or_init(|| Registry {
        seq: AtomicU64::new(1),
        tasks: Mutex::new(HashMap::new()),
    })
}

pub fn new_id(prefix: &str) -> String {
    let n = registry().seq.fetch_add(1, Ordering::Relaxed);
    format!("{prefix}-{}-{n}", std::process::id())
}

/// 注册任务并返回取消信号接收端。
pub fn register(id: &str, method: &str) -> watch::Receiver<bool> {
    let (tx, rx) = watch::channel(false);
    let entry = Arc::new(Entry {
        cancel: tx,
        info: Mutex::new(TaskInfo {
            task_id: id.to_string(),
            method: method.to_string(),
            status: "running".into(),
            label: String::new(),
            frac: 0.0,
            done: 0,
            total: 0,
            error: String::new(),
        }),
    });
    registry()
        .tasks
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .insert(id.to_string(), entry);
    rx
}

pub fn update_progress(id: &str, label: &str, frac: f64, done: u64, total: u64) {
    if let Some(entry) = registry()
        .tasks
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .get(id)
        .cloned()
    {
        let mut info = entry.info.lock().unwrap_or_else(|e| e.into_inner());
        info.label = label.to_string();
        info.frac = frac;
        info.done = done;
        info.total = total;
    }
}

pub fn finish(id: &str, status: &str, error: Option<&str>) {
    if let Some(entry) = registry()
        .tasks
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .get(id)
        .cloned()
    {
        let mut info = entry.info.lock().unwrap_or_else(|e| e.into_inner());
        info.status = status.to_string();
        if let Some(e) = error {
            info.error = e.to_string();
        }
        if status == "done" {
            info.frac = 1.0;
        }
    }
}

pub fn cancel(id: &str) -> bool {
    let entry = registry()
        .tasks
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .get(id)
        .cloned();
    match entry {
        Some(e) => {
            let _ = e.cancel.send(true);
            true
        }
        None => false,
    }
}

pub fn info(id: &str) -> Option<TaskInfo> {
    registry()
        .tasks
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .get(id)
        .map(|e| e.info.lock().unwrap_or_else(|x| x.into_inner()).clone())
}

pub fn list() -> Vec<TaskInfo> {
    let map = registry().tasks.lock().unwrap_or_else(|e| e.into_inner());
    map.values()
        .map(|e| e.info.lock().unwrap_or_else(|x| x.into_inner()).clone())
        .collect()
}

/// 等待取消；任务被移除/通道关闭时返回。
pub async fn wait_cancelled(mut rx: watch::Receiver<bool>) {
    loop {
        if *rx.borrow() {
            return;
        }
        if rx.changed().await.is_err() {
            return;
        }
    }
}
