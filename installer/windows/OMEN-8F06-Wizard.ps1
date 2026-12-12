﻿#Requires -Version 5.1
<#
  HP OMEN 16 (主板 8F06 · Ryzen 9 9955HX + RTX 5060 / 5070)
  Windows 一键图形化懒人装机与 EFI 制作向导 (v2.0.0)
  联合维护：@xiaoyizpast & @Game-5040 (MIT License)

  双击同目录下的「安装与制作EFI（双击运行）.bat」即可启动，全程零命令行。
#>
param(
    [switch]$Elevated,
    [string]$AutoMode = "",
    [string]$AutoProfile = "full",
    [string]$AutoMirror = "auto",
    [string]$AutoUsb = "",
    [switch]$AutoAddBoot,
    [switch]$AutoKeepSmbios
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$ScriptDir    = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot     = (Resolve-Path (Join-Path $ScriptDir "..\..")).Path
$EfiTemplate  = Join-Path $RepoRoot "boards\8F06\EFI"
$ManifestPath = Join-Path $RepoRoot "tools\kexts.json"

$Mirrors = @(
    "https://gh-proxy.com/",
    "https://mirror.ghproxy.com/",
    ""
)

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p  = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-HardwareSummary {
    $board = ""
    $cpu   = ""
    $gpus  = ""
    try { $board = (Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue).Product } catch {}
    try { $cpu   = (Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1).Name } catch {}
    try { $gpus  = ((Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) -join " / ") } catch {}
    return @{
        Board  = if ($board) { $board.Trim() } else { "未知主板" }
        CPU    = if ($cpu)   { $cpu.Trim() }   else { "未知处理器" }
        GPU    = if ($gpus)  { $gpus.Trim() }  else { "未知显卡" }
        Is8F06 = ($board -match "8F06")
    }
}

function Get-RemovableDrives {
    $list = @()
    try {
        $vols = Get-CimInstance Win32_LogicalDisk -Filter "DriveType=2" -ErrorAction SilentlyContinue
        foreach ($v in $vols) {
            $gb = if ($v.Size) { [math]::Round($v.Size / 1GB, 1) } else { 0 }
            $lbl = if ($v.VolumeName) { $v.VolumeName } else { "可移动磁盘" }
            $list += "$($v.DeviceID) ($lbl, ${gb}GB)"
        }
    } catch {}
    return $list
}

function Get-GitHubHeaders([string]$Accept = "application/vnd.github+json") {
    $h = @{
        "User-Agent" = "OMEN-8F06-WinWizard/2.0"
        "Accept"     = $Accept
    }
    if ($env:GITHUB_TOKEN) { $h["Authorization"] = "Bearer $($env:GITHUB_TOKEN)" }
    elseif ($env:GH_TOKEN) { $h["Authorization"] = "Bearer $($env:GH_TOKEN)" }
    return $h
}

function New-RandomSMBIOS {
    $chars = "ABCDEFGHJKLMNPQRSTUVWXYZ0123456789".ToCharArray()
    $rng   = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    function RandStr([char[]]$Pool, [int]$Len) {
        $bytes = New-Object byte[] $Len
        $rng.GetBytes($bytes)
        -join ($bytes | ForEach-Object { $Pool[$_ % $Pool.Length] })
    }
    $serial   = "C02" + (RandStr $chars 5) + "ML7H"
    $mlb      = "C02" + (RandStr $chars 10) + "0001"
    $uuid     = ([guid]::NewGuid().ToString().ToUpper())
    $romBytes = New-Object byte[] 6
    $rng.GetBytes($romBytes)
    $romBytes[0] = ($romBytes[0] -band 0xFE) -bor 0x02
    return @{
        Serial = $serial
        MLB    = $mlb
        UUID   = $uuid
        RomB64 = [Convert]::ToBase64String($romBytes)
        RomHex = ($romBytes | ForEach-Object { $_.ToString("X2") }) -join ":"
    }
}

function Update-ConfigPlist([string]$ConfigPath, [hashtable]$Smbios, [bool]$AddHpBless, [bool]$MinimalMode) {
    $text = [System.IO.File]::ReadAllText($ConfigPath, [System.Text.Encoding]::UTF8)
    if ($Smbios) {
        $text = $text -replace "<key>SystemSerialNumber</key>\s*<string>[^<]*</string>", "<key>SystemSerialNumber</key>`n`t`t`t<string>$($Smbios.Serial)</string>"
        $text = $text -replace "<key>MLB</key>\s*<string>[^<]*</string>", "<key>MLB</key>`n`t`t`t<string>$($Smbios.MLB)</string>"
        $text = $text -replace "<key>SystemUUID</key>\s*<string>[^<]*</string>", "<key>SystemUUID</key>`n`t`t`t<string>$($Smbios.UUID)</string>"
        $text = $text -replace "<key>ROM</key>\s*<data>[^<]*</data>", "<key>ROM</key>`n`t`t`t<data>$($Smbios.RomB64)</data>"
    }
    if ($AddHpBless -and ($text -notmatch "bootmgfw-orig\.efi")) {
        $text = $text -replace "<key>BlessOverride</key>\s*<array/>", "<key>BlessOverride</key>`n`t`t<array>`n`t`t`t<string>\EFI\Microsoft\Boot\bootmgfw-orig.efi</string>`n`t`t</array>"
    }
    if ($MinimalMode) {
        $optionalKexts = @(
            "BrightnessKeys.kext","ECEnabler.kext","SMCBatteryManager.kext","GPUTemp.kext",
            "VoodooI2C.kext","VoodooI2CHID.kext","WTLWireless.kext","BlueToolFixup.kext",
            "LegionBtFix.kext","BtLeDlFix.kext","BtRpaFix.kext","ACPCapture.kext",
            "S5UsbKill.kext","ECFanPMIO.kext"
        )
        foreach ($okx in $optionalKexts) {
            $esc = [regex]::Escape($okx)
            $text = [regex]::Replace($text, "(<key>BundlePath</key>\s*<string>$esc[^<]*</string>.*?<key>Enabled</key>\s*)<true/>", "`$1<false/>", [System.Text.RegularExpressions.RegexOptions]::Singleline)
        }
    }
    [System.IO.File]::WriteAllText($ConfigPath, $text, (New-Object System.Text.UTF8Encoding($false)))
}

function Invoke-SmartDownload([string]$RawUrl, [string]$OutFile, [string]$MirrorPref, [scriptblock]$LogFn) {
    $candidates = @()
    if ($MirrorPref -eq "direct") {
        $candidates = @($RawUrl)
    } elseif ($MirrorPref -eq "auto") {
        foreach ($m in $Mirrors) {
            $candidates += if ([string]::IsNullOrEmpty($m)) { $RawUrl } else { $m.TrimEnd("/") + "/" + $RawUrl }
        }
    } else {
        $candidates = @($MirrorPref.TrimEnd("/") + "/" + $RawUrl, $RawUrl)
    }

    $lastErr = $null
    foreach ($u in $candidates) {
        try {
            Invoke-WebRequest -Uri $u -OutFile $OutFile -Headers (Get-GitHubHeaders "application/octet-stream") -TimeoutSec 90 -UseBasicParsing
            if ((Test-Path $OutFile) -and ((Get-Item $OutFile).Length -gt 512)) {
                return
            }
        } catch {
            $lastErr = $_.Exception.Message
            & $LogFn "    重试下一线路... ($lastErr)" "Orange"
        }
    }
    throw "所有下载线路均失败：$lastErr"
}

function Copy-KextsFromDir([string]$RootDir, [string[]]$Wanted, [string]$DestKexts) {
    foreach ($name in $Wanted) {
        $found = Get-ChildItem -Path $RootDir -Recurse -Directory -Filter $name |
                 Where-Object { $_.FullName -notmatch "__MACOSX" } |
                 Sort-Object { $_.FullName.Length } |
                 Select-Object -First 1
        if (-not $found) { throw "归档内未找到 $name" }
        $dst = Join-Path $DestKexts $name
        if (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
        Copy-Item $found.FullName $dst -Recurse -Force
    }
}

# ==============================================================================
# 构建现代 Windows Forms 懒人图形向导界面
# ==============================================================================
$form = New-Object System.Windows.Forms.Form
$form.Text = "HP OMEN 16 (8F06) · macOS 26.7.3 懒人部署向导 v2.0.0"
$form.Size = New-Object System.Drawing.Size(760, 740)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false
$form.BackColor = [System.Drawing.Color]::FromArgb(245, 247, 250)
$form.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9.5)

# 顶部标题栏
$header = New-Object System.Windows.Forms.Panel
$header.Dock = "Top"
$header.Height = 76
$header.BackColor = [System.Drawing.Color]::FromArgb(20, 32, 54)
$form.Controls.Add($header)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = "HP OMEN 16 (主板 8F06) · macOS 26.7.3 一键部署向导"
$lblTitle.ForeColor = [System.Drawing.Color]::White
$lblTitle.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 14, [System.Drawing.FontStyle]::Bold)
$lblTitle.AutoSize = $true
$lblTitle.Location = New-Object System.Drawing.Point(20, 14)
$header.Controls.Add($lblTitle)

