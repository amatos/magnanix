# Deploys the Hurricane Electric 6in4 tunnel updater to the UniFi router.
# Packaged as `unifi-he-tunnel` in the dev shell (modules/flake/outputs.nix),
# which sets HE_TUNNEL_FILES and HE_TUNNEL_SECRET; see
# documentation/unifi-he-tunnel.md.
#
# Usage: unifi-he-tunnel [deploy|status]   (default: deploy)
#
#   deploy  decrypt hosts/unifi/he_tunnel_env with a YubiKey, copy it, the
#           script and the units to the router, and (re)start the timer
#   status  show the timer, the last run and the tunnel interface
#
# Environment:
#   UNIFI_HOST        SSH destination (default root@unifi)
#   HE_TUNNEL_FILES   directory with he-ipv6.sh, .service and .timer
#   HE_TUNNEL_SECRET  the encrypted env file (<storage>/hosts/unifi/he_tunnel_env.enc)
#
# The decrypted secret only ever lives in a shell variable and on ssh's stdin;
# it is never written to a file on this machine.

host=${UNIFI_HOST:-root@unifi}
cmd=${1:-deploy}

die() {
  echo "unifi-he-tunnel: $*" >&2
  exit 1
}

case $cmd in
  deploy)
    files=${HE_TUNNEL_FILES:?HE_TUNNEL_FILES is not set}
    secret=${HE_TUNNEL_SECRET:?HE_TUNNEL_SECRET is not set}
    for f in he-ipv6.sh he-ipv6.service he-ipv6.timer; do
      [ -f "$files/$f" ] || die "missing $files/$f"
    done
    [ -f "$secret" ] || die "no secret at $secret; create it with 'secrets edit hosts/unifi/he_tunnel_env', push and 'nix flake update secrets'"

    # age skips identity files that aren't regular files, so no process
    # substitution. They only point at a key on a YubiKey, so aren't secret.
    identities=$(mktemp)
    trap 'rm -f "$identities"' EXIT
    yubikey-identities >"$identities" 2>/dev/null || true
    env=$(age --decrypt --identity "$identities" "$secret") || die "could not decrypt $secret (is a YubiKey plugged in?)"
    for var in HE_USER HE_KEY HE_TUNNEL_ID; do
      grep -q "^$var=." <<<"$env" || die "the secret has no $var=... line"
    done

    echo "unifi-he-tunnel: deploying to $host" >&2
    ssh -n "$host" 'mkdir -p /data/scripts'
    # The env file is created 0600 by the umask before anything is written to it.
    ssh "$host" 'umask 077 && cat >/data/scripts/he-ipv6.env' <<<"$env"
    ssh "$host" 'umask 077 && cat >/data/scripts/he-ipv6.sh && chmod 700 /data/scripts/he-ipv6.sh' <"$files/he-ipv6.sh"
    ssh "$host" 'umask 022 && cat >/etc/systemd/system/he-ipv6.service' <"$files/he-ipv6.service"
    ssh "$host" 'umask 022 && cat >/etc/systemd/system/he-ipv6.timer' <"$files/he-ipv6.timer"
    ssh -n "$host" 'systemctl daemon-reload && systemctl enable he-ipv6.timer && systemctl restart he-ipv6.timer && systemctl start --no-block he-ipv6.service'
    echo "unifi-he-tunnel: done; check with 'unifi-he-tunnel status'" >&2
    ;;
  status)
    ssh -n "$host" 'systemctl --no-pager list-timers he-ipv6.timer; systemctl --no-pager status he-ipv6.service; ip -6 addr show dev he-ipv6' || true
    ;;
  *)
    die "unknown command '$cmd' (expected deploy or status)"
    ;;
esac
