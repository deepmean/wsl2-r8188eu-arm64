<#
  deploy.ps1 — 在 Windows(ARM64) 侧把 RTL8188EUS 通过 USB/IP 直通进 WSL2
  用法：
    .\deploy.ps1 -KernelImage C:\Users\ubs\wsl-kernel\Image
#>
[CmdletBinding()]
param(
  [string]$KernelImage = "",
  [string]$VidPid      = "0BDA:8179"
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'

function Assert-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $p  = New-Object Security.Principal.WindowsPrincipal $id
  if (-not $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "需要管理员权限运行：Start-Process pwsh -Verb RunAs"
  }
}
Assert-Admin

# ---------- 1. 装 usbipd-win（有 arm64 包） ----------
if (-not (Get-Command usbipd -ErrorAction SilentlyContinue)) {
  $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'x64' }
  $url  = "https://github.com/dorssel/usbipd-win/releases/download/v5.3.0/usbipd-win_5.3.0_$arch.msi"
  $msi  = Join-Path $env:TEMP "usbipd-win_$arch.msi"
  Write-Host "[*] 下载 $url"
  Invoke-WebRequest -Uri $url -OutFile $msi -UseBasicParsing
  Write-Host "[*] 安装 usbipd-win ($arch)"
  Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /qn /norestart" -Wait
  $env:Path += ";C:\Program Files\usbipd-win"
}
usbipd --version

# ---------- 2. 自定义 kernel 写进 .wslconfig ----------
if ($KernelImage) {
  if (-not (Test-Path $KernelImage)) { throw "找不到内核文件: $KernelImage" }
  $wslCfg = Join-Path $env:USERPROFILE ".wslconfig"
  $esc    = $KernelImage -replace '\\','\\'
  $block  = @"
[wsl2]
kernel=$esc
"@
  if (Test-Path $wslCfg) {
    $cur = Get-Content $wslCfg -Raw
    if ($cur -match '(?m)^\[wsl2\]') {
      $cur = $cur -replace '(?m)^\[wsl2\]\r?\n', "[wsl2]`nkernel=$esc`n"
      $cur = $cur -replace '(?m)^kernel=.*\r?\n(?=([\s\S]*?^kernel=))', ''
      Set-Content $wslCfg $cur -Encoding ASCII
    } else {
      Add-Content $wslCfg "`n$block" -Encoding ASCII
    }
  } else {
    Set-Content $wslCfg $block -Encoding ASCII
  }
  Write-Host "[*] .wslconfig 已指向 $KernelImage"
  wsl --shutdown
}

# ---------- 3. 绑定并附加设备 ----------
Write-Host "[*] 当前 USB 设备："
$list = usbipd list
$list

$busid = ($list | Select-String -Pattern ([regex]::Escape($VidPid)) |
          ForEach-Object { ($_ -split '\s+')[0] }) | Select-Object -First 1
if (-not $busid) { throw "没找到 $VidPid，确认网卡插好（设备管理器应有 802.11n NIC）" }

Write-Host "[*] bind busid=$busid"
usbipd bind --busid $busid --force

Write-Host "[*] attach 到 WSL"
usbipd attach --wsl --busid $busid

Write-Host ""
Write-Host "完成。进 WSL 执行："
Write-Host "  bash wsl/install.sh"
Write-Host "  iw dev          # 应出现 wlan0/wlan1"

