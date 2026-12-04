{
  "log": { "level": "info", "timestamp": true },
  "inbounds": [
    {
      "type": "vless",
      "tag": "vless-in",
      "listen": "::",
      "listen_port": __VLESS_PORT__,
      "users": [{ "uuid": "__UUID__", "flow": "xtls-rprx-vision" }],
      "tls": {
        "enabled": true,
        "server_name": "__SNI__",
        "reality": {
          "enabled": true,
          "handshake": { "server": "__SNI__", "server_port": 443 },
          "private_key": "__REALITY_PRIVATE_KEY__",
          "short_id": ["__SHORT_ID__"]
        }
      }
    },
    {
      "type": "shadowsocks",
      "tag": "ss2022-in",
      "listen": "::",
      "listen_port": __SS_PORT__,
      "method": "2022-blake3-aes-128-gcm",
      "password": "__SS_PASSWORD__"
    }
  ],
  "outbounds": [{ "type": "direct", "tag": "direct" }]
}
