#!/usr/bin/env bash
# 将内核和 NVIDIA 驱动排除出自动升级，仍可手动升级
# 恢复自动升级: NO_AUTO_UPGRADE=0 bash setup_no_auto_upgrade.sh
source "$(dirname "${BASH_SOURCE[0]}")/setup_common.sh" || exit 1

NO_AUTO_UPGRADE="${NO_AUTO_UPGRADE:-${HOLD_KERNEL:-1}}"
UPGRADE_CONF=/etc/apt/apt.conf.d/52no-auto-upgrade-gpu

if [[ "$NO_AUTO_UPGRADE" != "1" ]]; then
  sudo rm -f "$UPGRADE_CONF"
  echo "已恢复内核和 NVIDIA 驱动的自动升级。"
  exit 0
fi

echo "==> 将内核和 NVIDIA 驱动排除出自动升级（仍可手动升级）"
sudo tee "$UPGRADE_CONF" >/dev/null <<'UPGRADE_EOF'
// 由 setup_no_auto_upgrade.sh 生成：内核和 NVIDIA 驱动不参与自动升级，删除本文件即可恢复
Unattended-Upgrade::Package-Blacklist {
    // 内核
    "linux-image-";
    "linux-headers-";
    "linux-modules-";
    "linux-main-modules-";
    "linux-objects-";
    "linux-signatures-";
    "linux-generic";
    "linux-hwe-";
    "linux-oem-";
    "linux-lowlatency";
    "linux-virtual";
    // NVIDIA 驱动
    "nvidia-";
    "libnvidia-";
    "xserver-xorg-video-nvidia-";
    "linux-nvidia";
};
UPGRADE_EOF

# 解除旧版脚本加的 apt-mark hold，否则无法手动升级内核
for pkg in $(apt-mark showhold); do
  case "$pkg" in
    linux-generic|linux-image-generic|linux-headers-generic|"linux-generic-hwe-$UBUNTU_VER"|"linux-image-generic-hwe-$UBUNTU_VER"|"linux-headers-generic-hwe-$UBUNTU_VER")
      sudo apt-mark unhold "$pkg" ;;
  esac
done
echo "配置已写入 $UPGRADE_CONF"
