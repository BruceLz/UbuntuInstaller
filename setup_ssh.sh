#!/usr/bin/env bash
# 安装并启动 SSH 服务，UFW 开启时放行 SSH
source "$(dirname "${BASH_SOURCE[0]}")/setup_common.sh" || exit 1

echo "==> 安装 SSH 服务"
apt_install openssh-server
sudo systemctl enable --now ssh
if command -v ufw >/dev/null 2>&1 && [[ "$(sudo env LC_ALL=C ufw status)" == *"Status: active"* ]]; then
  sudo ufw allow ssh
fi
echo "SSH 服务已启动！"
