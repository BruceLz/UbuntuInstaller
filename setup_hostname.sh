#!/usr/bin/env bash
# 按主网卡 IPv4 尾号把主机名改为 {用户名}-{尾号}
source "$(dirname "${BASH_SOURCE[0]}")/setup_common.sh" || exit 1

TARGET_USER="${SUDO_USER:-${USER:-$(id -un)}}"
OLD_HOST="$(hostname)"

# 优先取默认出口网卡的 IPv4，避开 docker0 / 回环 / IPv6
IP="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src"){print $(i+1); exit}}' || true)"
if [[ -z "$IP" ]]; then
  IP="$(hostname -I | awk '{print $1}')"
fi

LAST_OCTET="${IP##*.}"
if [[ ! "$LAST_OCTET" =~ ^[0-9]+$ ]]; then
  echo "获取 IPv4 尾号失败（IP='$IP'），跳过修改主机名。"
  exit 1
fi

NEW_HOST="${TARGET_USER}-${LAST_OCTET}"

if [[ "$OLD_HOST" == "$NEW_HOST" ]]; then
  echo "当前主机名已是 $NEW_HOST（IP=$IP），无需修改。"
  exit 0
fi

echo "==> IP=$IP  主机名: $OLD_HOST -> $NEW_HOST"
sudo hostnamectl set-hostname "$NEW_HOST"
sudo sed -i "s/\b${OLD_HOST}\b/${NEW_HOST}/g" /etc/hosts
grep -q "\b${NEW_HOST}\b" /etc/hosts || echo "127.0.1.1 ${NEW_HOST}" | sudo tee -a /etc/hosts >/dev/null
echo "==> 修改完成！重开终端或重新 SSH 后生效为 ${TARGET_USER}@${NEW_HOST}"
