#!/usr/bin/env bash
# 重启后验收。安装时跳过的项目，验收时传同样的变量即可跳过，例如：
#   INSTALL_CUDA=0 bash ~/check_all.sh
#   CONDA_ENV=myenv bash ~/check_all.sh
set -u

CONDA_ENV="${CONDA_ENV:-train}"
TARGET_USER="${SUDO_USER:-${USER:-$(id -un)}}"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
TARGET_HOME="${TARGET_HOME:-$HOME}"

PASS=0; WARN=0; FAIL=0
pass() { echo "[PASS] $*"; PASS=$((PASS + 1)); }
warn() { echo "[WARN] $*"; WARN=$((WARN + 1)); }
fail() { echo "[FAIL] $*"; FAIL=$((FAIL + 1)); }
skip() { echo "[SKIP] $*"; }

HOST="$(hostname)"
IP="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}')"
if [[ -z "$IP" ]]; then IP="$(hostname -I | awk '{print $1}')"; fi
echo "===== 验收: $TARGET_USER@$HOST ($IP) 内核 $(uname -r) ====="

# 显卡驱动
if gpus="$(nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader 2>&1)" && [[ -n "$gpus" ]]; then
  while IFS= read -r gpu; do pass "显卡驱动: $gpu"; done <<< "$gpus"
else
  fail "nvidia-smi 不可用（确认已重启）: ${gpus%%$'\n'*}"
fi

# CUDA
if [[ "${INSTALL_CUDA:-1}" != "1" ]]; then
  skip "CUDA（INSTALL_CUDA=${INSTALL_CUDA}）"
elif [[ -x /usr/local/cuda/bin/nvcc ]] && cuda_ver="$(/usr/local/cuda/bin/nvcc -V 2>/dev/null | sed -n 's/.*release \([0-9.]*\).*/\1/p')" && [[ -n "$cuda_ver" ]]; then
  if command -v nvcc >/dev/null 2>&1 || grep -qs 'CUDA_HOME=/usr/local/cuda' /etc/profile.d/cuda.sh; then
    pass "CUDA Toolkit $cuda_ver"
  else
    warn "CUDA Toolkit $cuda_ver 已安装，但未配置 PATH"
  fi
else
  fail "未找到可用的 nvcc（安装时跳过 CUDA 请加 INSTALL_CUDA=0）"
fi

# 内核和驱动防自动升级
no_auto="${NO_AUTO_UPGRADE:-${HOLD_KERNEL:-1}}"
if [[ "$no_auto" != "1" ]]; then
  skip "防自动升级（NO_AUTO_UPGRADE=$no_auto）"
else
  excluded="$(apt-config dump 2>/dev/null | grep '^Unattended-Upgrade::Package-Blacklist::')"
  if [[ "$excluded" == *'"linux-image-"'* && "$excluded" == *'"libnvidia-"'* ]]; then
    pass "内核和 NVIDIA 驱动已排除出自动升级"
  elif [[ -n "$(apt-mark showhold 2>/dev/null | grep -E '^linux-(generic|image-generic|headers-generic)')" ]]; then
    warn "仅有旧版的内核锁定，驱动仍可能自动升级（bash setup_no_auto_upgrade.sh 可更新）"
  else
    warn "内核和 NVIDIA 驱动未排除出自动升级（安装时跳过请加 NO_AUTO_UPGRADE=0）"
  fi
fi

# SSH（24.04 起可能只由 ssh.socket 监听）
if systemctl is-active --quiet ssh.service || systemctl is-active --quiet ssh.socket; then
  pass "SSH 服务运行中"
else
  fail "SSH 服务未运行（bash setup_ssh.sh）"
fi

# UFW
if ! command -v ufw >/dev/null 2>&1; then
  skip "未安装 UFW"
elif grep -qs '^ENABLED=no' /etc/ufw/ufw.conf; then
  pass "UFW 未启用，不拦截 SSH"
