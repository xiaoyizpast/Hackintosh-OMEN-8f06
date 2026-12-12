<#
.SYNOPSIS
    Revert Windows hardware clock back to default Local Time (removes RealTimeIsUniversal).
#>
$ErrorActionPreference = 'Stop'

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$p = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Please run this script in an elevated (Administrator) PowerShell."
}

$regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation'
Remove-ItemProperty -Path $regPath -Name 'RealTimeIsUniversal' -ErrorAction SilentlyContinue
Write-Output "Removed RealTimeIsUniversal (Windows restored to default Local Time RTC)."
Start-Service -Name w32time -ErrorAction SilentlyContinue
& w32tm.exe /resync /force
Write-Output ("Current LocalTime=" + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'))
