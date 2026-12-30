#!/usr/bin/env bash
# 主入口：按顺序执行各个 setup_*.sh。每个子脚本也可以单独执行。
source "$(dirname "${BASH_SOURCE[0]}")/setup_common.sh" || exit 1

# ===== 按需修改（1=执行，0=跳过）=====
USE_CN_MIRROR="${USE_CN_MIRROR:-1}"         # setup_mirror.sh：切换清华 apt 源
NO_AUTO_UPGRADE="${NO_AUTO_UPGRADE:-${HOLD_KERNEL:-1}}" # setup_no_auto_upgrade.sh：内核和驱动不参与自动升级
INSTALL_MINIFORGE="${INSTALL_MINIFORGE:-1}" # setup_miniforge.sh
INSTALL_DOCKER="${INSTALL_DOCKER:-0}"       # setup_docker.sh
INSTALL_CUDA="${INSTALL_CUDA:-1}"           # setup_cuda.sh
SET_HOSTNAME="${SET_HOSTNAME:-1}"           # setup_hostname.sh
# 其他参数：DRIVER_PKG、CUDA_PKG、LOG_FILE，见 readme.md
# ======================================
export USE_CN_MIRROR NO_AUTO_UPGRADE

STEPS=()
add_step() { # add_step <开关> <名称>
  if [[ "$1" == "1" ]]; then STEPS+=("$2"); else echo "跳过 setup_$2.sh"; fi
}

HAS_KEYS=0
if [[ -s "$SCRIPT_DIR/authorized_keys" ]]; then HAS_KEYS=1; fi
# 关闭防自动升级时，若之前配置过，仍执行一次以恢复
RUN_UPGRADE="$NO_AUTO_UPGRADE"
if [[ -f /etc/apt/apt.conf.d/52no-auto-upgrade-gpu ]]; then RUN_UPGRADE=1; fi

add_step "$USE_CN_MIRROR" mirror
add_step 1 tools
add_step 1 ssh
add_step "$HAS_KEYS" ssh_key
add_step 1 driver
add_step "$RUN_UPGRADE" no_auto_upgrade
add_step "$INSTALL_MINIFORGE" miniforge
add_step "$INSTALL_DOCKER" docker
add_step "$INSTALL_CUDA" cuda
add_step "$SET_HOSTNAME" hostname

# 改动系统前先做检查
for step in "${STEPS[@]}"; do
  if [[ ! -f "$SCRIPT_DIR/setup_$step.sh" ]]; then
    echo "错误: 缺少 setup_$step.sh，请把整个目录一起拷贝。"
    exit 1
  fi
done
check_secure_boot
if [[ "$HAS_KEYS" == "1" ]]; then bash "$SCRIPT_DIR/setup_ssh_key.sh" --check; fi

i=0
for step in "${STEPS[@]}"; do
  i=$((i + 1))
  echo
  echo "===== [$i/${#STEPS[@]}] setup_$step.sh ====="
  bash "$SCRIPT_DIR/setup_$step.sh"
done

# 把验收脚本留在本机，拔掉 U 盘后也能运行
if [[ -f "$SCRIPT_DIR/check_all.sh" && ! "$SCRIPT_DIR/check_all.sh" -ef "$HOME/check_all.sh" ]]; then
  cp "$SCRIPT_DIR/check_all.sh" "$HOME/check_all.sh"
fi

echo
echo "==> 初始化完成！"
echo "安装日志: $LOG_FILE"
if [[ -f "$HOME/check_all.sh" ]]; then echo "重启后验收: bash ~/check_all.sh"; fi
echo "请执行: sudo reboot"
