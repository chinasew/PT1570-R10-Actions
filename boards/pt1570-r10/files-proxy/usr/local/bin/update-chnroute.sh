#!/bin/sh
# 更新大陆 IP 段集合（直连拉取，不需翻墙）。固件内置一份，下载失败保留旧表。
URL="https://ispip.clang.cn/all_cn_cidr.txt"
TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT
if command -v wget >/dev/null 2>&1; then
  wget -q -T 30 -O "$TMP" "$URL" || { echo "下载失败，保留旧表"; exit 1; }
elif command -v curl >/dev/null 2>&1; then
  curl -fsSL --max-time 30 "$URL" -o "$TMP" || { echo "下载失败，保留旧表"; exit 1; }
else
  echo "无 wget/curl，保留旧表"; exit 1
fi
# 校验：行数足够且每行都是 IPv4 CIDR，否则不替换（防错误页/截断把分流表清空）
N=$(grep -cE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+$' "$TMP")
TOTAL=$(grep -c . "$TMP")
[ "$N" -gt 1000 ] && [ "$N" = "$TOTAL" ] || { echo "校验失败（$N/$TOTAL 行），保留旧表"; exit 1; }
mkdir -p /etc/xray
cp "$TMP" /etc/xray/chnroute.txt
if nft list set inet xray_tproxy chnroute >/dev/null 2>&1; then
  { echo "flush set inet xray_tproxy chnroute"
    awk 'NF{printf "%s%s", sep, $0; sep=", "} END{print ""}' "$TMP" \
      | sed 's/^/add element inet xray_tproxy chnroute { /; s/$/ }/'
  } | nft -f - || { echo "nft 载入失败"; exit 1; }
fi
echo "chnroute 已更新 $N 条"
