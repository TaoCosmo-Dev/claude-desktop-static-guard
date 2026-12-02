# ==============================================================================
# 一键撤销 Claude Desktop 防火墙锁死规则（恢复为完全默认状态）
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
$rules = Get-NetFirewallRule -Group $groupName -ErrorAction SilentlyContinue
if ($rules) {
    Remove-NetFirewallRule -Group $groupName
    Write-Host "[OK] 已删除全部 $groupName 防火墙规则，已恢复默认状态。" -ForegroundColor Green
} else {
    Write-Host "[提示] 未检测到 $groupName 防火墙规则，无需清理。" -ForegroundColor Yellow
}
