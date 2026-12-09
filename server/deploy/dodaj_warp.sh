#!/bin/bash
# Obfuskator VPN - wyjscie przez Cloudflare WARP (gry Riot, UDP)
warp_setup() {
  local CFG="$1" DIR=/etc/obfuskator-warp A V EP TRACE
  command -v python3 >/dev/null 2>&1 || apt-get install -y -qq python3 >/dev/null || return 1
  mkdir -p "$DIR" && chmod 700 "$DIR" || return 1
  if [ ! -s "$DIR/wgcf-profile.conf" ]; then
    case "$(uname -m)" in
      x86_64) A=amd64;; aarch64|arm64) A=arm64;; armv7l) A=armv7;;
      *) echo "WARP: nieobslugiwana architektura $(uname -m)"; return 1;;
    esac
    V=$(curl -fsSL https://api.github.com/repos/ViRb3/wgcf/releases/latest \
        | python3 -c 'import json,sys;print(json.load(sys.stdin)["tag_name"].lstrip("v"))') || return 1
    curl -fsSL -o "$DIR/wgcf" "https://github.com/ViRb3/wgcf/releases/download/v$V/wgcf_${V}_linux_$A" || return 1
    chmod 700 "$DIR/wgcf"
    (cd "$DIR" && ./wgcf register --accept-tos >/dev/null 2>&1 && ./wgcf generate >/dev/null 2>&1) || {
      echo "WARP: rejestracja konta WARP nie powiodla sie"; return 1; }
  fi
  # pierwszy punkt wejscia WARP, przez ktory naprawde wychodzi ruch (Mikrus: IPv4 za NAT)
  for EP in "engage.cloudflareclient.com:2408" "[2606:4700:d0::a29f:c001]:2408" "162.159.192.1:2408"; do
    python3 - test "$DIR/wgcf-profile.conf" "$EP" > "$DIR/test.json" <<'PYWARP' || return 1
import json, re, sys
mode, prof, ep = sys.argv[1:4]
kv, addrs = {}, []
for line in open(prof):
    m = re.match(r"\s*(\w+)\s*=\s*(.+?)\s*$", line)
    if m and m.group(1) == "Address":
        addrs += [a.strip() for a in m.group(2).split(",")]
    elif m:
        kv.setdefault(m.group(1), m.group(2))
warp = {"tag": "warp", "protocol": "wireguard", "settings": {
    "secretKey": kv["PrivateKey"], "address": addrs, "mtu": 1280, "noKernelTun": True,
    "domainStrategy": "ForceIPv4v6",
    "peers": [{"publicKey": kv["PublicKey"], "endpoint": ep, "keepAlive": 25}]}}
if mode == "test":
    json.dump({"log": {"loglevel": "none"},
               "inbounds": [{"listen": "127.0.0.1", "port": 10999, "protocol": "socks",
                             "settings": {"udp": True}}],
               "outbounds": [warp]}, sys.stdout)
    sys.exit(0)
path = sys.argv[4]
cfg = json.load(open(path))
cfg["outbounds"] = [o for o in cfg["outbounds"] if o.get("tag") != "warp"] + [warp]
rules = [r for r in cfg["routing"]["rules"] if not str(r.get("ruleTag", "")).startswith("warp")]
# po regulach blokujacych (prywatne adresy, port 25, gosc) - te maja pierwszenstwo
pos = max([i + 1 for i, r in enumerate(rules) if r.get("outboundTag") in ("block", "login-api")] or [0])
riot_domains = ["domain:riotgames.com", "domain:riotgames.net", "domain:pvp.net",
                "domain:riotcdn.net", "domain:leagueoflegends.com", "domain:lolstatic.com",
                "domain:teamfighttactics.com", "domain:playvalorant.com", "domain:lolesports.com",
                "domain:rgpub.io", "domain:vivox.com"]
# AS6507 (Riot Games) - serwery gier i czatu lacza sie po samym adresie IP
riot_ip = ["104.160.128.0/19", "162.249.72.0/21", "185.40.64.0/22", "192.64.168.0/21",
           "43.229.64.0/22", "103.240.224.0/22", "45.7.36.0/22"]
warp_rules = [
    {"type": "field", "ruleTag": "warp-riot-domeny", "domain": riot_domains, "outboundTag": "warp"},
    {"type": "field", "ruleTag": "warp-riot-ip", "ip": riot_ip, "outboundTag": "warp"},
    # caly UDP (gry, glos) - z adresu serwerowni UDP bywa odrzucany lub dlawiony
    {"type": "field", "ruleTag": "warp-udp", "network": "udp", "outboundTag": "warp"},
]
for r in warp_rules:   # system kont: tylko wejscie "vpn", nigdy gosc
    if any("inboundTag" in x for x in rules):
        r["inboundTag"] = ["vpn"]
