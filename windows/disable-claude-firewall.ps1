# ==============================================================================
# Remove all Claude Desktop firewall lock rules and restore default networking.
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
$rules = Get-NetFirewallRule -Group $groupName -ErrorAction SilentlyContinue
if ($rules) {
    Remove-NetFirewallRule -Group $groupName
    Write-Host "[OK] Removed all $groupName firewall rules. Restored to default." -ForegroundColor Green
} else {
    Write-Host "[INFO] No $groupName firewall rules found." -ForegroundColor Yellow
}
