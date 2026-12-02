# ==============================================================================
# Claude Desktop Zero-TUN Firewall Lock (supports MSIX Store & EXE installs)
# Allows loopback 127.0.0.1 / ::1 (local proxy) only; blocks all direct outbound
# IPv4 / IPv6 / UDP traffic so Claude never leaks your real IP when proxy is off.
# Run in Administrator PowerShell.
# ==============================================================================
$ErrorActionPreference = 'Stop'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)
if (-not $isAdmin) {
    Write-Host "[ERROR] Please run this script in Administrator PowerShell / Terminal." -ForegroundColor Red
    exit 1
}

$groupName = 'ClaudeProxyOnlyKillSwitch'
$blockIPv4 = @('0.0.0.1-126.255.255.255', '127.0.0.2-255.255.255.255')
$blockIPv6 = @('2000::/3', 'fc00::/7', 'fe80::/10', 'ff00::/8')

# Remove old rules first (safe to re-run after Claude Desktop auto-updates)
Remove-NetFirewallRule -Group $groupName -ErrorAction SilentlyContinue

$foundAny = $false

# 1. Detect Microsoft Store / MSIX Claude Desktop
$pkg = Get-AppxPackage -Name 'Claude' -ErrorAction SilentlyContinue | Select-Object -First 1
if ($pkg -and $pkg.InstallLocation) {
    $msixExe = Join-Path $pkg.InstallLocation 'app\claude.exe'
    if (Test-Path -LiteralPath $msixExe) {
        $foundAny = $true
        New-NetFirewallRule -DisplayName 'Claude Desktop (MSIX) - Block Non-Loopback IPv4' `
            -Group $groupName -Direction Outbound -Action Block -Program $msixExe `
            -RemoteAddress $blockIPv4 -Profile Any -Enabled True | Out-Null

        New-NetFirewallRule -DisplayName 'Claude Desktop (MSIX) - Block Non-Loopback IPv6' `
            -Group $groupName -Direction Outbound -Action Block -Program $msixExe `
            -RemoteAddress $blockIPv6 -Profile Any -Enabled True | Out-Null

        Write-Host "[OK] Locked MSIX executable: $msixExe" -ForegroundColor Green
    }

    # Also lock the MSIX AppContainer SID
    $pkgSid = $null
    Get-ChildItem 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppContainer\Mappings' -ErrorAction SilentlyContinue | ForEach-Object {
        $props = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
        if ($props.Moniker -eq $pkg.PackageFamilyName) {
            $pkgSid = $_.PSChildName
        }
    }
    if ($pkgSid) {
        $foundAny = $true
        New-NetFirewallRule -DisplayName 'Claude MSIX Package - Block Non-Loopback IPv4' `
            -Group $groupName -Direction Outbound -Action Block -Package $pkgSid `
            -RemoteAddress $blockIPv4 -Profile Any -Enabled True | Out-Null

        New-NetFirewallRule -DisplayName 'Claude MSIX Package - Block Non-Loopback IPv6' `
            -Group $groupName -Direction Outbound -Action Block -Package $pkgSid `
            -RemoteAddress $blockIPv6 -Profile Any -Enabled True | Out-Null

        Write-Host "[OK] Locked MSIX package: $($pkg.PackageFamilyName)" -ForegroundColor Green
    }
}

# 2. Detect traditional EXE Claude Desktop installer
$exeCandidates = @(
    "$env:LOCALAPPDATA\AnthropicClaude\Claude.exe",
    "$env:LOCALAPPDATA\Programs\Claude\Claude.exe"
)
if (Test-Path -LiteralPath "$env:LOCALAPPDATA\AnthropicClaude") {
    Get-ChildItem -LiteralPath "$env:LOCALAPPDATA\AnthropicClaude" -Directory -Filter 'app-*' -ErrorAction SilentlyContinue | ForEach-Object {
        $subExe = Join-Path $_.FullName 'claude.exe'
        if (Test-Path -LiteralPath $subExe) { $exeCandidates += $subExe }
    }
}

$exeCandidates = $exeCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -Unique
$idx = 0
foreach ($exe in $exeCandidates) {
    $idx++
    $foundAny = $true
    New-NetFirewallRule -DisplayName "Claude Desktop (EXE #$idx) - Block Non-Loopback IPv4" `
        -Group $groupName -Direction Outbound -Action Block -Program $exe `
        -RemoteAddress $blockIPv4 -Profile Any -Enabled True | Out-Null

    New-NetFirewallRule -DisplayName "Claude Desktop (EXE #$idx) - Block Non-Loopback IPv6" `
        -Group $groupName -Direction Outbound -Action Block -Program $exe `
        -RemoteAddress $blockIPv6 -Profile Any -Enabled True | Out-Null

    Write-Host "[OK] Locked EXE executable: $exe" -ForegroundColor Green
}

if (-not $foundAny) {
    Write-Host "[ERROR] Claude Desktop (MSIX or EXE) not found. Please install Claude Desktop first." -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "Active kill-switch rules:" -ForegroundColor Cyan
Get-NetFirewallRule -Group $groupName | Select-Object DisplayName, Direction, Action, Enabled | Format-Table -AutoSize
Write-Host "[TIP] Re-run this script whenever Claude Desktop upgrades to a new version." -ForegroundColor Yellow
