#!/bin/sh
# import-node.sh "vless://..."  只存一条节点，导入即覆盖
LINK="$1"
[ -n "$LINK" ] || { echo "用法: import-node.sh \"vless://...\""; exit 1; }
UUID=$(echo "$LINK" | sed -E 's|vless://([^@]+)@.*|\1|')
HOST=$(echo "$LINK" | sed -E 's|vless://[^@]+@(\[[^]]+\]|[^:]+):.*|\1|' | tr -d '[]')
PORT=$(echo "$LINK" | sed -E 's|vless://[^@]+@(\[[^]]+\]|[^:]+):([0-9]+).*|\2|')
PBK=$(echo "$LINK" | sed -nE 's/.*[?&]pbk=([^&#]+).*/\1/p')
SID=$(echo "$LINK" | sed -nE 's/.*[?&]sid=([^&#]+).*/\1/p')
SNI=$(echo "$LINK" | sed -nE 's/.*[?&]sni=([^&#]+).*/\1/p')
FP=$(echo "$LINK" | sed -nE 's/.*[?&]fp=([^&#]+).*/\1/p')
FLOW=$(echo "$LINK" | sed -nE 's/.*[?&]flow=([^&#]+).*/\1/p')
[ -n "$FP" ] || FP="chrome"
mkdir -p /etc/xray
cat > /etc/xray/config.json <<EOF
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
    {"type": "field", "outboundTag": "proxy"}
  ]}
}
EOF
echo "节点 $HOST:$PORT 已导入"
proxy restart 2>/dev/null || /etc/init.d/proxy restart
