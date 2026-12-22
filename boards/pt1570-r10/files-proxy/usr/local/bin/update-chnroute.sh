#!/bin/sh
# 更新大陆 IP 段集合（直连拉取，不需翻墙）
URL="https://ispip.clang.cn/all_cn_cidr.txt"
TMP=$(mktemp)
curl -fsSL --max-time 30 "$URL" -o "$TMP" || { echo "下载失败"; rm -f "$TMP"; exit 1; }
mkdir -p /etc/xray
cp "$TMP" /etc/xray/chnroute.txt
if nft list set inet xray_tproxy chnroute >/dev/null 2>&1; then
  { echo "flush set inet xray_tproxy chnroute"
    awk 'NF{printf "%s%s", sep, $0; sep=", "} END{print ""}' "$TMP" \
      | sed 's/^/add element inet xray_tproxy chnroute { /; s/$/ }/'
  } | nft -f - && echo "chnroute 已更新 $(wc -l < "$TMP") 条"
fi
rm -f "$TMP"
