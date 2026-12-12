<#
.SYNOPSIS
    Safely mount or restore Partition 1 (GPT EFI System Partition) on a removable USB stick in Windows 10/11.
.EXAMPLE
    .\toggle-usb-esp.ps1 -Action mount -DiskNumber 1 -DriveLetter S
    .\toggle-usb-esp.ps1 -Action unmount -DiskNumber 1
#>
param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('mount','unmount')]
    [string]$Action,
    [int]$DiskNumber = 1,
    [string]$DriveLetter = 'S'
)
$ErrorActionPreference = 'Stop'

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$p = New-Object Security.Principal.WindowsPrincipal($id)
if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Please run this script in an elevated (Administrator) PowerShell."
}

$disk = Get-Disk -Number $DiskNumber -ErrorAction Stop
if ($disk.BusType -ne 'USB' -or $disk.IsSystem -or $disk.IsBoot) {
    throw "ABORT: Disk $DiskNumber ($($disk.FriendlyName)) is not a removable non-system USB disk!"
}

$p1 = Get-Partition -DiskNumber $DiskNumber -PartitionNumber 1 -ErrorAction Stop
$basicGuid = '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}'
$espGuid   = '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'

if ($Action -eq 'mount') {
    if ($p1.GptType -ieq $espGuid) {
        Set-Partition -DiskNumber $DiskNumber -PartitionNumber 1 -GptType $basicGuid -ErrorAction Stop
        Start-Sleep -Seconds 1
    }
    $p1Now = Get-Partition -DiskNumber $DiskNumber -PartitionNumber 1 -ErrorAction Stop
    if ($p1Now.DriveLetter) {
        Write-Output "Mounted USB Disk $DiskNumber P1 at $($p1Now.DriveLetter):\"
    } else {
        Set-Partition -DiskNumber $DiskNumber -PartitionNumber 1 -NewDriveLetter $DriveLetter -ErrorAction Stop
        Write-Output "Mounted USB Disk $DiskNumber P1 at ${DriveLetter}:\"
    }
} else {
    if ($p1.DriveLetter) {
        $ltr = [string]$p1.DriveLetter
        try { Write-VolumeCache -DriveLetter $ltr } catch {}
        Remove-PartitionAccessPath -DiskNumber $DiskNumber -PartitionNumber 1 -AccessPath "${ltr}:\" -ErrorAction Stop
    }
    Set-Partition -DiskNumber $DiskNumber -PartitionNumber 1 -GptType $espGuid -ErrorAction Stop
    Write-Output "Restored USB Disk $DiskNumber P1 to standard hidden UEFI EFI System Partition."
}
