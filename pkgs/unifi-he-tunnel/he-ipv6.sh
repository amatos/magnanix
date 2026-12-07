#!/bin/bash
# Runs on the UniFi router (he-ipv6.service, every 5 minutes from he-ipv6.timer):
# keeps the Hurricane Electric 6in4 tunnel pointed at the router's current
# public IPv4. Deployed by `unifi-he-tunnel deploy` from magnanix.
#
# HE_USER, HE_KEY and HE_TUNNEL_ID come from the unit's EnvironmentFile,
# /data/scripts/he-ipv6.env, decrypted from `he_tunnel_env` in hosts/unifi.yaml
# in amatos/secrets. Never put them in this file.

: "${HE_USER:?HE_USER is not set (EnvironmentFile /data/scripts/he-ipv6.env)}"
: "${HE_KEY:?HE_KEY is not set (EnvironmentFile /data/scripts/he-ipv6.env)}"
: "${HE_TUNNEL_ID:?HE_TUNNEL_ID is not set (EnvironmentFile /data/scripts/he-ipv6.env)}"

HE_SERVER_IPV4="184.105.253.14"
HE_CLIENT_IPV6="2001:470:1f10:29d::2/64"
STATE_FILE="${HE_STATE_FILE:-/data/scripts/he-last-ip.txt}"

# 1. Detect current public IPv4
CURRENT_IP=$(curl -4 -s --max-time 10 https://icanhazip.com | tr -d '[:space:]')
if [[ -z "$CURRENT_IP" ]]; then
  echo "Failed to detect public IPv4"
  exit 1
fi

LAST_IP=""
[[ -f "$STATE_FILE" ]] && LAST_IP=$(cat "$STATE_FILE")

# 2. Update Hurricane Electric endpoint & rebuild tunnel if IP changed or interface is missing
if [[ "$CURRENT_IP" != "$LAST_IP" ]] || ! ip link show he-ipv6 >/dev/null 2>&1; then
  echo "Updating HE tunnel endpoint to $CURRENT_IP..."
  # The credentials go in on stdin (`-K -`), so they don't show up in `ps`.
  curl -s -K - "https://ipv4.tunnelbroker.net/nic/update?hostname=${HE_TUNNEL_ID}&myip=${CURRENT_IP}" \
    <<<"user = \"${HE_USER}:${HE_KEY}\""
  echo ""

  # Tear down existing tunnel if present
  ip tunnel del he-ipv6 2>/dev/null || true

  # Create and configure tunnel with current IPv4
  ip tunnel add he-ipv6 mode sit remote "$HE_SERVER_IPV4" local "$CURRENT_IP" ttl 255
  ip link set he-ipv6 up mtu 1480
  ip addr add "$HE_CLIENT_IPV6" dev he-ipv6
  ip -6 route replace ::/0 dev he-ipv6

  echo "$CURRENT_IP" >"$STATE_FILE"
fi

# 3. IPv6 firewall. UniFi doesn't know he-ipv6 is a WAN, so its own WAN rules
#    don't cover it: these rules are the tunnel's whole firewall. They live in
#    their own chains, reloaded atomically on every run, with one jump to each at
#    the top of FORWARD/INPUT, so their order doesn't depend on what is already
#    in the built-in chains, and a run after UniFi reprovisions its firewall puts
#    them back.

# Enable IPv6 forwarding
sysctl -w net.ipv6.conf.all.forwarding=1 >/dev/null

# With --noflush only the chains declared here (`:NAME - [0:0]`) are flushed and
# refilled, in one commit per table, so there's no moment without the DROPs.
# Inbound from the tunnel: replies and ICMPv6 are accepted, everything else is
# dropped, so the internet can't open connections to LAN hosts or reach the
# router's own services. Outbound into the tunnel: everything (this skips
# UniFi's own outbound rules for IPv6 over the tunnel). Traffic on other
# interfaces falls off the end of each chain, back to UniFi's rules.
ip6tables-restore --noflush <<'RULES'
*filter
:HE_FORWARD - [0:0]
:HE_INPUT - [0:0]
-A HE_FORWARD -o he-ipv6 -j ACCEPT
-A HE_FORWARD -i he-ipv6 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
-A HE_FORWARD -i he-ipv6 -p ipv6-icmp -j ACCEPT
-A HE_FORWARD -i he-ipv6 -j DROP
-A HE_INPUT -i he-ipv6 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
-A HE_INPUT -i he-ipv6 -p ipv6-icmp -j ACCEPT
-A HE_INPUT -i he-ipv6 -j DROP
COMMIT
*mangle
:HE_FORWARD - [0:0]
# Clamp the MSS of TCP SYNs going into the tunnel to its path MTU: 1480 MTU - 60
# bytes of IPv6 and TCP headers = 1420
-A HE_FORWARD -o he-ipv6 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
COMMIT
RULES

# Makes `-j <target>` the first rule of <chain> in <table>, exactly once. When it
# isn't already, the new jump goes in first and the old ones come out after,
# bottom up, so the chain is never without it.
ensure_first_jump() {
  local table=$1 chain=$2 target=$3 rules
  rules=$(ip6tables -t "$table" -S "$chain")
  # Line 1 of -S is the chain's policy (-P), so line 2 is rule 1.
  [[ $(sed -n 2p <<<"$rules") == "-A $chain -j $target" ]] && return
  ip6tables -t "$table" -I "$chain" 1 -j "$target"
  # Line n of the old listing was rule n-1; after the insert it is rule n.
  grep -nxF -- "-A $chain -j $target" <<<"$rules" | cut -d: -f1 | sort -rn |
    while read -r n; do
      ip6tables -t "$table" -D "$chain" "$n"
    done
}

ensure_first_jump filter FORWARD HE_FORWARD
ensure_first_jump filter INPUT HE_INPUT
ensure_first_jump mangle FORWARD HE_FORWARD