else
  ufw_out="$(sudo env LC_ALL=C ufw status 2>/dev/null)"
  if [[ -z "$ufw_out" ]]; then
    warn "无法读取 UFW 状态（需要 sudo 权限）"
  elif [[ "$ufw_out" == *"Status: inactive"* ]]; then
    pass "UFW 未启用，不拦截 SSH"
  elif grep -qE '^(22(/tcp)?|OpenSSH|ssh)( \(v6\))?[[:space:]]+ALLOW' <<< "$ufw_out"; then
    pass "UFW 已启用并放行 SSH"
  else
    fail "UFW 已启用但未放行 SSH（sudo ufw allow ssh）"
  fi
fi

# 免密登录（可选）
keys="$TARGET_HOME/.ssh/authorized_keys"
if [[ -s "$keys" ]]; then
  key_count="$(ssh-keygen -l -f "$keys" 2>/dev/null | wc -l)"
  if [[ "$key_count" -eq 0 ]]; then
    warn "$keys 中没有有效公钥"
  elif [[ -n "$(find "$TARGET_HOME/.ssh" "$keys" -maxdepth 0 -perm /022)" ]]; then
    warn "SSH 公钥权限过宽（chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys）"
  else
    pass "SSH 免密公钥 $key_count 条"
  fi
else
  skip "未配置 SSH 免密登录（可选）"
fi

# Conda
conda_bin="$TARGET_HOME/miniforge3/bin/conda"
if [[ "${INSTALL_MINIFORGE:-1}" != "1" ]]; then
  skip "Miniforge（INSTALL_MINIFORGE=${INSTALL_MINIFORGE}）"
elif [[ -x "$conda_bin" ]] && conda_ver="$("$conda_bin" --version 2>/dev/null)"; then
  pass "Miniforge: $conda_ver"
else
  fail "未找到可用的 $conda_bin（安装时跳过请加 INSTALL_MINIFORGE=0）"
fi

# PyTorch（环境存在才检查）
py="$TARGET_HOME/miniforge3/envs/$CONDA_ENV/bin/python"
if [[ -x "$py" ]]; then
  torch_out="$("$py" -c 'import torch
ok = torch.cuda.is_available()
print(ok, torch.__version__, torch.cuda.device_count(), "GPU")' 2>&1)"
  torch_last="${torch_out##*$'\n'}"
  if [[ "$torch_last" == "True "* ]]; then
    pass "PyTorch [$CONDA_ENV]: torch.cuda.is_available() = $torch_last"
  else
    fail "PyTorch [$CONDA_ENV] 无法使用 GPU: $torch_last"
  fi
else
  skip "未找到 Conda 环境 $CONDA_ENV，跳过 PyTorch 检查"
fi

# 主机名
if [[ "${SET_HOSTNAME:-1}" != "1" ]]; then
  skip "主机名（SET_HOSTNAME=${SET_HOSTNAME}）"
elif [[ -n "$IP" && "$HOST" == "$TARGET_USER-${IP##*.}" ]]; then
  if grep -qw -- "$HOST" /etc/hosts; then
    pass "主机名: $HOST"
  else
    warn "/etc/hosts 中缺少 $HOST"
  fi
else
  warn "主机名 $HOST 与预期 $TARGET_USER-${IP##*.} 不一致（bash setup_hostname.sh 可重新设置）"
fi

# nomodeset 残留
if grep -qw nomodeset /proc/cmdline || grep -qsE '^[^#]*nomodeset' /etc/default/grub /etc/default/grub.d/*.cfg; then
  warn "检测到 nomodeset 残留，请从 /etc/default/grub 或 /etc/default/grub.d/ 删除后执行 sudo update-grub"
else
  pass "无 nomodeset 残留"
fi

echo "===== 结果: PASS $PASS / WARN $WARN / FAIL $FAIL ====="
[[ "$FAIL" -eq 0 ]]