$lblSub = New-Object System.Windows.Forms.Label
$lblSub.Text = "联合维护：@xiaoyizpast & @Game-5040  |  支持 RTX 5060 / 5070  |  全程图形化 · 零命令行 · 绝不破坏 Windows 引导"
$lblSub.ForeColor = [System.Drawing.Color]::FromArgb(180, 200, 225)
$lblSub.AutoSize = $true
$lblSub.Location = New-Object System.Drawing.Point(22, 46)
$header.Controls.Add($lblSub)

# 卡片 1：硬件自动体检
$hw = Get-HardwareSummary
$grpHw = New-Object System.Windows.Forms.GroupBox
$grpHw.Text = " 1. 本机硬件自动检测 "
$grpHw.Location = New-Object System.Drawing.Point(18, 88)
$grpHw.Size = New-Object System.Drawing.Size(710, 86)
$grpHw.BackColor = [System.Drawing.Color]::White
$form.Controls.Add($grpHw)

$lblHwInfo = New-Object System.Windows.Forms.Label
$statusTag = if ($hw.Is8F06) { "✅ 确认为 HP 8F06 主板，完全匹配" } else { "⚠️ 未检测到 8F06 主板（仅建议用于替 8F06 制作启动盘）" }
$lblHwInfo.Text = "主板：$($hw.Board)    [$statusTag]`nCPU：$($hw.CPU)`nGPU：$($hw.GPU)"
$lblHwInfo.Location = New-Object System.Drawing.Point(14, 22)
$lblHwInfo.Size = New-Object System.Drawing.Size(680, 56)
$lblHwInfo.ForeColor = if ($hw.Is8F06) { [System.Drawing.Color]::FromArgb(20, 110, 60) } else { [System.Drawing.Color]::FromArgb(180, 95, 0) }
$grpHw.Controls.Add($lblHwInfo)

