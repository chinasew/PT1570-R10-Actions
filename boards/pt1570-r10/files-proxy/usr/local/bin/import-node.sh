#!/bin/sh
# import-node.sh "vless://..."  只存一条节点，导入即覆盖
LINK="$1"
[ -n "$LINK" ] || { echo "用法: import-node.sh \"vless://...\""; exit 1; }
case "$LINK" in vless://*) ;; *) echo "不是 vless 链接"; exit 1;; esac
REST=${LINK#vless://}
UUID=${REST%%@*}
HP=${REST#*@}; HP=${HP%%\?*}; HP=${HP%%#*}
case "$HP" in
  \[*\]:*) HOST=${HP#\[}; HOST=${HOST%%\]*}; PORT=${HP##*]:};;
  *) HOST=${HP%:*}; PORT=${HP##*:};;
esac
PBK=$(echo "$LINK"  | sed -nE 's/.*[?&]pbk=([^&#]+).*/\1/p')
SID=$(echo "$LINK"  | sed -nE 's/.*[?&]sid=([^&#]+).*/\1/p')
SNI=$(echo "$LINK"  | sed -nE 's/.*[?&]sni=([^&#]+).*/\1/p')
FP=$(echo "$LINK"   | sed -nE 's/.*[?&]fp=([^&#]+).*/\1/p')
FLOW=$(echo "$LINK" | sed -nE 's/.*[?&]flow=([^&#]+).*/\1/p')
# Shadowrocket 链接 fp=Chrome140，xray 只认 chrome 这类名字，归一化
case "$FP" in
  Chrome*|chrome*) FP="chrome";;
  Firefox*|firefox*) FP="firefox";;
  Safari*|safari*) FP="safari";;
  "" ) FP="chrome";;
esac
# 必填字段缺一不写配置（旧节点保持可用）
for v in UUID HOST PORT PBK SNI; do
  eval "[ -n \"\$$v\" ]" || { echo "链接缺 $v，未导入"; exit 1; }
done
case "$PORT" in *[!0-9]*) echo "端口非法，未导入"; exit 1;; esac
mkdir -p /etc/xray
TMP=/etc/xray/config.new.json
cat > "$TMP" <<EOF
{
  "log": {"loglevel": "warning", "access": "none"},
  "dns": {
    "queryStrategy": "UseIP",
    "servers": [
      {"address": "223.5.5.5", "domains": ["geosite:cn"], "expectIPs": ["geoip:cn"], "tag": "direct"},
      {"address": "https://1.1.1.1/dns-query", "domains": ["geosite:geolocation-!cn"], "queryStrategy": "UseIPv4", "tag": "proxy"},
      {"address": "https://1.1.1.1/dns-query", "queryStrategy": "UseIPv4", "tag": "proxy"}
    ]
  },
  "inbounds": [
    {"tag": "tproxy-in", "port": 12345, "protocol": "dokodemo-door",
     "settings": {"network": "tcp,udp", "followRedirect": true},
     "sniffing": {"enabled": true, "destOverride": ["http", "tls", "quic"]},
     "streamSettings": {"sockopt": {"tproxy": "tproxy"}}},
    {"tag": "dns-in", "listen": "127.0.0.1", "port": 5353, "protocol": "dokodemo-door",
     "settings": {"address": "1.1.1.1", "port": 53, "network": "udp"}}
  ],
  "outbounds": [
    {"tag": "proxy", "protocol": "vless",
     "settings": {"vnext": [{"address": "$HOST", "port": $PORT,
       "users": [{"id": "$UUID", "encryption": "none", "flow": "$FLOW"}]}]},
     "streamSettings": {"network": "tcp", "security": "reality",
       "realitySettings": {"serverName": "$SNI", "fingerprint": "$FP",
         "publicKey": "$PBK", "shortId": "$SID", "supportX25519MLKEM768": true},
       "sockopt": {"mark": 255}}},
    {"tag": "direct", "protocol": "freedom", "settings": {"domainStrategy": "UseIP"},
     "streamSettings": {"sockopt": {"mark": 255}}},
    {"tag": "block", "protocol": "blackhole"},
    {"tag": "dns-out", "protocol": "dns"}
  ],
  "routing": {"domainStrategy": "IPIfNonMatch", "rules": [
    {"type": "field", "inboundTag": ["dns-in"], "outboundTag": "dns-out"},
    {"type": "field", "port": 853, "outboundTag": "block"},
    {"type": "field", "ip": ["geoip:private"], "outboundTag": "direct"},
    {"type": "field", "domain": ["geosite:cn"], "outboundTag": "direct"},
    {"type": "field", "ip": ["geoip:cn"], "outboundTag": "direct"},
    {"type": "field", "network": "tcp,udp", "outboundTag": "proxy"}
  ]}
}

EOF
# 先验后换：校验不过旧配置不动
if ! /usr/bin/xray run -test -c "$TMP"; then
  echo "配置校验失败，未导入（旧节点不变）"; rm -f "$TMP"; exit 1
fi
[ -f /etc/xray/config.json ] && cp /etc/xray/config.json /etc/xray/config.json.bak
mv "$TMP" /etc/xray/config.json
echo "节点 $HOST:$PORT 已导入"
/etc/init.d/proxy restart
