#!/usr/bin/env bash
# 安装 CUDA Toolkit（不修改显卡驱动）
source "$(dirname "${BASH_SOURCE[0]}")/setup_common.sh" || exit 1

CUDA_PKG_GIVEN="${CUDA_PKG:-}"
CUDA_PKG="${CUDA_PKG:-cuda-toolkit-12-8}"
KEYRING_DEB="/tmp/cuda-keyring_1.1-1_all.deb"
LOCAL_KEYRING="$SCRIPT_DIR/cuda-keyring_1.1-1_all.deb"

# 按当前 Ubuntu 版本选择 CUDA 仓库，如 24.04 -> ubuntu2404
CUDA_DIST="ubuntu${UBUNTU_VER//./}"
CUDA_LIST_NAME="cuda-${CUDA_DIST}-x86_64.list"
CUDA_LIST="/etc/apt/sources.list.d/$CUDA_LIST_NAME"

echo "==> [CUDA 1/4] 配置 NVIDIA CUDA 仓库（$CUDA_DIST）"
if [[ ! -f "$CUDA_LIST" ]]; then
  # 本地 keyring 只在与当前 Ubuntu 版本匹配时使用
  if [[ -f "$LOCAL_KEYRING" && "$(dpkg-deb -c "$LOCAL_KEYRING")" == *"/$CUDA_LIST_NAME"* ]]; then
    sudo dpkg -i "$LOCAL_KEYRING"
  else
    ensure_pkgs wget ca-certificates
    if ! wget -O "$KEYRING_DEB" \
      "https://developer.download.nvidia.com/compute/cuda/repos/$CUDA_DIST/x86_64/cuda-keyring_1.1-1_all.deb"; then
      echo "无法获取 $CUDA_DIST 的 CUDA 仓库配置，请检查网络，或确认 NVIDIA 是否支持 Ubuntu $UBUNTU_VER。"
      exit 1
    fi
    sudo dpkg -i "$KEYRING_DEB"
  fi
fi

sudo sed -i "s/developer.download.nvidia.com/developer.download.nvidia.cn/g" "$CUDA_LIST"
apt_update force

echo "==> [CUDA 2/4] 检查并安装 $CUDA_PKG（不修改显卡驱动）"
if ! apt-cache show "$CUDA_PKG" >/dev/null 2>&1; then
  AVAILABLE="$(apt-cache search '^cuda-toolkit-[0-9]+-[0-9]+$' | awk '{print $1}' | sort -uV)"
  # 未指定版本且当前系统没有默认版本时（如 26.04），改用比默认版本更新的最低可用版本
  FALLBACK=""
  if [[ -z "$CUDA_PKG_GIVEN" && -n "$AVAILABLE" ]]; then
    FALLBACK="$(printf '%s\n%s\n' "$CUDA_PKG" "$AVAILABLE" | sort -uV | awk -v d="$CUDA_PKG" 'f{print; exit} $0==d{f=1}')"
  fi
  if [[ -n "$FALLBACK" ]]; then
    echo "Ubuntu $UBUNTU_VER 没有 $CUDA_PKG，改用 $FALLBACK（可用 CUDA_PKG 指定其他版本）"
    CUDA_PKG="$FALLBACK"
  else
    echo "找不到包: $CUDA_PKG，当前可用版本："
    echo "$AVAILABLE"
    exit 1
  fi
fi
apt_install "$CUDA_PKG"

echo "==> [CUDA 3/4] 配置 CUDA_HOME 与 PATH"
sudo tee /etc/profile.d/cuda.sh >/dev/null <<'CUDA_ENV'
export CUDA_HOME=/usr/local/cuda
export PATH=/usr/local/cuda/bin:$PATH
CUDA_ENV

grep -q 'CUDA_HOME=/usr/local/cuda' "$HOME/.bashrc" || cat >> "$HOME/.bashrc" <<'CUDA_ENV'

export CUDA_HOME=/usr/local/cuda
export PATH=/usr/local/cuda/bin:$PATH
CUDA_ENV

echo "==> [CUDA 4/4] 验证 nvcc"
/usr/local/cuda/bin/nvcc -V
echo "提示：重开终端或执行 source /etc/profile.d/cuda.sh 后即可直接使用 nvcc -V"
