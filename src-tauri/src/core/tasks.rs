//! RPC 长任务：taskId、进度、取消。
//!
//! 取消采用 tokio::sync::watch；任务体在 select! 里被 drop，从而停止后续下载。
//! 任务表只保存活动任务，完成/取消后移除。

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Mutex, OnceLock};

use tokio::sync::watch;

struct Registry {
    seq: AtomicU64,
    tasks: Mutex<HashMap<String, watch::Sender<bool>>>,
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
pub fn register(id: &str) -> watch::Receiver<bool> {
    let (tx, rx) = watch::channel(false);
    registry()
        .tasks
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .insert(id.to_string(), tx);
    rx
}

pub fn cancel(id: &str) -> bool {
    let map = registry().tasks.lock().unwrap_or_else(|e| e.into_inner());
    if let Some(tx) = map.get(id) {
        let _ = tx.send(true);
        true
    } else {
        false
    }
}

pub fn remove(id: &str) {
    registry()
        .tasks
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .remove(id);
}

pub fn list() -> Vec<String> {
    let map = registry().tasks.lock().unwrap_or_else(|e| e.into_inner());
    map.keys().cloned().collect()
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
