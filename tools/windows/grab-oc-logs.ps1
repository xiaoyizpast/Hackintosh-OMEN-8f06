<#
.SYNOPSIS
    Safely copy opencore-*.txt and panic-*.txt logs from a removable USB stick's hidden EFI partition.
.EXAMPLE
    .\grab-oc-logs.ps1 -DiskNumber 1 -OutDir .\oc-logs
#>
param(
    [int]$DiskNumber = 1,
    [string]$OutDir = ".\oc-logs"
)
$ErrorActionPreference = 'Stop'

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$p = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Please run this script in an elevated (Administrator) PowerShell."
}

$p1 = Get-Partition -DiskNumber $DiskNumber -PartitionNumber 1 -ErrorAction Stop
$d1 = $p1 | Get-Disk -ErrorAction Stop
if ($d1.BusType -ne 'USB' -or $d1.IsSystem -or $d1.IsBoot) {
    throw "ABORT: Disk $DiskNumber is not a removable non-system USB disk! ($($d1.FriendlyName))"
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$wasEsp = ($p1.GptType -ieq '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}')
$used = (Get-Volume | Where-Object DriveLetter | ForEach-Object { [string]$_.DriveLetter })
$ltr = if ($p1.DriveLetter) { [string]$p1.DriveLetter } else { ('S','T','U','V','W','Y','Z') | Where-Object { $used -notcontains $_ } | Select-Object -First 1 }

try {
    if ($wasEsp) {
        Set-Partition -DiskNumber $DiskNumber -PartitionNumber 1 -GptType '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}' -ErrorAction Stop
        Start-Sleep -Seconds 1
    }
    $p1Now = Get-Partition -DiskNumber $DiskNumber -PartitionNumber 1 -ErrorAction Stop
    if ($p1Now.DriveLetter) {
        $ltr = [string]$p1Now.DriveLetter
    } else {
        Set-Partition -DiskNumber $DiskNumber -PartitionNumber 1 -NewDriveLetter $ltr -ErrorAction Stop
        Start-Sleep -Seconds 1
    }

    $logs = Get-ChildItem -File "${ltr}:\" -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^(opencore|panic).*\.txt$|\.log$' }
    foreach ($f in $logs) {
        Copy-Item -Path $f.FullName -Destination (Join-Path $OutDir $f.Name) -Force
    }
    Write-Output "Copied $($logs.Count) log file(s) from ${ltr}:\ to $OutDir"
} finally {
    if ($wasEsp) {
        try { Write-VolumeCache -DriveLetter $ltr } catch {}
        try { Remove-PartitionAccessPath -DiskNumber $DiskNumber -PartitionNumber 1 -AccessPath "${ltr}:\" } catch {}
        Set-Partition -DiskNumber $DiskNumber -PartitionNumber 1 -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'
        Write-Output "Restored Disk $DiskNumber P1 back to EFI System Partition."
    }
}
