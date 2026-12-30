#!/usr/bin/env bash
# 安装 Miniforge3 到 ~/miniforge3
source "$(dirname "${BASH_SOURCE[0]}")/setup_common.sh" || exit 1

USE_CN_MIRROR="${USE_CN_MIRROR:-1}" # 1=需要在线下载时使用清华镜像

echo "==> 安装 Miniforge3 (Conda)"
if [[ -d "$HOME/miniforge3" ]]; then
  echo "检测到 $HOME/miniforge3 已存在，跳过安装。"
  exit 0
fi

MINIFORGE_SH="$SCRIPT_DIR/Miniforge3-Linux-x86_64.sh"
if [[ -f "$MINIFORGE_SH" ]]; then
  echo "使用本地安装包: $MINIFORGE_SH"
else
  echo "未在脚本目录找到 Miniforge3-Linux-x86_64.sh，尝试在线下载..."
  ensure_pkgs curl ca-certificates
  MINIFORGE_SH="/tmp/Miniforge3-Linux-x86_64.sh"
  if [[ "$USE_CN_MIRROR" == "1" ]]; then
    curl -fsSL -o "$MINIFORGE_SH" "https://mirrors.tuna.tsinghua.edu.cn/github-release/conda-forge/miniforge/LatestRelease/Miniforge3-Linux-x86_64.sh"
  else
    curl -fsSL -o "$MINIFORGE_SH" "https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-Linux-x86_64.sh"
  fi
fi
bash "$MINIFORGE_SH" -b -p "$HOME/miniforge3"
"$HOME/miniforge3/bin/conda" init bash
echo "Miniforge3 安装完成！"
