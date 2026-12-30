#!/usr/bin/env bash
# 安装 NVIDIA 驱动
source "$(dirname "${BASH_SOURCE[0]}")/setup_common.sh" || exit 1

DRIVER_PKG="${DRIVER_PKG-nvidia-driver-620-open}" # 传 DRIVER_PKG="" 自动选推荐驱动；多机建议固定包名

echo "==> 安装 NVIDIA 驱动"
check_secure_boot
if [[ -n "$DRIVER_PKG" ]]; then
  echo "安装指定驱动: $DRIVER_PKG"
  apt_install "$DRIVER_PKG"
else
  ensure_pkgs ubuntu-drivers-common
  apt_update
  echo "可用驱动列表："
  ubuntu-drivers list || true
  sudo ubuntu-drivers install
fi
dpkg -l | grep -E '^ii\s+nvidia-driver-' || true
echo "驱动安装完成，重启后用 nvidia-smi 验证。"
