# 构建 Windows WinUI 3 原生版：Rust 核心 + .NET 8 WinUI 外壳
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Resolve-Path (Join-Path $here "..\..")
$out = Join-Path $here "build"

Write-Host "==> 编译 Rust 核心"
Push-Location (Join-Path $root "src-tauri")
cargo build --release --locked
if ($LASTEXITCODE -ne 0) { Pop-Location; exit $LASTEXITCODE }
Pop-Location

Write-Host "==> 发布 WinUI 3"
Remove-Item -Recurse -Force $out -ErrorAction SilentlyContinue
dotnet publish (Join-Path $here "GlassMC.WinUI.csproj") `
  -c Release -r win-x64 --self-contained true `
  -p:WindowsPackageType=None -p:WindowsAppSDKSelfContained=true `
  -o $out
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Copy-Item (Join-Path $root "src-tauri\target\release\glassmc.exe") (Join-Path $out "glassmc-core.exe") -Force
Write-Host "完成：$out"