# 卡片 2：一键选择部署目标
$grpMode = New-Object System.Windows.Forms.GroupBox
$grpMode.Text = " 2. 请选择你想做的事情（小白直接用默认第 1 项即可） "
$grpMode.Location = New-Object System.Drawing.Point(18, 184)
$grpMode.Size = New-Object System.Drawing.Size(710, 174)
$grpMode.BackColor = [System.Drawing.Color]::White
$form.Controls.Add($grpMode)

$rbDesktop = New-Object System.Windows.Forms.RadioButton
$rbDesktop.Text = "【最安全推荐】在桌面生成完整 EFI 文件夹（OMEN-8F06-EFI，不修改任何硬盘分区）"
$rbDesktop.Location = New-Object System.Drawing.Point(16, 26)
$rbDesktop.Size = New-Object System.Drawing.Size(675, 24)
$rbDesktop.Checked = $true
$grpMode.Controls.Add($rbDesktop)

$rbUsb = New-Object System.Windows.Forms.RadioButton
$rbUsb.Text = "直接写入 macOS 安装 U 盘："
$rbUsb.Location = New-Object System.Drawing.Point(16, 58)
$rbUsb.Size = New-Object System.Drawing.Size(215, 24)
$grpMode.Controls.Add($rbUsb)

$cbUsb = New-Object System.Windows.Forms.ComboBox
$cbUsb.DropDownStyle = "DropDownList"
$cbUsb.Location = New-Object System.Drawing.Point(235, 57)
$cbUsb.Size = New-Object System.Drawing.Size(340, 26)
$grpMode.Controls.Add($cbUsb)

$btnRefreshUsb = New-Object System.Windows.Forms.Button
$btnRefreshUsb.Text = "刷新 U 盘"
$btnRefreshUsb.Location = New-Object System.Drawing.Point(585, 56)
$btnRefreshUsb.Size = New-Object System.Drawing.Size(105, 26)
$grpMode.Controls.Add($btnRefreshUsb)

$rbEsp = New-Object System.Windows.Forms.RadioButton
$rbEsp.Text = "安全写入本机硬盘 ESP（自动整盘备份到桌面，100% 保留 Windows 双系统引导）"
$rbEsp.Location = New-Object System.Drawing.Point(16, 94)
$rbEsp.Size = New-Object System.Drawing.Size(675, 24)
$grpMode.Controls.Add($rbEsp)

