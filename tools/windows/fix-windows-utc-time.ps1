<#
.SYNOPSIS
    Fix Windows + macOS dual-boot 8-hour clock drift by setting RealTimeIsUniversal=1 (UTC RTC)
    and switching Windows Time (w32time) to China-accessible NTP servers.
#>
$ErrorActionPreference = 'Stop'

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$p = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Please run this script in an elevated (Administrator) PowerShell."
}

$regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation'
$before = (Get-ItemProperty -Path $regPath -Name RealTimeIsUniversal -ErrorAction SilentlyContinue).RealTimeIsUniversal
Write-Output ("Before: RealTimeIsUniversal=" + $before + " | LocalTime=" + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz') + " | TZ=" + (Get-TimeZone).Id)

New-ItemProperty -Path $regPath -Name 'RealTimeIsUniversal' -PropertyType DWord -Value 1 -Force | Out-Null
$after = Get-ItemPropertyValue -Path $regPath -Name 'RealTimeIsUniversal'
Write-Output "Set RealTimeIsUniversal=$after (UTC hardware clock enabled)"

Set-Service -Name w32time -StartupType Automatic
Start-Service -Name w32time -ErrorAction SilentlyContinue
& w32tm.exe /config /manualpeerlist:"ntp.aliyun.com,0x8 ntp.tencent.com,0x8" /syncfromflags:manual /reliable:yes /update
Restart-Service -Name w32time
Start-Sleep -Seconds 1
& w32tm.exe /resync /force

Write-Output ("After : RealTimeIsUniversal=" + $after + " | LocalTime=" + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'))
