# ==============================================================================
# Claude Desktop 防封环境只读自检脚本（无需管理员权限、零修改）
# ==============================================================================
Write-Host "=== 1. Windows 系统代理检查 ===" -ForegroundColor Cyan
$inet = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
$proxyOn = ($inet.ProxyEnable -eq 1 -and -not [string]::IsNullOrWhiteSpace($inet.ProxyServer))
if ($proxyOn) {
    Write-Host "[OK] 系统代理已开启：$($inet.ProxyServer)" -ForegroundColor Green
} else {
    Write-Host "[FAIL] 系统代理未开启！此时 Claude 将被防火墙拦截断网。" -ForegroundColor Red
}

Write-Host ""
Write-Host "=== 2. Clash Verge 状态检查 ===" -ForegroundColor Cyan
$mihomo = Get-Process -Name 'verge-mihomo' -ErrorAction SilentlyContinue
if ($mihomo) {
    Write-Host "[OK] verge-mihomo 内核运行中" -ForegroundColor Green
} else {
    Write-Host "[WARN] 未检测到 verge-mihomo 进程（如果你使用其他代理客户端请忽略）" -ForegroundColor Yellow
}
$cvPath = "$env:APPDATA\io.github.clash-verge-rev.clash-verge-rev\clash-verge.yaml"
if (Test-Path -LiteralPath $cvPath) {
    $cv = Get-Content -LiteralPath $cvPath -Raw -Encoding UTF8
    $modeMatch = [regex]::Match($cv, '(?m)^mode:\s*(\S+)')
    $mode = if ($modeMatch.Success) { $modeMatch.Groups[1].Value } else { 'unknown' }
    if ($mode -eq 'rule') {
        Write-Host "[OK] Clash 模式：rule（规则模式）" -ForegroundColor Green
    } else {
        Write-Host "[WARN] Clash 当前模式为 $mode，建议切回 rule（规则模式）" -ForegroundColor Yellow
    }
    if ($cv -match 'claude\.ai,Claude专属出口') {
        Write-Host "[OK] 已加载 Claude专属出口 置顶分流规则" -ForegroundColor Green
    } else {
        Write-Host "[FAIL] 未检测到 Claude专属出口 规则，请检查全局 Script.js 并重载订阅" -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "=== 3. Windows 防火墙锁死检查 ===" -ForegroundColor Cyan
$fw = Get-NetFirewallRule -Group 'ClaudeProxyOnlyKillSwitch' -ErrorAction SilentlyContinue
$activeFw = @($fw | Where-Object { $_.Enabled -eq 'True' -and $_.Action -eq 'Block' -and $_.Direction -eq 'Outbound' })
if ($activeFw.Count -gt 0) {
    Write-Host "[OK] 已启用 $($activeFw.Count) 条出站拦截规则" -ForegroundColor Green
    $progs = @($activeFw | Get-NetFirewallApplicationFilter | Select-Object -ExpandProperty Program)
    $pkg = Get-AppxPackage -Name 'Claude' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pkg -and $pkg.InstallLocation) {
        $curExe = Join-Path $pkg.InstallLocation 'app\claude.exe'
        if ($progs -contains $curExe) {
            Write-Host "[OK] 防火墙路径与当前 MSIX 版 Claude ($($pkg.Version)) 完全匹配" -ForegroundColor Green
        } else {
            Write-Host "[WARN] Claude 已升级至 $($pkg.Version)，建议以管理员重跑 enable-claude-firewall.ps1 刷新路径" -ForegroundColor Yellow
        }
    }
} else {
    Write-Host "[FAIL] 未检测到生效的 ClaudeProxyOnlyKillSwitch 防火墙规则" -ForegroundColor Red
}

Write-Host ""
Write-Host "=== 4. 实时连通性测试 ===" -ForegroundColor Cyan
if ($proxyOn) {
    $ps = $inet.ProxyServer
    if ($ps -notmatch '^http') { $ps = "http://$ps" }
    $r1 = curl.exe -x $ps -sI --max-time 8 -w " (%{time_total}s)" "https://claude.ai" 2>&1 | Select-String -Pattern "HTTP/1\.1 [0-9]+|curl:"
    $r2 = curl.exe -x $ps -sI --max-time 8 -w " (%{time_total}s)" "https://api.anthropic.com" 2>&1 | Select-String -Pattern "HTTP/1\.1 [0-9]+|curl:"
    Write-Host ("claude.ai         : " + ($r1 -join ' '))
    Write-Host ("api.anthropic.com : " + ($r2 -join ' '))
} else {
    Write-Host "[SKIP] 系统代理未开启，跳过代理连通性测试" -ForegroundColor Yellow
}
