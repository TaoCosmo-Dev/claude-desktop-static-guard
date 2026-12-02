# ==============================================================================
# Claude Desktop Anti-Ban Pre-Flight Check (read-only, no admin required)
# ==============================================================================
Write-Host "=== 1. Windows System Proxy ===" -ForegroundColor Cyan
$inet = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
$proxyOn = ($inet.ProxyEnable -eq 1 -and -not [string]::IsNullOrWhiteSpace($inet.ProxyServer))
if ($proxyOn) {
    Write-Host "[OK] System proxy enabled: $($inet.ProxyServer)" -ForegroundColor Green
} else {
    Write-Host "[FAIL] System proxy is OFF. Claude Desktop will be blocked by firewall." -ForegroundColor Red
}

Write-Host ""
Write-Host "=== 2. Clash Verge Status ===" -ForegroundColor Cyan
$mihomo = Get-Process -Name 'verge-mihomo' -ErrorAction SilentlyContinue
if ($mihomo) {
    Write-Host "[OK] verge-mihomo core is running" -ForegroundColor Green
} else {
    Write-Host "[WARN] verge-mihomo process not detected (ignore if using another client)" -ForegroundColor Yellow
}
$cvPath = "$env:APPDATA\io.github.clash-verge-rev.clash-verge-rev\clash-verge.yaml"
if (Test-Path -LiteralPath $cvPath) {
    $cv = Get-Content -LiteralPath $cvPath -Raw -Encoding UTF8
    $modeMatch = [regex]::Match($cv, '(?m)^mode:\s*(\S+)')
    $mode = if ($modeMatch.Success) { $modeMatch.Groups[1].Value } else { 'unknown' }
    if ($mode -eq 'rule') {
        Write-Host "[OK] Clash mode: rule" -ForegroundColor Green
    } else {
        Write-Host "[WARN] Clash mode is '$mode'; 'rule' mode is recommended" -ForegroundColor Yellow
    }
    $claudeRulePattern = 'claude\.ai,Claude' + [char]0x4E13 + [char]0x5C5E + [char]0x51FA + [char]0x53E3
    if ($cv -match $claudeRulePattern) {
        Write-Host "[OK] Pinned Claude static-exit rule is loaded" -ForegroundColor Green
    } else {
        Write-Host "[FAIL] Pinned Claude rule not found; check Script.js and reload profile" -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "=== 3. Windows Firewall Kill-Switch ===" -ForegroundColor Cyan
$fw = Get-NetFirewallRule -Group 'ClaudeProxyOnlyKillSwitch' -ErrorAction SilentlyContinue
$activeFw = @($fw | Where-Object { $_.Enabled -eq 'True' -and $_.Action -eq 'Block' -and $_.Direction -eq 'Outbound' })
if ($activeFw.Count -gt 0) {
    Write-Host "[OK] $($activeFw.Count) active Outbound Block rules found" -ForegroundColor Green
    $progs = @($activeFw | Get-NetFirewallApplicationFilter | Select-Object -ExpandProperty Program)
    $pkg = Get-AppxPackage -Name 'Claude' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pkg -and $pkg.InstallLocation) {
        $curExe = Join-Path $pkg.InstallLocation 'app\claude.exe'
        if ($progs -contains $curExe) {
            Write-Host "[OK] Firewall path matches installed MSIX Claude ($($pkg.Version))" -ForegroundColor Green
        } else {
            Write-Host "[WARN] Claude upgraded to $($pkg.Version). Re-run enable-claude-firewall.ps1 as Admin." -ForegroundColor Yellow
        }
    }
} else {
    Write-Host "[FAIL] No active ClaudeProxyOnlyKillSwitch firewall rules found" -ForegroundColor Red
}

Write-Host ""
Write-Host "=== 4. Live Connectivity Test ===" -ForegroundColor Cyan
if ($proxyOn) {
    $ps = $inet.ProxyServer
    if ($ps -notmatch '^http') { $ps = "http://$ps" }
    $r1 = curl.exe -x $ps -sI --max-time 8 -w " (%{time_total}s)" "https://claude.ai" 2>&1 | Select-String -Pattern "HTTP/1\.1 [0-9]+|curl:"
    $r2 = curl.exe -x $ps -sI --max-time 8 -w " (%{time_total}s)" "https://api.anthropic.com" 2>&1 | Select-String -Pattern "HTTP/1\.1 [0-9]+|curl:"
    Write-Host ("claude.ai         : " + ($r1 -join ' '))
    Write-Host ("api.anthropic.com : " + ($r2 -join ' '))
} else {
    Write-Host "[SKIP] System proxy is OFF" -ForegroundColor Yellow
}
