using System.Collections.Concurrent;
using System.Diagnostics;
using System.Text;
using System.Text.Json;

namespace GlassMC.Core;

public sealed class RpcClient : IDisposable
{
    private readonly ConcurrentDictionary<int, TaskCompletionSource<JsonElement>> _pending = new();
    private Process? _process;
    private StreamWriter? _input;
    private int _nextId;
    private readonly JsonSerializerOptions _json = new() { PropertyNameCaseInsensitive = true };
    private readonly JsonSerializerOptions _writeJson = new() { PropertyNamingPolicy = JsonNamingPolicy.CamelCase };

    public bool IsRunning => _process is { HasExited: false };
    /// 服务端通知（task.progress / game.log / game.exit 等），不带 id。
    public event Action<string, JsonElement>? Notification;

    public void Start(string corePath)
    {
        if (_process is { HasExited: false }) return;
        var psi = new ProcessStartInfo(corePath, "--rpc")
        {
            RedirectStandardInput = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            UseShellExecute = false,
            CreateNoWindow = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8,
        };
        _process = new Process { StartInfo = psi, EnableRaisingEvents = true };
        _process.Start();
        _input = _process.StandardInput;
        _input.AutoFlush = true;
        _ = Task.Run(ReadLoop);
        _ = Task.Run(async () =>
        {
            try { while (await _process.StandardError.ReadLineAsync() is { } line) Debug.WriteLine($"[core] {line}"); }
            catch { }
        });
    }

    private async Task ReadLoop()
    {
        if (_process == null) return;
        while (!_process.HasExited)
        {
            string? line;
            try { line = await _process.StandardOutput.ReadLineAsync(); }
            catch { break; }
            if (line == null) break;
            if (string.IsNullOrWhiteSpace(line)) continue;
            try
            {
                using var doc = JsonDocument.Parse(line);
                var root = doc.RootElement;
                if (!root.TryGetProperty("id", out var idEl) || !idEl.TryGetInt32(out var id))
                {
                    var method = root.TryGetProperty("method", out var m0) ? m0.GetString() ?? "" : "";
                    var pars = root.TryGetProperty("params", out var p0) ? p0.Clone() : default;
                    Notification?.Invoke(method, pars);
                    continue;
                }
                if (!_pending.TryRemove(id, out var tcs)) continue;
                if (root.TryGetProperty("error", out var err))
                {
                    var msg = err.TryGetProperty("message", out var m) ? m.GetString() : "未知错误";
                    tcs.TrySetException(new InvalidOperationException(msg ?? "未知错误"));
                }
                else if (root.TryGetProperty("result", out var result))
                {
                    tcs.TrySetResult(result.Clone());
                }
                else
                {
                    tcs.TrySetResult(default);
                }
            }
            catch (Exception ex)
            {
                Debug.WriteLine($"[GlassMC] RPC parse: {ex}");
            }
        }
        foreach (var kv in _pending) kv.Value.TrySetException(new InvalidOperationException("核心进程已退出"));
        _pending.Clear();
    }

    public async Task<JsonElement> CallAsync(string method, object? parameters = null, int timeoutMs = 20000)
    {
        if (_process == null || _input == null || _process.HasExited)
            throw new InvalidOperationException("核心进程未启动");
        var id = Interlocked.Increment(ref _nextId);
        var tcs = new TaskCompletionSource<JsonElement>(TaskCreationOptions.RunContinuationsAsynchronously);
        _pending[id] = tcs;
        var payload = JsonSerializer.Serialize(new
        {
            jsonrpc = "2.0",
            id,
            method,
            @params = parameters ?? new { }
        }, _writeJson);
        await _input.WriteLineAsync(payload);
        if (timeoutMs <= 0) return await tcs.Task;
        using var cts = new CancellationTokenSource(TimeSpan.FromMilliseconds(timeoutMs));
        using var _ = cts.Token.Register(() => tcs.TrySetException(new TimeoutException($"RPC 超时：{method}")));
        return await tcs.Task;
    }

    public async Task<T> CallAsync<T>(string method, object? parameters = null, int timeoutMs = 20000)
    {
        var el = await CallAsync(method, parameters, timeoutMs);
        return el.Deserialize<T>(_json) ?? throw new InvalidOperationException("核心返回为空");
    }

    public void Dispose()
    {
        try { _input?.WriteLine("{\"jsonrpc\":\"2.0\",\"id\":0,\"method\":\"shutdown\"}"); } catch { }
        try { if (_process is { HasExited: false }) _process.Kill(true); } catch { }
        _process?.Dispose();
    }
}
