#!/usr/bin/env bash
# 在 WSL2(Ubuntu) 内安装云编译产物并进入 monitor 模式
set -euo pipefail

ART="${1:-/mnt/c/Users/${USER}/Downloads/wsl2-arm64-r8188eu}"
KV="$(uname -r)"

echo "[*] running kernel: $KV"

echo "[*] 安装内核模块"
sudo tar -C /lib/modules -xzf "$ART/modules.tar.gz"
sudo depmod -a "$KV"

echo "[*] 安装固件"
sudo mkdir -p /lib/firmware/rtlwifi
sudo cp "$ART/rtl8188eufw.bin" /lib/firmware/rtlwifi/

echo "[*] 载入 USB/IP 与无线栈"
sudo modprobe usbip-core || true
sudo modprobe vhci-hcd   || true
sudo modprobe cfg80211   || true
sudo modprobe mac80211   || true

echo "[*] 载入 8188eu"
sudo insmod "$ART/8188eu.ko" 2>/dev/null || sudo modprobe 8188eu

echo "[*] 网络接口："
ip -br link | grep -Ei 'wlan|8188' || true

WIF="${WIF:-$(iw dev | awk '/Interface/{print $2; exit}')}"
if [ -z "${WIF:-}" ]; then
  echo "!! 没看到无线接口。检查: dmesg | tail -50 ; lsusb 是否出现 0bda:8179"
  exit 1
fi
echo "[*] 无线接口 = $WIF"

echo "[*] 切 monitor 模式"
sudo ip link set "$WIF" down
sudo iw dev "$WIF" set type monitor
sudo ip link set "$WIF" up
iw dev "$WIF" info

echo "[*] 注入测试（需要目标 AP 的 BSSID/信道）"
echo "    sudo airmon-ng start $WIF"
echo "    sudo airodump-ng $WIF"
echo "    sudo aireplay-ng --test $WIF"

