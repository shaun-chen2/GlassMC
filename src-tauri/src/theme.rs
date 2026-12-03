//! 主题存储与在线主题市场。
//!
//! 主题本身是一个 JSON（颜色、透明度、圆角、布局、字体、元素覆盖、自定义 CSS），
//! 前端 `theme.js` 负责把它翻译成 CSS 变量；这里只负责：
//! - 落盘到 `data_root/feature-data/theme.json`；
//! - 校验大小/结构，避免导入一个几百 MB 的 JSON 把界面卡死；
//! - 从官网静态目录读取主题市场列表与单个主题（无后端，投稿走 GitHub）。

use serde_json::Value;
use std::path::Path;

use crate::net;
use crate::store;

const KEY: &str = "theme";
const MARKET_BASE: &str = "https://glassmc.shuan.uk/themes";
/// 单个主题上限：正常主题 5~30 KB，512 KB 足够容纳复杂覆盖。
const MAX_THEME_BYTES: usize = 512 * 1024;
const MAX_INDEX_BYTES: usize = 256 * 1024;

/// 读取原始主题 JSON；不存在或损坏时返回 None（前端会用默认主题/首启引导）。
/// 统一把纯黑改成品牌墨色 #121212（含阴影里的 rgba(0,0,0)）。
pub fn normalize(mut v: Value) -> Value {
    fn walk(node: &mut Value) {
        match node {
            Value::String(s) => {
                let lower = s.trim().to_ascii_lowercase();
                if lower == "#000000" || lower == "#000" || lower == "black" || lower == "#1d1d1f" {
                    *s = "#121212".into();
                    return;
                }
                let migrated = match lower.as_str() {
                    "#101d33" => Some("#222222"),
                    "#4a5d75" => Some("#333333"),
                    "#6e8098" => Some("#555555"),
                    "#1a304e" => Some("#333333"),
                    _ => None,
                };
                if let Some(next) = migrated {
                    *s = next.into();
                    return;
                }
                let next = s
                    .replace("rgba(0, 0, 0,", "rgba(18,18,18,")
                    .replace("rgba(0,0,0,", "rgba(18,18,18,")
                    .replace("rgb(0, 0, 0)", "rgb(18,18,18)")
                    .replace("rgb(0,0,0)", "rgb(18,18,18)");
                if next != *s {
                    *s = next;
                }
            }
            Value::Array(list) => list.iter_mut().for_each(walk),
            Value::Object(map) => map.values_mut().for_each(walk),
            _ => {}
        }
    }
    walk(&mut v);
    v
}

pub fn load_raw() -> Option<Value> {
    let p = store::json_path(KEY);
    if !p.is_file() {
        return None;
    }
    let text = std::fs::read_to_string(p).ok()?;
    let value: Value = serde_json::from_str(&text).ok()?;
    Some(normalize(value))
}

fn validate_theme(v: &Value) -> Result<(), String> {
    if !v.is_object() {
        return Err("主题必须是一个 JSON 对象".into());
    }
    let size = serde_json::to_vec(v).map(|b| b.len()).unwrap_or(0);
    if size > MAX_THEME_BYTES {
        return Err(format!(
            "主题过大（{} KB），上限 {} KB",
            size / 1024,
            MAX_THEME_BYTES / 1024
        ));
    }
    let schema = v.get("schema").and_then(Value::as_u64).unwrap_or(0);
    if schema == 0 {
        return Err("缺少 schema 字段（应为 1）".into());
    }
    if let Some(name) = v.get("name") {
        if !name.is_string() {
            return Err("name 必须是字符串".into());
        }
    }
    if let Some(css) = v.get("customCss").and_then(Value::as_str) {
        if css.len() > 100_000 {
            return Err("customCss 过长（上限 100 KB）".into());
        }
    }
    if let Some(list) = v.get("overrides") {
        let arr = list.as_array().ok_or("overrides 必须是数组")?;
        if arr.len() > 300 {
            return Err("元素覆盖最多 300 条".into());
        }
        for item in arr {
            if !item.is_object() {
                return Err("overrides 里的每一项必须是对象".into());
            }
        }
    }
    Ok(())
}

#[tauri::command]
pub fn theme_get() -> Option<Value> {
    load_raw()
}

pub fn save_raw(theme: &Value) -> Result<(), String> {
    validate_theme(theme)?;
    store::save(KEY, &normalize(theme.clone()))
}

#[tauri::command]
pub fn theme_save(theme: Value) -> Result<Value, String> {
    let theme = normalize(theme);
    save_raw(&theme)?;
    Ok(theme)
}

#[tauri::command]
pub fn theme_reset() -> Result<(), String> {
    let p = store::json_path(KEY);
    if p.is_file() {
        std::fs::remove_file(&p).map_err(|e| format!("删除主题失败：{e}"))?;
    }
    Ok(())
}

async fn fetch_json(url: &str, max_bytes: usize) -> Result<Value, String> {
    let resp = net::client()
        .get(url)
        .timeout(std::time::Duration::from_secs(12))
        .send()
        .await
        .map_err(|e| format!("连接主题市场失败：{e}"))?;
    let status = resp.status().as_u16();
    if !(200..300).contains(&status) {
        return Err(format!("主题市场返回 HTTP {status}"));
    }
    let bytes = resp
        .bytes()
        .await
        .map_err(|e| format!("读取主题市场失败：{e}"))?;
    if bytes.len() > max_bytes {
        return Err("主题文件过大，已拒绝加载".into());
    }
    serde_json::from_slice(&bytes).map_err(|e| format!("主题 JSON 解析失败：{e}"))
}

/// 市场索引：`{base}/index.json`，包含主题列表与预览色。
#[tauri::command]
pub async fn theme_market_list() -> Result<Value, String> {
    fetch_json(&format!("{MARKET_BASE}/index.json"), MAX_INDEX_BYTES).await
}

/// 只允许字母数字、下划线、连字符，避免拼出 ../ 之类的路径。
#[tauri::command]
pub async fn theme_market_get(id: String) -> Result<Value, String> {
    let id = id.trim();
    if id.is_empty()
        || id.len() > 64
        || !id
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
    {
        return Err("主题 id 不合法".into());
    }
    let v = fetch_json(&format!("{MARKET_BASE}/{id}.json"), MAX_THEME_BYTES).await?;
    validate_theme(&v)?;
    Ok(v)
}

/// 供 `bootstrap` 使用：主题文件在启动时就带上，避免二次 IPC 造成闪一下默认色。
pub fn bootstrap_theme() -> Option<Value> {
    load_raw()
}

/// 只给测试/诊断用：确认路径解析在数据目录内。
#[allow(dead_code)]
fn is_theme_path(p: &Path) -> bool {
    p.file_name().map(|n| n == "theme.json").unwrap_or(false)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn rejects_bad_theme() {
        assert!(validate_theme(&json!({})).is_err());
        assert!(validate_theme(&json!({"schema": 1, "name": "ok"})).is_ok());
        assert!(validate_theme(&json!({"schema": 1, "overrides": "nope"})).is_err());
    }
}
