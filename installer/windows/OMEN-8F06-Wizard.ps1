#Requires -Version 5.1
<#
  HP OMEN 16 (主板 8F06 · Ryzen 9 9955HX + RTX 5060 / 5070)
  Windows 一键图形化防踩坑装机与双系统工具箱 (v2.1.0)
  联合维护：@xiaoyizpast & @Game-5040 (MIT License)

  双击同目录下的「安装与制作EFI（双击运行）.bat」即可启动，全程图形化零命令行。
  内置避坑增强：
    - 修复 Windows 锁死 BCD 导致 ESP 备份失败（bcdedit /export + robocopy /XF BCD）
    - 修复 Windows 11 无法直接操作可移动 U 盘隐藏 GPT ESP 的 VDS 报错（两步法）
    - HP 8F06 占位模式自动写入 .contentVisibility 消除套娃重复项与 NO NAME 灰盘
    - 自动附带 NullMothSafe.efi 急救工具（SHA-256 校验）与 RecoveryKit（联网/黑屏急救）
    - 独立工具箱标签页：一键修双系统 8 小时时间差、关闭快速启动、挂载隐藏 U 盘 ESP、提 OC 日志
#>
param(
    [switch]$Elevated,
    [string]$AutoAction = "",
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
$RecoveryKit  = Join-Path $RepoRoot "installer\recovery-kit"

$NullMothSafeUrl    = "https://raw.githubusercontent.com/nullmoth/1401/3742afa/mac/Resources/NullMothSafe.efi"
$NullMothSafeSha256 = "54F03812A91BED6EC7AD755554C520316443C8E08F755D25420F289CB2E9D734"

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
    $board = ""; $cpu = ""; $gpus = ""; $utc = $false; $fastBoot = $true
    try { $board = (Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue).Product } catch {}
    try { $cpu   = (Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1).Name } catch {}
    try { $gpus  = ((Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) -join " / ") } catch {}
    try {
        $v = (Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation' -Name RealTimeIsUniversal -ErrorAction SilentlyContinue).RealTimeIsUniversal
        $utc = ($v -eq 1)
    } catch {}
    try {
        $fb = (Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name HiberbootEnabled -ErrorAction SilentlyContinue).HiberbootEnabled
        $fastBoot = ($fb -ne 0)
    } catch {}
    return @{
        Board    = if ($board) { $board.Trim() } else { "未知主板" }
        CPU      = if ($cpu)   { $cpu.Trim() }   else { "未知处理器" }
        GPU      = if ($gpus)  { $gpus.Trim() }  else { "未知显卡" }
        Is8F06   = ($board -match "8F06")
        IsUtc    = $utc
        FastBoot = $fastBoot
    }
}

function Get-UsbDiskItems {
    $items = @()
    try {
        $disks = Get-Disk -ErrorAction SilentlyContinue | Where-Object { $_.BusType -eq 'USB' -and (-not $_.IsSystem) -and (-not $_.IsBoot) }
        foreach ($d in $disks) {
            $gb = [math]::Round($d.Size / 1GB, 1)
            $parts = @(Get-Partition -DiskNumber $d.Number -ErrorAction SilentlyContinue)
            $ltrs = @($parts | Where-Object { $_.DriveLetter } | ForEach-Object { "$($_.DriveLetter):" })
            $ltrTxt = if ($ltrs.Count -gt 0) { $ltrs -join "," } else { "隐藏ESP" }
            $items += "Disk $($d.Number) | $ltrTxt | $($d.FriendlyName) (${gb}GB)"
        }
    } catch {}
    if ($items.Count -eq 0) {
        try {
            $vols = Get-CimInstance Win32_LogicalDisk -Filter "DriveType=2" -ErrorAction SilentlyContinue
            foreach ($v in $vols) {
                $gb = if ($v.Size) { [math]::Round($v.Size / 1GB, 1) } else { 0 }
                $items += "Drive | $($v.DeviceID) | $($v.VolumeName) (${gb}GB)"
            }
        } catch {}
    }
    return $items
}

function Get-GitHubHeaders([string]$Accept = "application/vnd.github+json") {
    $h = @{ "User-Agent" = "OMEN-8F06-WinWizard/2.1"; "Accept" = $Accept }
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
        Serial = $serial; MLB = $mlb; UUID = $uuid
        RomB64 = [Convert]::ToBase64String($romBytes)
        RomHex = ($romBytes | ForEach-Object { $_.ToString("X2") }) -join ":"
    }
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
            if ((Test-Path $OutFile) -and ((Get-Item $OutFile).Length -gt 512)) { return }
        } catch {
            $lastErr = $_.Exception.Message
            & $LogFn "    线路超时，自动切换备用线路... ($lastErr)" "Orange"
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

function Write-AsciiNoBom([string]$Path, [string]$Content) {
    [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding($false)))
}

function Backup-InternalEspSafely([string]$EspDrv, [string]$DestZip, [scriptblock]$LogFn) {
    # 避坑 8：Windows 独占锁定 \EFI\Microsoft\Boot\BCD，必须先 bcdedit /export 再 robocopy /XF BCD
    $tmpBk = Join-Path $env:TEMP ("esp-safe-bk-" + (Get-Date -Format "yyyyMMdd-HHmmss"))
    New-Item -ItemType Directory -Force -Path "$tmpBk\EFI" | Out-Null
    try {
        & bcdedit /export "$tmpBk\BCD.bak" | Out-Null
        & $LogFn "  [OK] 已通过 bcdedit /export 导出 BCD.bak（避开 Windows 文件锁）" "Green"
    } catch {
        & $LogFn "  [WARN] bcdedit /export 跳过：$($_.Exception.Message)" "Orange"
    }
    $null = & robocopy "$EspDrv\EFI" "$tmpBk\EFI" /E /R:1 /W:1 /XF BCD BCD.LOG* /NFL /NDL /NJH /NJS
    if ($LASTEXITCODE -ge 8) {
        throw "robocopy 备份 ESP 失败（退出码 $LASTEXITCODE）"
    }
    if (Test-Path $DestZip) { Remove-Item $DestZip -Force }
    Compress-Archive -Path "$tmpBk\*" -DestinationPath $DestZip -Force
    Remove-Item $tmpBk -Recurse -Force -ErrorAction SilentlyContinue
}