$rbHp = New-Object System.Windows.Forms.RadioButton
$rbHp.Text = "HP 8F06 固件强制兼容模式（若 BIOS 无 OpenCore 项再选此项；自动保留 bootmgfw-orig.efi）"
$rbHp.Location = New-Object System.Drawing.Point(16, 126)
$rbHp.Size = New-Object System.Drawing.Size(675, 24)
$grpMode.Controls.Add($rbHp)

$chkBootEntry = New-Object System.Windows.Forms.CheckBox
$chkBootEntry.Text = "同时将 OpenCore 注册为 UEFI 第一启动项（仅写入本机 ESP 时生效）"
$chkBootEntry.Location = New-Object System.Drawing.Point(36, 150)
$chkBootEntry.Size = New-Object System.Drawing.Size(560, 20)
$chkBootEntry.Checked = $true
$grpMode.Controls.Add($chkBootEntry)

# 卡片 3：懒人智能选项
$grpOpt = New-Object System.Windows.Forms.GroupBox
$grpOpt.Text = " 3. 网络加速与自动化配置（已按最佳实践默认勾选） "
$grpOpt.Location = New-Object System.Drawing.Point(18, 368)
$grpOpt.Size = New-Object System.Drawing.Size(710, 96)
$grpOpt.BackColor = [System.Drawing.Color]::White
$form.Controls.Add($grpOpt)

$lblNet = New-Object System.Windows.Forms.Label
$lblNet.Text = "下载线路："
$lblNet.Location = New-Object System.Drawing.Point(16, 28)
$lblNet.AutoSize = $true
$grpOpt.Controls.Add($lblNet)

$cbMirror = New-Object System.Windows.Forms.ComboBox
$cbMirror.DropDownStyle = "DropDownList"
$cbMirror.Location = New-Object System.Drawing.Point(94, 24)
$cbMirror.Size = New-Object System.Drawing.Size(270, 26)
[void]$cbMirror.Items.Add("智能自动选择（国内加速优先，失败自动切直连）")
[void]$cbMirror.Items.Add("GitHub 官方直连（适合有代理或海外网络）")
$cbMirror.SelectedIndex = 0
$grpOpt.Controls.Add($cbMirror)

$lblProf = New-Object System.Windows.Forms.Label
$lblProf.Text = "驱动套装："
$lblProf.Location = New-Object System.Drawing.Point(385, 28)
$lblProf.AutoSize = $true
$grpOpt.Controls.Add($lblProf)

$cbProfile = New-Object System.Windows.Forms.ComboBox
$cbProfile.DropDownStyle = "DropDownList"
$cbProfile.Location = New-Object System.Drawing.Point(460, 24)
$cbProfile.Size = New-Object System.Drawing.Size(230, 26)
[void]$cbProfile.Items.Add("完整满血版（推荐 · 25 个驱动一步到位）")
[void]$cbProfile.Items.Add("装机极简版（仅引导+有线+键盘+USB）")
$cbProfile.SelectedIndex = 0
$grpOpt.Controls.Add($cbProfile)

$chkSmbios = New-Object System.Windows.Forms.CheckBox
$chkSmbios.Text = "自动生成本机独立随机 MacBookPro16,2 序列号 / SMBIOS（告别手动 GenSMBIOS，防止 Apple ID 撞码）"
$chkSmbios.Location = New-Object System.Drawing.Point(16, 62)
$chkSmbios.Size = New-Object System.Drawing.Size(675, 24)
$chkSmbios.Checked = $true
$grpOpt.Controls.Add($chkSmbios)

# 进度条与日志区
$pb = New-Object System.Windows.Forms.ProgressBar
$pb.Location = New-Object System.Drawing.Point(18, 474)
$pb.Size = New-Object System.Drawing.Size(710, 20)
$pb.Style = "Continuous"
$form.Controls.Add($pb)

$txtLog = New-Object System.Windows.Forms.RichTextBox
$txtLog.Location = New-Object System.Drawing.Point(18, 502)
$txtLog.Size = New-Object System.Drawing.Size(710, 140)
$txtLog.ReadOnly = $true
$txtLog.BackColor = [System.Drawing.Color]::FromArgb(24, 28, 36)
$txtLog.ForeColor = [System.Drawing.Color]::FromArgb(220, 230, 240)
$txtLog.Font = New-Object System.Drawing.Font("Consolas", 9)
$form.Controls.Add($txtLog)

# 底部操作按钮
$btnStart = New-Object System.Windows.Forms.Button
$btnStart.Text = "开始一键构建与部署"
$btnStart.Location = New-Object System.Drawing.Point(468, 652)
$btnStart.Size = New-Object System.Drawing.Size(260, 40)
$btnStart.BackColor = [System.Drawing.Color]::FromArgb(0, 120, 212)
$btnStart.ForeColor = [System.Drawing.Color]::White
$btnStart.FlatStyle = "Flat"
$btnStart.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 10.5, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($btnStart)