cfg["routing"]["rules"] = rules[:pos] + warp_rules + rules[pos:]
json.dump(cfg, open(path, "w"), indent=2)
PYWARP
    xray run -c "$DIR/test.json" >/dev/null 2>&1 &
    local PID=$!
    sleep 2
    TRACE=$(curl -s --max-time 10 --socks5-hostname 127.0.0.1:10999 https://www.cloudflare.com/cdn-cgi/trace || true)
    kill $PID 2>/dev/null; wait $PID 2>/dev/null
    if echo "$TRACE" | grep -q '^warp=on'; then
      echo "-- WARP dziala przez $EP ($(echo "$TRACE" | grep '^ip=' | cut -d= -f2))"
      cp "$CFG" "$CFG.przed-warp"
      python3 - patch "$DIR/wgcf-profile.conf" "$EP" "$CFG" <<'PYWARP' || return 1
import json, re, sys
mode, prof, ep = sys.argv[1:4]
kv, addrs = {}, []
for line in open(prof):
    m = re.match(r"\s*(\w+)\s*=\s*(.+?)\s*$", line)
    if m and m.group(1) == "Address":
        addrs += [a.strip() for a in m.group(2).split(",")]
    elif m:
        kv.setdefault(m.group(1), m.group(2))
warp = {"tag": "warp", "protocol": "wireguard", "settings": {
    "secretKey": kv["PrivateKey"], "address": addrs, "mtu": 1280, "noKernelTun": True,
    "domainStrategy": "ForceIPv4v6",
    "peers": [{"publicKey": kv["PublicKey"], "endpoint": ep, "keepAlive": 25}]}}
if mode == "test":
    json.dump({"log": {"loglevel": "none"},
               "inbounds": [{"listen": "127.0.0.1", "port": 10999, "protocol": "socks",
                             "settings": {"udp": True}}],
               "outbounds": [warp]}, sys.stdout)
    sys.exit(0)
path = sys.argv[4]
cfg = json.load(open(path))
cfg["outbounds"] = [o for o in cfg["outbounds"] if o.get("tag") != "warp"] + [warp]
rules = [r for r in cfg["routing"]["rules"] if not str(r.get("ruleTag", "")).startswith("warp")]
# po regulach blokujacych (prywatne adresy, port 25, gosc) - te maja pierwszenstwo
pos = max([i + 1 for i, r in enumerate(rules) if r.get("outboundTag") in ("block", "login-api")] or [0])
riot_domains = ["domain:riotgames.com", "domain:riotgames.net", "domain:pvp.net",
                "domain:riotcdn.net", "domain:leagueoflegends.com", "domain:lolstatic.com",
                "domain:teamfighttactics.com", "domain:playvalorant.com", "domain:lolesports.com",
                "domain:rgpub.io", "domain:vivox.com"]
# AS6507 (Riot Games) - serwery gier i czatu lacza sie po samym adresie IP
riot_ip = ["104.160.128.0/19", "162.249.72.0/21", "185.40.64.0/22", "192.64.168.0/21",
           "43.229.64.0/22", "103.240.224.0/22", "45.7.36.0/22"]
warp_rules = [
    {"type": "field", "ruleTag": "warp-riot-domeny", "domain": riot_domains, "outboundTag": "warp"},
    {"type": "field", "ruleTag": "warp-riot-ip", "ip": riot_ip, "outboundTag": "warp"},
    # caly UDP (gry, glos) - z adresu serwerowni UDP bywa odrzucany lub dlawiony
    {"type": "field", "ruleTag": "warp-udp", "network": "udp", "outboundTag": "warp"},
]
for r in warp_rules:   # system kont: tylko wejscie "vpn", nigdy gosc
    if any("inboundTag" in x for x in rules):
        r["inboundTag"] = ["vpn"]
cfg["routing"]["rules"] = rules[:pos] + warp_rules + rules[pos:]
json.dump(cfg, open(path, "w"), indent=2)
PYWARP
      xray run -test -c "$CFG" >/dev/null || { cp "$CFG.przed-warp" "$CFG"; return 1; }
      systemctl restart xray
      return 0
    fi
  done
  echo "WARP: zaden punkt wejscia nie odpowiada"
  return 1
}
warp_setup "/usr/local/etc/xray/config.json" && echo "GOTOWE - WARP wlaczony." || { echo "BLAD: WARP nie zostal wlaczony, config bez zmian."; exit 1; }
