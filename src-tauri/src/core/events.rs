//! 事件出口：Tauri 用 AppHandle，RPC 用 stdout notification，CLI/测试用空实现。

use std::sync::Arc;

pub trait EventSink: Send + Sync {
    fn progress(&self, task: &str, label: &str, frac: f64, done: u64, total: u64);
}

pub struct NullSink;

impl EventSink for NullSink {
    fn progress(&self, _task: &str, _label: &str, _frac: f64, _done: u64, _total: u64) {}
}

pub struct TauriSink(pub tauri::AppHandle);

impl EventSink for TauriSink {
    fn progress(&self, task: &str, label: &str, frac: f64, done: u64, total: u64) {
        use tauri::Emitter;
        let _ = self.0.emit(
            "progress",
            serde_json::json!({
                "task": task,
                "label": label,
                "frac": frac,
                "done": done,
                "total": total,
            }),
        );
    }
}

/// RPC 任务进度：写 `task.progress` 通知，不占用请求 id。
#[allow(dead_code)]
#[derive(Clone)]
pub struct RpcSink {
    pub task_id: String,
}

#[allow(dead_code)]
impl EventSink for RpcSink {
    fn progress(&self, _task: &str, label: &str, frac: f64, done: u64, total: u64) {
        crate::core::tasks::update_progress(&self.task_id, label, frac, done, total);
        let ev = serde_json::json!({
            "jsonrpc": "2.0",
            "method": "task.progress",
            "params": {
                "taskId": self.task_id,
                "label": label,
                "frac": frac,
                "done": done,
                "total": total,
            }
        });
        let _ = crate::core::stdout::write_line(&ev);
    }
}

pub fn sink_for(app: Option<tauri::AppHandle>) -> Arc<dyn EventSink> {
    if let Some(app) = app {
        return Arc::new(TauriSink(app));
    }
    Arc::new(NullSink)
}
