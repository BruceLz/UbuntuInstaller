#!/usr/bin/env bash
# 导入同目录的 authorized_keys，开启 SSH 免密登录
# 用法: bash setup_ssh_key.sh
#       bash setup_ssh_key.sh --check   只校验，不导入
source "$(dirname "${BASH_SOURCE[0]}")/setup_common.sh" || exit 1

KEYS_SRC="$SCRIPT_DIR/authorized_keys"
KEYS_DST="$HOME/.ssh/authorized_keys"
SSH_KEYS=()
KEY_RE='^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com)[[:space:]]+[A-Za-z0-9+/]+={0,2}([[:space:]].*)?$'

if [[ -s "$KEYS_SRC" ]]; then
  if grep -aq 'PRIVATE KEY' "$KEYS_SRC"; then
    echo "错误: $KEYS_SRC 中包含私钥！请删除该文件，并用 gen_ssh_key.ps1 重新生成（只放公钥）。"
    exit 1
  fi
  if [[ "$(tr -d '\000' < "$KEYS_SRC" | wc -c)" != "$(wc -c < "$KEYS_SRC")" ]]; then
    echo "错误: $KEYS_SRC 不是 UTF-8 文本，请用 gen_ssh_key.ps1 重新生成。"
    exit 1
  fi
  line_no=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line_no=$((line_no + 1))
    line="${line#$'\xef\xbb\xbf'}"
    line="${line%$'\r'}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    if [[ -z "$line" || "$line" == \#* ]]; then continue; fi
    if [[ ! "$line" =~ $KEY_RE ]] ||
       { command -v ssh-keygen >/dev/null 2>&1 && ! ssh-keygen -l -f /dev/stdin <<< "$line" >/dev/null 2>&1; }; then
      echo "错误: $KEYS_SRC 第 $line_no 行不是有效的 SSH 公钥，请检查或用 gen_ssh_key.ps1 重新生成。"
      exit 1
    fi
    SSH_KEYS+=("$line")
  done < "$KEYS_SRC"
fi

if [[ "${1:-}" == "--check" ]]; then exit 0; fi

if [[ ${#SSH_KEYS[@]} -eq 0 ]]; then
  echo "未在 $KEYS_SRC 中找到公钥，跳过 SSH 免密登录配置。"
  echo "如需开启，请先在 Windows 上运行 gen_ssh_key.ps1，并把生成的 authorized_keys 放到本脚本旁边。"
  exit 0
fi

echo "==> 配置 SSH 免密登录"
mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"
touch "$KEYS_DST"
chmod 600 "$KEYS_DST"
if [[ -s "$KEYS_DST" && -n "$(tail -c 1 "$KEYS_DST")" ]]; then echo >> "$KEYS_DST"; fi
added=0
for key in "${SSH_KEYS[@]}"; do
  read -r key_type key_blob _ <<< "$key"
  if ! grep -qF "$key_type $key_blob" "$KEYS_DST"; then
    printf '%s\n' "$key" >> "$KEYS_DST"
    added=$((added + 1))
  fi
done
echo "SSH 公钥已导入 $KEYS_DST（新增 $added 条）"
if ! command -v sshd >/dev/null 2>&1; then
  echo "提示: 本机尚未安装 SSH 服务，请再执行 bash setup_ssh.sh"
fi