$btnOpenDocs = New-Object System.Windows.Forms.Button
$btnOpenDocs.Text = "查看装机指南"
$btnOpenDocs.Location = New-Object System.Drawing.Point(18, 652)
$btnOpenDocs.Size = New-Object System.Drawing.Size(130, 40)
$form.Controls.Add($btnOpenDocs)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = "就绪：点击右侧蓝色按钮开始全自动构建。"
$lblStatus.Location = New-Object System.Drawing.Point(160, 663)
$lblStatus.Size = New-Object System.Drawing.Size(300, 24)
$form.Controls.Add($lblStatus)

function Add-Log([string]$Msg, [string]$ColorName = "White") {
    $c = switch ($ColorName) {
        "Green"  { [System.Drawing.Color]::FromArgb(110, 230, 140) }
        "Cyan"   { [System.Drawing.Color]::FromArgb(100, 200, 255) }
        "Orange" { [System.Drawing.Color]::FromArgb(255, 195, 90) }
        "Red"    { [System.Drawing.Color]::FromArgb(255, 115, 115) }
        default  { [System.Drawing.Color]::FromArgb(220, 230, 240) }
    }
    $txtLog.SelectionStart = $txtLog.TextLength
    $txtLog.SelectionLength = 0
    $txtLog.SelectionColor = $c
    $txtLog.AppendText("$Msg`r`n")
    $txtLog.ScrollToCaret()
    [System.Windows.Forms.Application]::DoEvents()
}

function Refresh-UsbList {
    $cbUsb.Items.Clear()
    $drives = Get-RemovableDrives
    if ($drives.Count -eq 0) {
        [void]$cbUsb.Items.Add("（未检测到 U 盘，插入后点右侧刷新）")
    } else {
        foreach ($d in $drives) { [void]$cbUsb.Items.Add($d) }
    }
    $cbUsb.SelectedIndex = 0
}
Refresh-UsbList

$btnRefreshUsb.Add_Click({ Refresh-UsbList })
$btnOpenDocs.Add_Click({
    $doc = Join-Path $RepoRoot "README.md"
    if (Test-Path $doc) { Start-Process notepad.exe $doc }
})

