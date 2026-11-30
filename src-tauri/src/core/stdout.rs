//! JSON-RPC 的唯一 stdout 写者。
//!
//! 库内禁止直接 `println!`（由 clippy 强制）；所有响应/通知都从这同一把锁写出，
//! 保证并发任务不会把两行 JSON 拼在一起。

use std::io::Write;
use std::sync::Mutex;

use serde_json::Value;

static WRITE_LOCK: Mutex<()> = Mutex::new(());

pub fn write_line(value: &Value) -> std::io::Result<()> {
    let line = serde_json::to_string(value)
        .map_err(|e| std::io::Error::new(std::io::ErrorKind::InvalidData, e))?;
    let _guard = WRITE_LOCK.lock().unwrap_or_else(|e| e.into_inner());
    let mut out = std::io::stdout().lock();
    out.write_all(line.as_bytes())?;
    out.write_all(b"\n")?;
    out.flush()
}
