# ==============================================================================
# Claude Desktop 免 TUN 防火墙锁死脚本（支持 MSIX 商店版 + 传统 EXE 安装版）
# 效果：仅放行本机回环 127.0.0.1 / ::1（走本地代理），拦截所有直连外网 IPv4 / IPv6 / UDP
# 请以管理员身份运行 PowerShell 执行
# ==============================================================================
$ErrorActionPreference = 'Stop'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)
if (-not $isAdmin) {
    Write-Host "[错误] 请右键开始菜单 -> 打开「终端(管理员)」或「PowerShell(管理员)」后再运行此脚本。" -ForegroundColor Red
    exit 1
}

$groupName = 'ClaudeProxyOnlyKillSwitch'
$blockIPv4 = @('0.0.0.1-126.255.255.255', '127.0.0.2-255.255.255.255')
$blockIPv6 = @('2000::/3', 'fc00::/7', 'fe80::/10', 'ff00::/8')

# 清理旧规则（可重复运行，用于 Claude 升级后刷新路径）
Remove-NetFirewallRule -Group $groupName -ErrorAction SilentlyContinue

$foundAny = $false

# 1. 检测微软商店 / MSIX 版 Claude Desktop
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

        Write-Host "[OK] 已锁定 MSIX 版主程序：$msixExe" -ForegroundColor Green
    }

    # 补充锁定 MSIX AppContainer SID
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

        Write-Host "[OK] 已锁定 MSIX 容器：$($pkg.PackageFamilyName)" -ForegroundColor Green
    }
}

# 2. 检测传统 EXE 版 Claude Desktop（官网安装包）
$exeCandidates = @(
    "$env:LOCALAPPDATA\AnthropicClaude\Claude.exe",
    "$env:LOCALAPPDATA\Programs\Claude\Claude.exe"
)
# 同时扫描 Squirrel 版本子目录 app-*\claude.exe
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

    Write-Host "[OK] 已锁定 EXE 版主程序：$exe" -ForegroundColor Green
}

if (-not $foundAny) {
    Write-Host "[错误] 未检测到已安装的 Claude 桌面端（MSIX 或 EXE），请先安装 Claude 后再运行。" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "当前生效的锁死规则：" -ForegroundColor Cyan
Get-NetFirewallRule -Group $groupName | Select-Object DisplayName, Direction, Action, Enabled | Format-Table -AutoSize
Write-Host "[提示] 以后 Claude 升级大版本后，重新运行一次本脚本即可同步最新路径。" -ForegroundColor Yellow
