﻿<#
.SYNOPSIS
    [DEPRECATED / 已弃用] 旧版 Windows EFI 构建脚本

.DESCRIPTION
    本脚本自 v2.0.0 起已正式弃用（不再维护，且旧版存在清空整个 ESP 分区的风险）。
    请改用全新图形化双击懒人向导：
      installer\windows\安装与制作EFI（双击运行）.bat
#>
Write-Warning "=================================================================="
Write-Warning " [已弃用 / DEPRECATED] tools\windows\get-efi.ps1 已停止维护！"
Write-Warning " 请直接双击运行全新图形化懒人向导："
Write-Warning "   installer\windows\安装与制作EFI（双击运行）.bat"
Write-Warning " 详细说明见 installer\README.md"
Write-Warning "=================================================================="
exit 1