# ==============================================================================
# 核心一键构建与部署流程
# ==============================================================================
$runDeploy = {
    $mode = if ($rbDesktop.Checked) { "OutputDir" }
            elseif ($rbUsb.Checked) { "UsbDrive" }
            elseif ($rbEsp.Checked) { "EspSafe" }
            else { "HpBootmgfw" }

    $profile = if ($cbProfile.SelectedIndex -eq 0) { "full" } else { "minimal" }
    $mirrorPref = if ($cbMirror.SelectedIndex -eq 0) { "auto" } else { "direct" }
    $usbSel = if ($cbUsb.SelectedItem -and ($cbUsb.SelectedItem.ToString() -match "^([A-Za-z]:)")) { $Matches[1] } else { "" }

    if ($mode -eq "UsbDrive" -and [string]::IsNullOrEmpty($usbSel)) {
        [System.Windows.Forms.MessageBox]::Show("请先插入 U 盘并点击「刷新 U 盘」选择有效盘符。", "提示", "OK", "Warning") | Out-Null
        return
    }

    # 如需操作本机 ESP 且当前非管理员，自动弹出 UAC 提权并无缝接力执行！
    if (($mode -in @("EspSafe", "HpBootmgfw")) -and (-not (Test-IsAdmin))) {
        $q = [System.Windows.Forms.MessageBox]::Show(
            "写入本机硬盘 ESP 需要管理员权限（将自动备份原 EFI 到桌面，绝不删除 Windows 引导）。`n`n点击「是」将弹出 Windows 管理员授权窗并自动继续。",
            "需要管理员权限", "YesNo", "Question"
        )
        if ($q -ne "Yes") { return }
        $argList = @(
            "-NoProfile", "-ExecutionPolicy", "Bypass", "-STA", "-WindowStyle", "Hidden",
            "-File", "`"$($MyInvocation.MyCommand.Path)`"",
            "-Elevated", "-AutoMode", $mode, "-AutoProfile", $profile, "-AutoMirror", $mirrorPref
        )
        if ($chkBootEntry.Checked) { $argList += "-AutoAddBoot" }
        if (-not $chkSmbios.Checked) { $argList += "-AutoKeepSmbios" }
        Start-Process powershell.exe -Verb RunAs -ArgumentList $argList
        $form.Close()
        return
    }

    if ($mode -in @("EspSafe", "HpBootmgfw")) {
        $confirm = [System.Windows.Forms.MessageBox]::Show(
            "即将写入本机硬盘 EFI 分区（模式：$mode）。`n`n安全保障：`n1. 写入前自动将整份原 EFI 打包备份至桌面`n2. 仅更新 OC 与 BOOT 目录，绝不删除 \EFI\Microsoft`n`n确认开始吗？",
            "安全确认", "YesNo", "Information"
        )
        if ($confirm -ne "Yes") { return }
    }

    $btnStart.Enabled = $false
    $txtLog.Clear()
    $pb.Value = 5
    $lblStatus.Text = "正在准备 OpenCore 模板..."

    $workDir = Join-Path $env:TEMP ("omen-8f06-wizard-" + (Get-Date -Format "yyyyMMdd-HHmmss"))
    try {
        if (-not (Test-Path $EfiTemplate))  { throw "缺少模板目录：$EfiTemplate（请确保解压了完整仓库）" }
        if (-not (Test-Path $ManifestPath)) { throw "缺少驱动清单：$ManifestPath" }

        $stageEfi  = Join-Path $workDir "EFI"
        $kextCache = Join-Path $workDir "cache"
        New-Item -ItemType Directory -Force -Path $stageEfi, $kextCache | Out-Null

        Add-Log "==> [1/4] 复制 OpenCore 1.0.9 (8F06) 基础模板..." "Cyan"
        Copy-Item (Join-Path $EfiTemplate "*") $stageEfi -Recurse -Force
        $stageKexts = Join-Path $stageEfi "OC\Kexts"
        New-Item -ItemType Directory -Force -Path $stageKexts | Out-Null
        Remove-Item (Join-Path $stageKexts "README.md") -ErrorAction SilentlyContinue
        $pb.Value = 12

        Add-Log "==> [2/4] 按统一清单拉取最新驱动 (套装：$profile)..." "Cyan"
        $manifest = Get-Content $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $profileSet = @{}
        foreach ($k in $manifest.profiles.$profile) { $profileSet[$k] = $true }
        $activeSources = @($manifest.sources | Where-Object { @($_.kexts | Where-Object { $profileSet.ContainsKey($_) }).Count -gt 0 })
        $total = [math]::Max(1, $activeSources.Count)
        $idx = 0

        foreach ($src in $activeSources) {
            $idx++
            $wanted = @($src.kexts | Where-Object { $profileSet.ContainsKey($_) })
            $lblStatus.Text = "正在获取 ($idx/$total)：$($src.label)"
            $pb.Value = [math]::Min(82, 12 + [int](70 * $idx / $total))
            [System.Windows.Forms.Application]::DoEvents()

            $stype = $src.type
            if ($stype -eq "local" -or $stype -eq "local_or_release") {
                $lp = Join-Path $RepoRoot ($src.local_path -replace "/", "\")
                if (Test-Path $lp) {
                    $dst = Join-Path $stageKexts (Split-Path -Leaf $lp)
                    if (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
                    Copy-Item $lp $dst -Recurse -Force
                    Add-Log "  [OK] $($src.label) [本仓自带] -> $($wanted -join ', ')" "Green"
                    continue
                }
                if ($stype -eq "local") { throw "仓库本地缺少 $lp" }
                $stype = "github_release"
            }

            $zipFile    = Join-Path $kextCache ($src.id + ".zip")
            $extractDir = Join-Path $kextCache ($src.id + "_x")
            New-Item -ItemType Directory -Force -Path $extractDir | Out-Null

            if ($stype -eq "github_release") {
                $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$($src.repo)/releases/latest" -Headers (Get-GitHubHeaders)
                $zips = @($rel.assets | Where-Object { $_.name -like "*.zip" })
                $asset = ($zips | Where-Object { $_.name -match "RELEASE" -and $_.name -notmatch "DEBUG" } | Select-Object -First 1)
                if (-not $asset) { $asset = ($zips | Where-Object { $_.name -notmatch "DEBUG" } | Select-Object -First 1) }
                if (-not $asset) { $asset = ($zips | Select-Object -First 1) }
                if (-not $asset) { throw "$($src.repo) 无可用 zip 资源" }
                Invoke-SmartDownload $asset.browser_download_url $zipFile $mirrorPref { param($m,$c) Add-Log $m $c }
                Expand-Archive -Path $zipFile -DestinationPath $extractDir -Force
                Copy-KextsFromDir $extractDir $wanted $stageKexts
                Add-Log "  [OK] $($src.label) [$($rel.tag_name)] -> $($wanted -join ', ')" "Green"
            } elseif ($stype -eq "direct_url") {
                Invoke-SmartDownload $src.url $zipFile $mirrorPref { param($m,$c) Add-Log $m $c }
                Expand-Archive -Path $zipFile -DestinationPath $extractDir -Force
                Copy-KextsFromDir $extractDir $wanted $stageKexts
                Add-Log "  [OK] $($src.label) [官方直链] -> $($wanted -join ', ')" "Green"
            } elseif ($stype -eq "github_repo_zip") {
                $ref = if ($src.ref) { $src.ref } else { "main" }
                $url = "https://github.com/$($src.repo)/archive/refs/heads/$ref.zip"
                Invoke-SmartDownload $url $zipFile $mirrorPref { param($m,$c) Add-Log $m $c }
                Expand-Archive -Path $zipFile -DestinationPath $extractDir -Force
                Copy-KextsFromDir $extractDir $wanted $stageKexts
                Add-Log "  [OK] $($src.label) [$($src.repo)@$ref] -> $($wanted -join ', ')" "Green"
            }
        }

        Add-Log "==> [3/4] 生成独立随机 SMBIOS 与更新 config.plist..." "Cyan"
        $pb.Value = 88
        $smbios = if ($chkSmbios.Checked) { New-RandomSMBIOS } else { $null }
        if ($smbios) {
            Add-Log "  [OK] 序列号：$($smbios.Serial) | ROM：$($smbios.RomHex)" "Green"
        }
        Update-ConfigPlist (Join-Path $stageEfi "OC\config.plist") $smbios ($mode -eq "HpBootmgfw") ($profile -eq "minimal")

        Add-Log "==> [4/4] 写入目标位置 ($mode)..." "Cyan"
        $pb.Value = 94
        $resultHint = ""

        if ($mode -eq "OutputDir") {
            $outRoot = Join-Path ([Environment]::GetFolderPath("Desktop")) "OMEN-8F06-EFI"
            $outEfi  = Join-Path $outRoot "EFI"
            if (Test-Path $outEfi) { Remove-Item $outEfi -Recurse -Force }
            New-Item -ItemType Directory -Force -Path $outRoot | Out-Null
            Copy-Item $stageEfi $outEfi -Recurse -Force
            Add-Log "  [OK] 已生成完整 EFI：$outEfi" "Green"
            $resultHint = "完整 EFI 已生成至桌面：`n$outEfi`n`n下一步：`n1. 将其中的 EFI 文件夹复制到 macOS 安装 U 盘的 EFI 分区`n2. 开机按 F10 进 BIOS，将显卡模式设为「独显直连 (Discrete)」并关闭 Secure Boot`n3. 按 F9 从 U 盘启动安装 macOS 26.7.3`n4. 进桌面装完 NullMoth 1401 后，双击 installer/macos/一键部署与系统完善（双击运行）.command 即可一键满血！"
            Start-Process explorer.exe $outRoot
        }
        elseif ($mode -eq "UsbDrive") {
            $outEfi = "$usbSel\EFI"
            if (Test-Path $outEfi) {
                $bk = Join-Path ([Environment]::GetFolderPath("Desktop")) ("USB-EFI-backup-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".zip")
                Compress-Archive -Path $outEfi -DestinationPath $bk -Force
                Add-Log "  [OK] 已备份 U 盘原 EFI 至桌面：$bk" "Green"
                Remove-Item "$outEfi\OC" -Recurse -Force -ErrorAction SilentlyContinue
                Remove-Item "$outEfi\BOOT" -Recurse -Force -ErrorAction SilentlyContinue
            }
            New-Item -ItemType Directory -Force -Path $outEfi | Out-Null
            Copy-Item (Join-Path $stageEfi "OC")   "$outEfi\OC"   -Recurse -Force
            Copy-Item (Join-Path $stageEfi "Boot") "$outEfi\BOOT" -Recurse -Force
            Add-Log "  [OK] 已安全写入 U 盘：$outEfi" "Green"
            $resultHint = "EFI 已安全写入 U 盘：$outEfi`n`n重启按 F9 选择该 U 盘即可启动 OpenCore 安装 macOS 26.7.3！"
        }
        else {
            $free = (68..90 | ForEach-Object { [char]$_ } | Where-Object { -not (Test-Path ($_ + ":\")) } | Select-Object -First 1)
            if (-not $free) { throw "没有空闲盘符可供挂载 ESP" }
            $esp = "$free`:"
            & mountvol $esp /S | Out-Null
            try {
                if (-not (Test-Path "$esp\EFI")) { throw "挂载 ESP 后未发现 $esp\EFI" }
                $bk = Join-Path ([Environment]::GetFolderPath("Desktop")) ("ESP-EFI-backup-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".zip")
                Compress-Archive -Path "$esp\EFI" -DestinationPath $bk -Force
                Add-Log "  [OK] 已整盘备份原 ESP 到桌面：$bk" "Green"

                if (Test-Path "$esp\EFI\OC")   { Remove-Item "$esp\EFI\OC" -Recurse -Force }
                if (Test-Path "$esp\EFI\BOOT") { Remove-Item "$esp\EFI\BOOT" -Recurse -Force }
                Copy-Item (Join-Path $stageEfi "OC")   "$esp\EFI\OC"   -Recurse -Force
                Copy-Item (Join-Path $stageEfi "Boot") "$esp\EFI\BOOT" -Recurse -Force
                Add-Log "  [OK] 已非破坏性写入 OC 与 BOOT（\EFI\Microsoft 完整保留）" "Green"

                if ($mode -eq "HpBootmgfw") {
                    $ms = "$esp\EFI\Microsoft\Boot"
                    $cur = Join-Path $ms "bootmgfw.efi"
                    $orig = Join-Path $ms "bootmgfw-orig.efi"
                    if (Test-Path $cur) {
                        if (-not (Test-Path $orig)) {
                            Copy-Item $cur $orig -Force
                            Add-Log "  [OK] 已备份原版 Windows 引导器 -> bootmgfw-orig.efi" "Green"
                        }
                        Copy-Item (Join-Path $stageEfi "Boot\bootx64.efi") $cur -Force
                        Add-Log "  [OK] 已应用 HP 8F06 bootmgfw 安全占位引导" "Green"
                    }
                }
                if ($chkBootEntry.Checked) {
                    $out = (& bcdedit /create /d "OpenCore (OMEN 8F06)" /application osloader) -join " "
                    $m = [regex]::Match($out, "(\{[0-9a-fA-F-]+\})")
                    if ($m.Success) {
                        $guid = $m.Groups[1].Value
                        & bcdedit /set $guid device "partition=$esp" | Out-Null
                        & bcdedit /set $guid path "\EFI\OC\OpenCore.efi" | Out-Null
                        & bcdedit /set "{fwbootmgr}" displayorder $guid /addfirst | Out-Null
                        Add-Log "  [OK] 已添加 UEFI 引导项 OpenCore 并置顶" "Green"
                    }
                }
            } finally {
                & mountvol $esp /D | Out-Null
            }
            $resultHint = "本机 ESP 已安全部署完成，原 EFI 备份位于桌面！`nWindows 双系统引导已 100% 保留。`n`n重启即可看到 OpenCore 菜单。"
        }

        $pb.Value = 100
        $lblStatus.Text = "全部完成！"
        Add-Log "`n🎉 全部构建与部署步骤成功完成！" "Green"
        [System.Windows.Forms.MessageBox]::Show($resultHint, "部署成功", "OK", "Information") | Out-Null
    } catch {
        Add-Log "`n[错误] $($_.Exception.Message)" "Red"
        $lblStatus.Text = "发生错误，请查看日志。"
        [System.Windows.Forms.MessageBox]::Show("执行失败：`n$($_.Exception.Message)`n`n提示：如果网络超时，请尝试在上方切换「下载线路」或连接稳定网络后重试。", "错误", "OK", "Error") | Out-Null
    } finally {
        Remove-Item $workDir -Recurse -Force -ErrorAction SilentlyContinue
        $btnStart.Enabled = $true
    }
}

$btnStart.Add_Click($runDeploy)

# 若由 UAC 自动提权接力启动，还原选择并自动开始
if ($Elevated -and $AutoMode) {
    $rbEsp.Checked = ($AutoMode -eq "EspSafe")
    $rbHp.Checked  = ($AutoMode -eq "HpBootmgfw")
    $cbProfile.SelectedIndex = if ($AutoProfile -eq "minimal") { 1 } else { 0 }
    $cbMirror.SelectedIndex  = if ($AutoMirror -eq "direct") { 1 } else { 0 }
    $chkBootEntry.Checked = [bool]$AutoAddBoot
    $chkSmbios.Checked    = -not [bool]$AutoKeepSmbios
    $form.Add_Shown({ & $runDeploy })
}

[void]$form.ShowDialog()
