//! 统一启动：Tauri、RPC、MCP、CLI 都先经过这里，确保数据目录与运行时存在。

use std::sync::OnceLock;
use tokio::runtime::Runtime;

static RUNTIME: OnceLock<Runtime> = OnceLock::new();

/// 幂等：创建数据目录、加载配置（触发老字段迁移），并初始化全局 Tokio runtime。
pub fn ensure_ready() {
    crate::paths::ensure_dirs();
    let _ = crate::config::load();
    let _ = runtime();
}

/// 全局多线程 runtime；RPC 的异步方法必须复用它，禁止每次调用 `Runtime::new()`。
pub fn runtime() -> &'static Runtime {
    RUNTIME.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(4)
            .enable_all()
            .thread_name("glassmc-core")
            .build()
            .expect("创建 Tokio runtime 失败")
    })
}
