#!/usr/bin/env bash
# 安装基础工具
source "$(dirname "${BASH_SOURCE[0]}")/setup_common.sh" || exit 1

echo "==> 安装基础工具"
apt_install \
  curl wget git vim tmux htop nvtop rsync \
  build-essential pkg-config pciutils ca-certificates gnupg \
  ubuntu-drivers-common
echo "基础工具安装完成！"
