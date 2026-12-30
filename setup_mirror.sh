#!/usr/bin/env bash
# 将 apt 软件源切换为清华镜像
source "$(dirname "${BASH_SOURCE[0]}")/setup_common.sh" || exit 1

echo "==> 配置 apt 软件源（清华镜像）"
APT_SRC=""
if [[ -f /etc/apt/sources.list.d/ubuntu.sources ]]; then
  APT_SRC=/etc/apt/sources.list.d/ubuntu.sources
elif [[ -f /etc/apt/sources.list ]]; then
  APT_SRC=/etc/apt/sources.list
else
  echo "未找到 apt 软件源配置文件。"
  exit 1
fi

if [[ ! -f "$APT_SRC.bak" ]]; then sudo cp "$APT_SRC" "$APT_SRC.bak"; fi
sudo sed -i -E 's#https?://([a-z]{2}\.)?(archive|security)\.ubuntu\.com/ubuntu#http://mirrors.tuna.tsinghua.edu.cn/ubuntu#g' "$APT_SRC"
apt_update force
echo "apt 软件源配置完成，原配置备份在 $APT_SRC.bak"
