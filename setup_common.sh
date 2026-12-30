# 公共函数，由各个 setup_*.sh 引用，无需单独执行
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_NAME="$(basename "$0")"
UBUNTU_VER="$(. /etc/os-release && echo "${VERSION_ID:-}")"
LOG_FILE="${LOG_FILE:-$HOME/setup_all.log}"
export DEBIAN_FRONTEND=noninteractive

# 输出同时写入终端和日志；由 setup_all.sh 调用时沿用它的日志
if [[ -z "${SETUP_RUN_DIR:-}" ]]; then
  mkdir -p "$(dirname "$LOG_FILE")"
  : >> "$LOG_FILE"
  SETUP_RUN_DIR="$(mktemp -d)"
  export SETUP_RUN_DIR
  exec 3>&1 4>&2
  exec > >(tee -a "$LOG_FILE" 3>&- 4>&-) 2>&1
  TEE_PID=$!
  on_exit() {
    local rc=$?
    echo "===== $(date '+%F %T') $SCRIPT_NAME 结束，退出码 $rc ====="
    rm -rf "$SETUP_RUN_DIR"
    exec 1>&3 2>&4 3>&- 4>&-
    wait "$TEE_PID" 2>/dev/null || true
  }
  trap on_exit EXIT
  echo "===== $(date '+%F %T') $SCRIPT_NAME 开始（Ubuntu $UBUNTU_VER，日志: $LOG_FILE）====="
fi

# 同一次运行内只刷新一次软件源；传 force 强制刷新
apt_update() {
  if [[ "${1:-}" == "force" || ! -f "$SETUP_RUN_DIR/apt_updated" ]]; then
    sudo apt-get update
    touch "$SETUP_RUN_DIR/apt_updated"
  fi
}

apt_install() {
  apt_update
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"
}

# 单独执行某个脚本时，补装它依赖的软件包
ensure_pkgs() {
  local pkg missing=()
  for pkg in "$@"; do
    if [[ "$(dpkg-query -W -f='${db:Status-Status}' "$pkg" 2>/dev/null || true)" != "installed" ]]; then
      missing+=("$pkg")
    fi
  done
  if [[ ${#missing[@]} -gt 0 ]]; then apt_install "${missing[@]}"; fi
}

check_secure_boot() {
  if command -v mokutil >/dev/null 2>&1 && [[ "$(mokutil --sb-state 2>/dev/null || true)" == *[Ee]nabled* ]]; then
    echo "警告: Secure Boot 当前是开启状态，请先重启进 BIOS 关闭它，再运行本脚本！"
    exit 1
  fi
}