function Update-ConfigPlist([string]$ConfigPath, [hashtable]$Smbios, [bool]$AddHpBless, [bool]$MinimalMode, [bool]$IncludeSafeTool) {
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
    if ($IncludeSafeTool -and ($text -notmatch "NullMothSafe\.efi")) {
        $toolXml = @"
<key>Tools</key>
		<array>
			<dict>
				<key>Arguments</key>
				<string></string>
				<key>Auxiliary</key>
				<true/>
				<key>Comment</key>
				<string>NullMoth 1401 emergency recovery tool (boot without NVIDIA driver)</string>
				<key>Enabled</key>
				<true/>
				<key>Flavour</key>
				<string>Auto</string>
				<key>FullNvramAccess</key>
				<false/>
				<key>Name</key>
				<string>1401: NullMothSafe Recovery</string>
				<key>Path</key>
				<string>NullMothSafe.efi</string>
				<key>RealPath</key>
				<false/>
				<key>TextMode</key>
				<false/>
			</dict>
		</array>
"@
        $text = $text -replace "<key>Tools</key>\s*<array/>", $toolXml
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
    Write-AsciiNoBom $ConfigPath $text
}

function Request-Elevation([string]$ActionName, [string]$Mode = "", [string]$Prof = "full", [string]$Mir = "auto", [string]$Usb = "", [bool]$AddBoot = $false, [bool]$KeepSm = $false) {
    $q = [System.Windows.Forms.MessageBox]::Show(
        "此操作需要 Windows 管理员权限（系统注册表 / 硬盘或 U 盘 EFI 分区）。`n`n点击「是」将弹出 UAC 授权窗并自动继续执行。",
        "需要管理员权限", "YesNo", "Question"
    )
    if ($q -ne "Yes") { return $false }
    $argList = @(
        "-NoProfile", "-ExecutionPolicy", "Bypass", "-STA", "-WindowStyle", "Hidden",
        "-File", "`"$($MyInvocation.MyCommand.Path)`"",
        "-Elevated", "-AutoAction", $ActionName
    )
    if ($Mode) { $argList += @("-AutoMode", $Mode, "-AutoProfile", $Prof, "-AutoMirror", $Mir) }
    if ($Usb)  { $argList += @("-AutoUsb", $Usb) }
    if ($AddBoot) { $argList += "-AutoAddBoot" }
    if ($KeepSm)  { $argList += "-AutoKeepSmbios" }
    Start-Process powershell.exe -Verb RunAs -ArgumentList $argList
    $form.Close()
    return $true
}

# ==============================================================================
# 构建现代 3 标签页 Windows Forms 图形化防踩坑向导
# ==============================================================================
$form = New-Object System.Windows.Forms.Form
$form.Text = "HP OMEN 16 (8F06) · macOS 26.7.3 图形化避坑装机向导 v2.1.0"
$form.Size = New-Object System.Drawing.Size(800, 760)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false
$form.BackColor = [System.Drawing.Color]::FromArgb(244, 246, 250)
$form.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9.5)

# 顶部深蓝标题条
$header = New-Object System.Windows.Forms.Panel
$header.Dock = "Top"
$header.Height = 74
$header.BackColor = [System.Drawing.Color]::FromArgb(18, 30, 52)
$form.Controls.Add($header)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = "HP OMEN 16 (主板 8F06) · macOS 26.7.3 防踩坑图形向导 v2.1.0"
$lblTitle.ForeColor = [System.Drawing.Color]::White
$lblTitle.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 14, [System.Drawing.FontStyle]::Bold)
$lblTitle.AutoSize = $true
$lblTitle.Location = New-Object System.Drawing.Point(20, 12)
$header.Controls.Add($lblTitle)

$lblSub = New-Object System.Windows.Forms.Label
$lblSub.Text = "联合维护：@xiaoyizpast & @Game-5040 | 内置 9 大装机避坑防护 · Recovery 急救包 · 双系统时区一键修复"
$lblSub.ForeColor = [System.Drawing.Color]::FromArgb(178, 200, 228)
$lblSub.AutoSize = $true
$lblSub.Location = New-Object System.Drawing.Point(22, 44)
$header.Controls.Add($lblSub)

# 主 TabControl
$tabs = New-Object System.Windows.Forms.TabControl
$tabs.Location = New-Object System.Drawing.Point(14, 84)
$tabs.Size = New-Object System.Drawing.Size(756, 424)
$form.Controls.Add($tabs)

$tabDeploy  = New-Object System.Windows.Forms.TabPage " 🚀 1. 一键制作与部署 EFI "
$tabToolbox = New-Object System.Windows.Forms.TabPage " 🛠️ 2. 双系统与 U 盘避坑工具箱 "
$tabGuide   = New-Object System.Windows.Forms.TabPage " 📖 3. 装机 9 大避坑速查 "
foreach ($tp in @($tabDeploy, $tabToolbox, $tabGuide)) {
    $tp.BackColor = [System.Drawing.Color]::FromArgb(248, 250, 253)
    [void]$tabs.TabPages.Add($tp)
}

# --- TAB 1：部署 EFI ---
$hw = Get-HardwareSummary
$grpHw = New-Object System.Windows.Forms.GroupBox
$grpHw.Text = " 本机环境自动体检 "
$grpHw.Location = New-Object System.Drawing.Point(12, 10)
$grpHw.Size = New-Object System.Drawing.Size(724, 90)
$grpHw.BackColor = [System.Drawing.Color]::White
$tabDeploy.Controls.Add($grpHw)

$lblHwInfo = New-Object System.Windows.Forms.Label
$boardTag = if ($hw.Is8F06) { "✅ HP 8F06 匹配" } else { "⚠️ 非 8F06 主板" }
$utcTag   = if ($hw.IsUtc)  { "✅ UTC 时钟已修复" } else { "⚠️ 时钟未切 UTC（双系统会差8小时，可切标签页2一键修）" }
$lblHwInfo.Text = "主板：$($hw.Board) [$boardTag]   |   双系统时钟：$utcTag`nCPU：$($hw.CPU)`nGPU：$($hw.GPU)"
$lblHwInfo.Location = New-Object System.Drawing.Point(12, 22)
$lblHwInfo.Size = New-Object System.Drawing.Size(700, 62)
$lblHwInfo.ForeColor = if ($hw.Is8F06) { [System.Drawing.Color]::FromArgb(20, 110, 60) } else { [System.Drawing.Color]::FromArgb(175, 90, 0) }
$grpHw.Controls.Add($lblHwInfo)

$grpMode = New-Object System.Windows.Forms.GroupBox
$grpMode.Text = " 选择部署方式（所有模式均自动附带 NullMothSafe.efi 急救工具） "
$grpMode.Location = New-Object System.Drawing.Point(12, 108)
$grpMode.Size = New-Object System.Drawing.Size(724, 174)
$grpMode.BackColor = [System.Drawing.Color]::White
$tabDeploy.Controls.Add($grpMode)

$rbDesktop = New-Object System.Windows.Forms.RadioButton
$rbDesktop.Text = "【最安全推荐】导出到桌面 OMEN-8F06-EFI（同时附带 RecoveryKit 联网/黑屏急救包，零风险）"
$rbDesktop.Location = New-Object System.Drawing.Point(14, 24)
$rbDesktop.Size = New-Object System.Drawing.Size(695, 24)
$rbDesktop.Checked = $true
$grpMode.Controls.Add($rbDesktop)

$rbUsb = New-Object System.Windows.Forms.RadioButton
$rbUsb.Text = "安全写入 U 盘（避开 VDS 报错，自动附带 RecoveryKit）："
$rbUsb.Location = New-Object System.Drawing.Point(14, 56)
$rbUsb.Size = New-Object System.Drawing.Size(350, 24)
$grpMode.Controls.Add($rbUsb)

$cbUsb = New-Object System.Windows.Forms.ComboBox
$cbUsb.DropDownStyle = "DropDownList"
$cbUsb.Location = New-Object System.Drawing.Point(366, 54)
$cbUsb.Size = New-Object System.Drawing.Size(250, 26)
$grpMode.Controls.Add($cbUsb)

$btnRefreshUsb = New-Object System.Windows.Forms.Button
$btnRefreshUsb.Text = "刷新 U 盘"
$btnRefreshUsb.Location = New-Object System.Drawing.Point(622, 53)
$btnRefreshUsb.Size = New-Object System.Drawing.Size(88, 26)
$grpMode.Controls.Add($btnRefreshUsb)

$rbEsp = New-Object System.Windows.Forms.RadioButton
$rbEsp.Text = "安全更新本机硬盘 ESP（bcdedit+robocopy 避开 BCD 锁备份至桌面，100% 保留 Windows）"
$rbEsp.Location = New-Object System.Drawing.Point(14, 90)
$rbEsp.Size = New-Object System.Drawing.Size(695, 24)
$grpMode.Controls.Add($rbEsp)

$rbHp = New-Object System.Windows.Forms.RadioButton
$rbHp.Text = "HP 8F06 无套娃强制兼容模式（自动写 .contentVisibility 隐藏重复项，保留 bootmgfw-orig.efi）"
$rbHp.Location = New-Object System.Drawing.Point(14, 122)
$rbHp.Size = New-Object System.Drawing.Size(695, 24)
$grpMode.Controls.Add($rbHp)

$chkBootEntry = New-Object System.Windows.Forms.CheckBox
$chkBootEntry.Text = "将 OpenCore 注册为 UEFI 第一启动项（仅写入本机 ESP 时生效）"
$chkBootEntry.Location = New-Object System.Drawing.Point(34, 148)
$chkBootEntry.Size = New-Object System.Drawing.Size(560, 20)
$chkBootEntry.Checked = $true
$grpMode.Controls.Add($chkBootEntry)

$grpOpt = New-Object System.Windows.Forms.GroupBox
$grpOpt.Text = " 智能网络与自动化配置 "
$grpOpt.Location = New-Object System.Drawing.Point(12, 290)
$grpOpt.Size = New-Object System.Drawing.Size(724, 96)
$grpOpt.BackColor = [System.Drawing.Color]::White
$tabDeploy.Controls.Add($grpOpt)

$lblNet = New-Object System.Windows.Forms.Label; $lblNet.Text = "下载线路："; $lblNet.Location = New-Object System.Drawing.Point(14, 28); $lblNet.AutoSize = $true
$grpOpt.Controls.Add($lblNet)
$cbMirror = New-Object System.Windows.Forms.ComboBox; $cbMirror.DropDownStyle = "DropDownList"; $cbMirror.Location = New-Object System.Drawing.Point(90, 24); $cbMirror.Size = New-Object System.Drawing.Size(270, 26)
[void]$cbMirror.Items.Add("智能自动切换（国内加速优先，失败切直连）")
[void]$cbMirror.Items.Add("GitHub 官方直连（适合代理/海外网络）")
$cbMirror.SelectedIndex = 0
$grpOpt.Controls.Add($cbMirror)

$lblProf = New-Object System.Windows.Forms.Label; $lblProf.Text = "驱动套装："; $lblProf.Location = New-Object System.Drawing.Point(380, 28); $lblProf.AutoSize = $true
$grpOpt.Controls.Add($lblProf)
$cbProfile = New-Object System.Windows.Forms.ComboBox; $cbProfile.DropDownStyle = "DropDownList"; $cbProfile.Location = New-Object System.Drawing.Point(456, 24); $cbProfile.Size = New-Object System.Drawing.Size(252, 26)
[void]$cbProfile.Items.Add("完整满血版（推荐 · 25 个 26.7.3 驱动）")
[void]$cbProfile.Items.Add("装机极简版（仅引导+有线+键盘+USB）")
$cbProfile.SelectedIndex = 0
$grpOpt.Controls.Add($cbProfile)

$chkSmbios = New-Object System.Windows.Forms.CheckBox
$chkSmbios.Text = "自动生成独立随机 MacBookPro16,2 SMBIOS 序列号（告别手动 GenSMBIOS，防止撞码）"
$chkSmbios.Location = New-Object System.Drawing.Point(14, 62)
$chkSmbios.Size = New-Object System.Drawing.Size(690, 24)
$chkSmbios.Checked = $true
$grpOpt.Controls.Add($chkSmbios)

# --- TAB 2：双系统与 U 盘避坑工具箱 ---
$grpTime = New-Object System.Windows.Forms.GroupBox
$grpTime.Text = " 🕒 双系统 8 小时时间差与快速启动修复（坑 9） "
$grpTime.Location = New-Object System.Drawing.Point(14, 14)
$grpTime.Size = New-Object System.Drawing.Size(720, 128)
$grpTime.BackColor = [System.Drawing.Color]::White
$tabToolbox.Controls.Add($grpTime)

$lblTimeDesc = New-Object System.Windows.Forms.Label
$lblTimeDesc.Text = "解决从 macOS 重启进 Windows 后时间慢 8 小时及默认 time.windows.com 国内对时超时问题：`n写入 RealTimeIsUniversal=1（UTC 硬件时钟），切换 ntp.aliyun.com + ntp.tencent.com 强制对时。"
$lblTimeDesc.Location = New-Object System.Drawing.Point(16, 24)
$lblTimeDesc.Size = New-Object System.Drawing.Size(690, 40)
$grpTime.Controls.Add($lblTimeDesc)

$btnFixUtc = New-Object System.Windows.Forms.Button; $btnFixUtc.Text = "一键修复双系统 8 小时时间差"; $btnFixUtc.Location = New-Object System.Drawing.Point(16, 74); $btnFixUtc.Size = New-Object System.Drawing.Size(230, 36)
$btnFixUtc.BackColor = [System.Drawing.Color]::FromArgb(0, 120, 212); $btnFixUtc.ForeColor = [System.Drawing.Color]::White; $btnFixUtc.FlatStyle = "Flat"
$grpTime.Controls.Add($btnFixUtc)

$btnRevertUtc = New-Object System.Windows.Forms.Button; $btnRevertUtc.Text = "还原默认本地时间"; $btnRevertUtc.Location = New-Object System.Drawing.Point(258, 74); $btnRevertUtc.Size = New-Object System.Drawing.Size(160, 36)
$grpTime.Controls.Add($btnRevertUtc)

$btnDisableFastBoot = New-Object System.Windows.Forms.Button; $btnDisableFastBoot.Text = "一键关闭 Windows 快速启动"; $btnDisableFastBoot.Location = New-Object System.Drawing.Point(430, 74); $btnDisableFastBoot.Size = New-Object System.Drawing.Size(220, 36)
$grpTime.Controls.Add($btnDisableFastBoot)

$grpUsbTool = New-Object System.Windows.Forms.GroupBox
$grpUsbTool.Text = " 🔌 U 盘隐藏 GPT ESP 安全挂载与 OpenCore 排障日志提取（坑 2 / 坑 4） "
$grpUsbTool.Location = New-Object System.Drawing.Point(14, 156)
$grpUsbTool.Size = New-Object System.Drawing.Size(720, 152)
$grpUsbTool.BackColor = [System.Drawing.Color]::White
$tabToolbox.Controls.Add($grpUsbTool)

$lblUsbTool = New-Object System.Windows.Forms.Label
$lblUsbTool.Text = "选择目标 U 盘（自动屏蔽本机系统盘，绝不误操作内置硬盘）："
$lblUsbTool.Location = New-Object System.Drawing.Point(16, 26); $lblUsbTool.AutoSize = $true
$grpUsbTool.Controls.Add($lblUsbTool)

$cbUsbTool = New-Object System.Windows.Forms.ComboBox; $cbUsbTool.DropDownStyle = "DropDownList"; $cbUsbTool.Location = New-Object System.Drawing.Point(16, 52); $cbUsbTool.Size = New-Object System.Drawing.Size(570, 26)
$grpUsbTool.Controls.Add($cbUsbTool)

$btnRefreshUsb2 = New-Object System.Windows.Forms.Button; $btnRefreshUsb2.Text = "刷新列表"; $btnRefreshUsb2.Location = New-Object System.Drawing.Point(598, 51); $btnRefreshUsb2.Size = New-Object System.Drawing.Size(102, 28)
$grpUsbTool.Controls.Add($btnRefreshUsb2)

$btnMountUsbEsp = New-Object System.Windows.Forms.Button; $btnMountUsbEsp.Text = "安全挂载 U 盘隐藏 ESP (S:)"; $btnMountUsbEsp.Location = New-Object System.Drawing.Point(16, 94); $btnMountUsbEsp.Size = New-Object System.Drawing.Size(220, 38)
$grpUsbTool.Controls.Add($btnMountUsbEsp)

$btnUnmountUsbEsp = New-Object System.Windows.Forms.Button; $btnUnmountUsbEsp.Text = "刷盘并还原为隐藏 ESP"; $btnUnmountUsbEsp.Location = New-Object System.Drawing.Point(248, 94); $btnUnmountUsbEsp.Size = New-Object System.Drawing.Size(200, 38)
$grpUsbTool.Controls.Add($btnUnmountUsbEsp)

$btnGrabLogs = New-Object System.Windows.Forms.Button; $btnGrabLogs.Text = "提取 OpenCore/Panic 日志到桌面"; $btnGrabLogs.Location = New-Object System.Drawing.Point(460, 94); $btnGrabLogs.Size = New-Object System.Drawing.Size(240, 38)
$grpUsbTool.Controls.Add($btnGrabLogs)

# --- TAB 3：装机 9 大避坑速查 ---
$txtGuide = New-Object System.Windows.Forms.RichTextBox
$txtGuide.Location = New-Object System.Drawing.Point(12, 12)
$txtGuide.Size = New-Object System.Drawing.Size(724, 374)
$txtGuide.ReadOnly = $true
$txtGuide.BackColor = [System.Drawing.Color]::White
$txtGuide.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9.2)
$txtGuide.Text = @"
HP OMEN 16 (主板 8F06) macOS 26.7.3 装机 9 大必看避坑清单（完整实测版见 docs/INSTALL-PITFALLS-26.md）

1. 【BIOS 设置】开机按 F10 进 BIOS：关闭 Secure Boot，并将显卡模式设为「独显直连 (Discrete)」。
2. 【U 盘格式报错（坑 2）】Win11 禁止 diskpart 直接格式化可移动 U 盘的 GPT ESP；请使用本向导的「写入 U 盘」或工具箱中的安全挂载（先普通 FAT32 写入，再无损切回 UEFI ESP）。
3. 【Recovery 无原生 Wi-Fi（坑 3）】苹果在线恢复底座较旧，右上角无 Wi-Fi 列表。本向导已自动把 RecoveryKit 放入 U 盘可见分区，进 Recovery 顶部「实用工具 → 终端」运行：
     bash /Volumes/<数据卷名>/RecoveryKit/WTLWireless/recovery-wifi.sh
   （或直接插网线走 RTL8111）。热重启识别不到网卡时，彻底关机断电 5 秒再冷启。
4. 【首次进设置向导全黑仅光标（坑 5）】macOS 26 无 NVIDIA 驱动时无法绘制设置向导。请重启回 Recovery 终端：
   ① 运行 bash /Volumes/<卷名>/RecoveryKit/finish-setup.sh 建临时账号并自动登录桌面；
   ② 在桌面通过 NullMoth 1401 安装 NVIDIA 3.4.1 驱动并重启确认加速生效；
   ③ 确认未开 FileVault 后回 Recovery 运行 bash /Volumes/<卷名>/RecoveryKit/reset-to-setup.sh（已修复 macOS 26 dscl -14120 权限错），保留驱动并重进带加速的全新设置向导（正式账号仍拿 UID 501）。
5. 【装完 NullMoth 首启卡 RTC 行（坑 6）】停在 RTC: Only single RAM bank (128 bytes) 是 NVRM 初始化 RTX 50，首次请耐心等满 2 分钟！若真卡死，开机选单可用已内置的 NullMothSafe.efi 急救项恢复。
6. 【HP 8F06 引导套娃与 NO NAME（坑 8）】使用本向导「HP 8F06 无套娃强制兼容模式」会自动备份原版 bootmgfw-orig.efi 并写入 .contentVisibility 隐藏重复扫描项；同时避开 Windows 锁定 BCD 的备份报错。
7. 【双系统时间差 8 小时（坑 9）】在「双系统与 U 盘避坑工具箱」点「一键修复双系统 8 小时时间差」即可。
8. 【进 macOS 桌面后下一步】直接双击运行仓库内 installer/macos/Macos setup tool.app（或双击 .command），一键装齐内置双麦、Zfan 3.1.1、240Hz Retina HiDPI、亮度记忆、相机特效并自动清掉闪烁雷区！
"@
$tabGuide.Controls.Add($txtGuide)

# 底部全局进度条、彩色日志与启动按钮
$pb = New-Object System.Windows.Forms.ProgressBar
$pb.Location = New-Object System.Drawing.Point(14, 514)
$pb.Size = New-Object System.Drawing.Size(756, 18)
$form.Controls.Add($pb)

$txtLog = New-Object System.Windows.Forms.RichTextBox
$txtLog.Location = New-Object System.Drawing.Point(14, 538)
$txtLog.Size = New-Object System.Drawing.Size(756, 128)
$txtLog.ReadOnly = $true
$txtLog.BackColor = [System.Drawing.Color]::FromArgb(22, 26, 34)
$txtLog.ForeColor = [System.Drawing.Color]::FromArgb(220, 232, 242)
$txtLog.Font = New-Object System.Drawing.Font("Consolas", 9)
$form.Controls.Add($txtLog)

$btnStart = New-Object System.Windows.Forms.Button
$btnStart.Text = "开始一键构建与部署"
$btnStart.Location = New-Object System.Drawing.Point(510, 674)
$btnStart.Size = New-Object System.Drawing.Size(260, 40)
$btnStart.BackColor = [System.Drawing.Color]::FromArgb(0, 120, 212)
$btnStart.ForeColor = [System.Drawing.Color]::White
$btnStart.FlatStyle = "Flat"
$btnStart.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 10.5, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($btnStart)

$btnOpenDocs = New-Object System.Windows.Forms.Button
$btnOpenDocs.Text = "打开踩坑总文档"
$btnOpenDocs.Location = New-Object System.Drawing.Point(14, 674)
$btnOpenDocs.Size = New-Object System.Drawing.Size(136, 40)
$form.Controls.Add($btnOpenDocs)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = "就绪：选择模式后点击右侧按钮开始。"
$lblStatus.Location = New-Object System.Drawing.Point(162, 685)
$lblStatus.Size = New-Object System.Drawing.Size(340, 24)
$form.Controls.Add($lblStatus)

function Add-Log([string]$Msg, [string]$ColorName = "White") {
    $c = switch ($ColorName) {
        "Green"  { [System.Drawing.Color]::FromArgb(110, 235, 140) }
        "Cyan"   { [System.Drawing.Color]::FromArgb(100, 205, 255) }
        "Orange" { [System.Drawing.Color]::FromArgb(255, 195, 90) }
        "Red"    { [System.Drawing.Color]::FromArgb(255, 115, 115) }
        default  { [System.Drawing.Color]::FromArgb(220, 232, 242) }
    }
    $txtLog.SelectionStart = $txtLog.TextLength
    $txtLog.SelectionLength = 0
    $txtLog.SelectionColor = $c
    $txtLog.AppendText("$Msg`r`n")
    $txtLog.ScrollToCaret()
    [System.Windows.Forms.Application]::DoEvents()
}

function Refresh-AllUsb {
    $items = Get-UsbDiskItems
    foreach ($cb in @($cbUsb, $cbUsbTool)) {
        $cb.Items.Clear()
        if ($items.Count -eq 0) {
            [void]$cb.Items.Add("（未检测到 U 盘，插入后点刷新）")
        } else {
            foreach ($it in $items) { [void]$cb.Items.Add($it) }
        }
        $cb.SelectedIndex = 0
    }
}
Refresh-AllUsb

$btnRefreshUsb.Add_Click({ Refresh-AllUsb })
$btnRefreshUsb2.Add_Click({ Refresh-AllUsb })
$btnOpenDocs.Add_Click({
    $doc = Join-Path $RepoRoot "docs\INSTALL-PITFALLS-26.md"
    if (Test-Path $doc) { Start-Process notepad.exe $doc }
})

function Parse-SelectedDiskNumber([System.Windows.Forms.ComboBox]$Combo) {
    if ($Combo.SelectedItem -and ($Combo.SelectedItem.ToString() -match "^Disk\s+(\d+)")) {
        return [int]$Matches[1]
    }
    return -1
}

function Parse-SelectedDriveLetter([System.Windows.Forms.ComboBox]$Combo) {
    if ($Combo.SelectedItem -and ($Combo.SelectedItem.ToString() -match "([A-Za-z]:)")) {
        return $Matches[1]
    }
    return ""
}

# ==============================================================================
# Tab 2 工具箱动作
# ==============================================================================
$doFixUtc = {
    if (-not (Test-IsAdmin)) { [void](Request-Elevation -ActionName "FixUtc"); return }
    try {
        Add-Log "==> 正在修复 Windows + macOS 双系统 8 小时时间差..." "Cyan"
        $out = & (Join-Path $RepoRoot "tools\windows\fix-windows-utc-time.ps1") 2>&1 | Out-String
        Add-Log $out.Trim() "Green"
        [System.Windows.Forms.MessageBox]::Show("双系统 UTC 硬件时钟与国内 NTP 对时已修复完成！", "成功", "OK", "Information") | Out-Null
    } catch { Add-Log "[ERR] $($_.Exception.Message)" "Red" }
}
$btnFixUtc.Add_Click($doFixUtc)

$doRevertUtc = {
    if (-not (Test-IsAdmin)) { [void](Request-Elevation -ActionName "RevertUtc"); return }
    try {
        Add-Log "==> 正在还原 Windows 默认本地时间硬件时钟..." "Cyan"
        $out = & (Join-Path $RepoRoot "tools\windows\revert-windows-local-time.ps1") 2>&1 | Out-String
        Add-Log $out.Trim() "Green"
        [System.Windows.Forms.MessageBox]::Show("已恢复 Windows 默认本地时间 RTC。", "完成", "OK", "Information") | Out-Null
    } catch { Add-Log "[ERR] $($_.Exception.Message)" "Red" }
}
$btnRevertUtc.Add_Click($doRevertUtc)

$doDisableFastBoot = {
    if (-not (Test-IsAdmin)) { [void](Request-Elevation -ActionName "DisableFastBoot"); return }
    try {
        New-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name 'HiberbootEnabled' -PropertyType DWord -Value 0 -Force | Out-Null
        Add-Log "  [OK] 已关闭 Windows 快速启动 (HiberbootEnabled=0)" "Green"
        [System.Windows.Forms.MessageBox]::Show("已关闭 Windows 快速启动，双系统切换更稳定。", "完成", "OK", "Information") | Out-Null
    } catch { Add-Log "[ERR] $($_.Exception.Message)" "Red" }
}
$btnDisableFastBoot.Add_Click($doDisableFastBoot)

$btnMountUsbEsp.Add_Click({
    $dn = Parse-SelectedDiskNumber $cbUsbTool
    if ($dn -lt 0) { [System.Windows.Forms.MessageBox]::Show("请先选择有效的 USB 磁盘。", "提示", "OK", "Warning") | Out-Null; return }
    if (-not (Test-IsAdmin)) { [void](Request-Elevation -ActionName "MountUsbEsp" -Usb "$dn"); return }
    try {
        $out = & (Join-Path $RepoRoot "tools\windows\toggle-usb-esp.ps1") -Action mount -DiskNumber $dn -DriveLetter S 2>&1 | Out-String
        Add-Log $out.Trim() "Green"
        Refresh-AllUsb
    } catch { Add-Log "[ERR] $($_.Exception.Message)" "Red" }
})

$btnUnmountUsbEsp.Add_Click({
    $dn = Parse-SelectedDiskNumber $cbUsbTool
    if ($dn -lt 0) { [System.Windows.Forms.MessageBox]::Show("请先选择有效的 USB 磁盘。", "提示", "OK", "Warning") | Out-Null; return }
    if (-not (Test-IsAdmin)) { [void](Request-Elevation -ActionName "UnmountUsbEsp" -Usb "$dn"); return }
    try {
        $out = & (Join-Path $RepoRoot "tools\windows\toggle-usb-esp.ps1") -Action unmount -DiskNumber $dn 2>&1 | Out-String
        Add-Log $out.Trim() "Green"
        Refresh-AllUsb
    } catch { Add-Log "[ERR] $($_.Exception.Message)" "Red" }
})

$btnGrabLogs.Add_Click({
    $dn = Parse-SelectedDiskNumber $cbUsbTool
    if ($dn -lt 0) { [System.Windows.Forms.MessageBox]::Show("请先选择有效的 USB 磁盘。", "提示", "OK", "Warning") | Out-Null; return }
    if (-not (Test-IsAdmin)) { [void](Request-Elevation -ActionName "GrabLogs" -Usb "$dn"); return }
    try {
        $dest = Join-Path ([Environment]::GetFolderPath("Desktop")) ("OC-Logs-" + (Get-Date -Format "yyyyMMdd-HHmmss"))
        $out = & (Join-Path $RepoRoot "tools\windows\grab-oc-logs.ps1") -DiskNumber $dn -OutDir $dest 2>&1 | Out-String
        Add-Log $out.Trim() "Green"
        Start-Process explorer.exe $dest
    } catch { Add-Log "[ERR] $($_.Exception.Message)" "Red" }
})

# ==============================================================================
# Tab 1 核心一键部署引擎
# ==============================================================================
$runDeploy = {
    $mode = if ($rbDesktop.Checked) { "OutputDir" }
            elseif ($rbUsb.Checked) { "UsbDrive" }
            elseif ($rbEsp.Checked) { "EspSafe" }
            else { "HpBootmgfw" }

    $profile    = if ($cbProfile.SelectedIndex -eq 0) { "full" } else { "minimal" }
    $mirrorPref = if ($cbMirror.SelectedIndex -eq 0) { "auto" } else { "direct" }
    $usbDiskNum = Parse-SelectedDiskNumber $cbUsb
    $usbDrive   = Parse-SelectedDriveLetter $cbUsb

    if ($mode -eq "UsbDrive" -and $usbDiskNum -lt 0 -and [string]::IsNullOrEmpty($usbDrive)) {
        [System.Windows.Forms.MessageBox]::Show("请先插入 U 盘并点击「刷新 U 盘」。", "提示", "OK", "Warning") | Out-Null
        return
    }

    if (($mode -in @("EspSafe", "HpBootmgfw", "UsbDrive")) -and (-not (Test-IsAdmin))) {
        [void](Request-Elevation -ActionName "Deploy" -Mode $mode -Prof $profile -Mir $mirrorPref -Usb "$usbDiskNum|$usbDrive" -AddBoot:$chkBootEntry.Checked -KeepSm:(-not $chkSmbios.Checked))
        return
    }

    if ($mode -in @("EspSafe", "HpBootmgfw")) {
        $confirm = [System.Windows.Forms.MessageBox]::Show(
            "即将安全写入本机硬盘 ESP（模式：$mode）。`n`n避坑保护：`n1. 先通过 bcdedit + robocopy 避开 BCD 锁完整备份原 ESP 到桌面`n2. 绝不删除 \EFI\Microsoft，仅更新 OC 与 BOOT`n3. HP 兼容模式自动写入 .contentVisibility 消除选单套娃`n`n确认开始吗？",
            "安全确认", "YesNo", "Information"
        )
        if ($confirm -ne "Yes") { return }
    }

    $btnStart.Enabled = $false
    $txtLog.Clear()
    $pb.Value = 5
    $workDir = Join-Path $env:TEMP ("omen-8f06-wizard-" + (Get-Date -Format "yyyyMMdd-HHmmss"))

    try {
        if (-not (Test-Path $EfiTemplate))  { throw "缺少模板目录：$EfiTemplate" }
        if (-not (Test-Path $ManifestPath)) { throw "缺少驱动清单：$ManifestPath" }

        $stageEfi   = Join-Path $workDir "EFI"
        $kextCache  = Join-Path $workDir "cache"
        New-Item -ItemType Directory -Force -Path $stageEfi, $kextCache | Out-Null

        Add-Log "==> [1/5] 复制 OpenCore 1.0.9 (8F06) 基础模板..." "Cyan"
        Copy-Item (Join-Path $EfiTemplate "*") $stageEfi -Recurse -Force
        $stageKexts = Join-Path $stageEfi "OC\Kexts"
        $stageTools = Join-Path $stageEfi "OC\Tools"
        New-Item -ItemType Directory -Force -Path $stageKexts, $stageTools | Out-Null
        Remove-Item (Join-Path $stageKexts "README.md") -ErrorAction SilentlyContinue
        $pb.Value = 12

        Add-Log "==> [2/5] 拉取 NullMothSafe.efi 急救工具（校验 SHA-256）..." "Cyan"
        $hasSafeTool = $false
        try {
            $safePath = Join-Path $stageTools "NullMothSafe.efi"
            Invoke-SmartDownload $NullMothSafeUrl $safePath $mirrorPref { param($m,$c) Add-Log $m $c }
            $h = (Get-FileHash $safePath -Algorithm SHA256).Hash.ToUpper()
            if ($h -eq $NullMothSafeSha256) {
                $hasSafeTool = $true
                Add-Log "  [OK] NullMothSafe.efi SHA-256 校验通过" "Green"
            } else {
                Remove-Item $safePath -Force -ErrorAction SilentlyContinue
                Add-Log "  [WARN] NullMothSafe.efi 校验不匹配，已跳过" "Orange"
            }
        } catch {
            Add-Log "  [WARN] NullMothSafe.efi 下载跳过：$($_.Exception.Message)" "Orange"
        }

        Add-Log "==> [3/5] 按统一清单拉取最新驱动 (套装：$profile)..." "Cyan"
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
            $pb.Value = [math]::Min(82, 16 + [int](66 * $idx / $total))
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
                $dlUrl = $null; $tagLabel = "pinned"
                # 1. Zero-API web redirect + expanded_assets (avoids 60/hr api.github.com 403 rate limit)
                try {
                    $req = [System.Net.HttpWebRequest]::Create("https://github.com/$($src.repo)/releases/latest")
                    $req.AllowAutoRedirect = $true; $req.Timeout = 15000; $req.UserAgent = "OMEN-8F06-WinWizard/2.1"
                    $resp = $req.GetResponse(); $finalUrl = $resp.ResponseUri.AbsoluteUri; $resp.Close()
                    if ($finalUrl -match "/releases/tag/([^/?#]+)") {
                        $tagLabel = $Matches[1]
                        $html = (Invoke-WebRequest -Uri "https://github.com/$($src.repo)/releases/expanded_assets/$tagLabel" -UseBasicParsing -TimeoutSec 15).Content
                        $ms = [regex]::Matches($html, 'href="(/' + [regex]::Escape($src.repo) + '/releases/download/[^"]+\.zip)"')
                        $urls = @($ms | ForEach-Object { "https://github.com" + $_.Groups[1].Value } | Select-Object -Unique)
                        $dlUrl = ($urls | Where-Object { $_ -match "RELEASE" -and $_ -notmatch "DEBUG" } | Select-Object -First 1)
                        if (-not $dlUrl) { $dlUrl = ($urls | Where-Object { $_ -notmatch "DEBUG" } | Select-Object -First 1) }
                        if (-not $dlUrl) { $dlUrl = ($urls | Select-Object -First 1) }
                    }
                } catch {}
                # 2. Fallback to verified pinned URL in tools/kexts.json (never hits API rate limit)
                if (-not $dlUrl -and $src.PSObject.Properties.Name -contains "fallback_url" -and $src.fallback_url) {
                    $dlUrl = $src.fallback_url; $tagLabel = "pinned"
                }
                if (-not $dlUrl) {
                    $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$($src.repo)/releases/latest" -Headers (Get-GitHubHeaders)
                    $zips = @($rel.assets | Where-Object { $_.name -like "*.zip" })
                    $asset = ($zips | Where-Object { $_.name -match "RELEASE" -and $_.name -notmatch "DEBUG" } | Select-Object -First 1)
                    if (-not $asset) { $asset = ($zips | Select-Object -First 1) }
                    $dlUrl = $asset.browser_download_url; $tagLabel = $rel.tag_name
                }
                Invoke-SmartDownload $dlUrl $zipFile $mirrorPref { param($m,$c) Add-Log $m $c }
                Expand-Archive -Path $zipFile -DestinationPath $extractDir -Force
                Copy-KextsFromDir $extractDir $wanted $stageKexts
                Add-Log "  [OK] $($src.label) [$tagLabel] -> $($wanted -join ', ')" "Green"
            } elseif ($stype -eq "direct_url") {
                Invoke-SmartDownload $src.url $zipFile $mirrorPref { param($m,$c) Add-Log $m $c }
                Expand-Archive -Path $zipFile -DestinationPath $extractDir -Force
                Copy-KextsFromDir $extractDir $wanted $stageKexts
                Add-Log "  [OK] $($src.label) [官方直链] -> $($wanted -join ', ')" "Green"
            } elseif ($stype -eq "github_repo_zip") {
                $ref = if ($src.ref) { $src.ref } else { "main" }
                Invoke-SmartDownload "https://github.com/$($src.repo)/archive/refs/heads/$ref.zip" $zipFile $mirrorPref { param($m,$c) Add-Log $m $c }
                Expand-Archive -Path $zipFile -DestinationPath $extractDir -Force
                Copy-KextsFromDir $extractDir $wanted $stageKexts
                Add-Log "  [OK] $($src.label) [$($src.repo)@$ref] -> $($wanted -join ', ')" "Green"
            }
        }

        Add-Log "==> [4/5] 生成独立随机 SMBIOS 与更新 config.plist..." "Cyan"
        $pb.Value = 88
        $smbios = if ($chkSmbios.Checked) { New-RandomSMBIOS } else { $null }
        if ($smbios) { Add-Log "  [OK] 序列号：$($smbios.Serial) | ROM：$($smbios.RomHex)" "Green" }
        Update-ConfigPlist (Join-Path $stageEfi "OC\config.plist") $smbios ($mode -eq "HpBootmgfw") ($profile -eq "minimal") $hasSafeTool

        Add-Log "==> [5/5] 写入目标位置 ($mode)..." "Cyan"
        $pb.Value = 94
        $resultHint = ""

        if ($mode -eq "OutputDir") {
            $outRoot = Join-Path ([Environment]::GetFolderPath("Desktop")) "OMEN-8F06-EFI"
            $outEfi  = Join-Path $outRoot "EFI"
            if (Test-Path $outEfi) { Remove-Item $outEfi -Recurse -Force }
            New-Item -ItemType Directory -Force -Path $outRoot | Out-Null
            Copy-Item $stageEfi $outEfi -Recurse -Force
            if (Test-Path $RecoveryKit) {
                $rkDst = Join-Path $outRoot "RecoveryKit"
                if (Test-Path $rkDst) { Remove-Item $rkDst -Recurse -Force }
                Copy-Item $RecoveryKit $rkDst -Recurse -Force
                Add-Log "  [OK] 已附带 RecoveryKit（联网 / 黑屏设置向导急救包）" "Green"
            }
            Add-Log "  [OK] 完整产物位于桌面：$outRoot" "Green"
            $resultHint = "已生成至桌面：$outRoot`n`n内含：`n- EFI\ （拷入安装 U 盘的 EFI 分区）`n- RecoveryKit\ （拷入 U 盘可见数据分区，用于 Recovery 联网与绕过黑屏设置向导！）`n`n提示：别忘切到「工具箱」标签页一键修复双系统 8 小时时间差！"
            Start-Process explorer.exe $outRoot
        }
        elseif ($mode -eq "UsbDrive") {
            # 若选了 USB 磁盘且分区 1 为隐藏 ESP，使用两步法安全挂载写入再还原！
            $mountedEspByUs = $false
            $targetEfiDrive = $usbDrive
            $visibleDataDrive = ""
            if ($usbDiskNum -ge 0) {
                $parts = @(Get-Partition -DiskNumber $usbDiskNum | Sort-Object PartitionNumber)
                $p1 = $parts | Select-Object -First 1
                $vis = $parts | Where-Object { $_.PartitionNumber -gt 1 -and $_.DriveLetter } | Select-Object -First 1
                if ($vis) { $visibleDataDrive = "$($vis.DriveLetter):" }
                if ($p1 -and ($p1.GptType -ieq '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}')) {
                    Add-Log "  [OK] 检测到隐藏 GPT ESP，采用两步法安全挂载（避开 Win11 VDS 报错）..." "Cyan"
                    $out = & (Join-Path $RepoRoot "tools\windows\toggle-usb-esp.ps1") -Action mount -DiskNumber $usbDiskNum -DriveLetter S 2>&1 | Out-String
                    Add-Log "  $($out.Trim())" "Green"
                    $p1Now = Get-Partition -DiskNumber $usbDiskNum -PartitionNumber 1
                    $targetEfiDrive = "$($p1Now.DriveLetter):"
                    $mountedEspByUs = $true
                } elseif ($p1 -and $p1.DriveLetter) {
                    $targetEfiDrive = "$($p1.DriveLetter):"
                    if (-not $visibleDataDrive) { $visibleDataDrive = $targetEfiDrive }
                }
            }
            try {
                if ([string]::IsNullOrEmpty($targetEfiDrive)) { throw "未能获取 U 盘有效盘符" }
                $outEfi = "$targetEfiDrive\EFI"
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
                Add-Log "  [OK] 已写入 EFI 到 $outEfi" "Green"

                if ((Test-Path $RecoveryKit) -and $visibleDataDrive) {
                    $rkDst = "$visibleDataDrive\RecoveryKit"
                    if (Test-Path $rkDst) { Remove-Item $rkDst -Recurse -Force }
                    Copy-Item $RecoveryKit $rkDst -Recurse -Force
                    Add-Log "  [OK] 已同步写入 RecoveryKit 至可见分区 $rkDst（Recovery 可直接挂载使用！）" "Green"
                }
            } finally {
                if ($mountedEspByUs) {
                    $out = & (Join-Path $RepoRoot "tools\windows\toggle-usb-esp.ps1") -Action unmount -DiskNumber $usbDiskNum 2>&1 | Out-String
                    Add-Log "  $($out.Trim())" "Green"
                }
            }
            $resultHint = "EFI 与 RecoveryKit 已安全写入 U 盘！`n重启按 F9 选择该 U 盘即可启动 OpenCore 安装 macOS 26.7.3。"
        }
        else {
            $free = (68..90 | ForEach-Object { [char]$_ } | Where-Object { -not (Test-Path ($_ + ":\")) } | Select-Object -First 1)
            if (-not $free) { throw "无空闲盘符可挂载 ESP" }
            $esp = "$free`:"
            & mountvol $esp /S | Out-Null
            try {
                if (-not (Test-Path "$esp\EFI")) { throw "挂载 ESP 后未发现 $esp\EFI" }
                $bk = Join-Path ([Environment]::GetFolderPath("Desktop")) ("ESP-EFI-backup-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".zip")
                Backup-InternalEspSafely $esp $bk { param($m,$c) Add-Log $m $c }
                Add-Log "  [OK] 已完整备份原 ESP（含 BCD.bak）到桌面：$bk" "Green"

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
                        # 避坑 8：写入无 BOM 纯文本 Disabled，彻底消除 OpenCore 选单套娃重复项！
                        Write-AsciiNoBom (Join-Path $ms ".contentVisibility") "Disabled"
                        Write-AsciiNoBom "$esp\EFI\BOOT\.contentVisibility" "Disabled"
                        Add-Log "  [OK] 已应用 HP 8F06 bootmgfw 占位并写入 .contentVisibility 消除套娃" "Green"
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
                        Add-Log "  [OK] 已注册 UEFI 启动项 OpenCore ($guid) 并置顶" "Green"
                    }
                }
            } finally {
                & mountvol $esp /D | Out-Null
            }
            $resultHint = "本机 ESP 已安全部署完成（原 ESP + BCD.bak 已备份至桌面）！`nWindows 双系统引导完整保留。重启即可进入 OpenCore 菜单。"
        }

        $pb.Value = 100
        $lblStatus.Text = "全部完成！"
        Add-Log "`n🎉 全部防踩坑部署步骤已完成！" "Green"
        [System.Windows.Forms.MessageBox]::Show($resultHint, "部署成功", "OK", "Information") | Out-Null
    } catch {
        Add-Log "`n[错误] $($_.Exception.Message)" "Red"
        $lblStatus.Text = "执行失败，请查看日志。"
        [System.Windows.Forms.MessageBox]::Show("执行失败：`n$($_.Exception.Message)", "错误", "OK", "Error") | Out-Null
    } finally {
        Remove-Item $workDir -Recurse -Force -ErrorAction SilentlyContinue
        $btnStart.Enabled = $true
    }
}

$btnStart.Add_Click($runDeploy)

# UAC 自动提权接力路由
if ($Elevated -and $AutoAction) {
    $form.Add_Shown({
        switch ($AutoAction) {
            "Deploy" {
                $rbDesktop.Checked = ($AutoMode -eq "OutputDir")
                $rbUsb.Checked     = ($AutoMode -eq "UsbDrive")
                $rbEsp.Checked     = ($AutoMode -eq "EspSafe")
                $rbHp.Checked      = ($AutoMode -eq "HpBootmgfw")
                $cbProfile.SelectedIndex = if ($AutoProfile -eq "minimal") { 1 } else { 0 }
                $cbMirror.SelectedIndex  = if ($AutoMirror -eq "direct") { 1 } else { 0 }
                $chkBootEntry.Checked = [bool]$AutoAddBoot
                $chkSmbios.Checked    = -not [bool]$AutoKeepSmbios
                & $runDeploy
            }
            "FixUtc"          { $tabs.SelectedTab = $tabToolbox; & $doFixUtc }
            "RevertUtc"       { $tabs.SelectedTab = $tabToolbox; & $doRevertUtc }
            "DisableFastBoot" { $tabs.SelectedTab = $tabToolbox; & $doDisableFastBoot }
            "MountUsbEsp"     { $tabs.SelectedTab = $tabToolbox; $btnMountUsbEsp.PerformClick() }
            "UnmountUsbEsp"   { $tabs.SelectedTab = $tabToolbox; $btnUnmountUsbEsp.PerformClick() }
            "GrabLogs"        { $tabs.SelectedTab = $tabToolbox; $btnGrabLogs.PerformClick() }
        }
    })
}

[void]$form.ShowDialog()
