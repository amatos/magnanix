#!/usr/bin/env bats
# Tests for the firewall section of he-ipv6.sh, with curl, ip, sysctl and
# ip6tables stubbed. The public IPv4 matches the state file and the tunnel
# exists, so the script doesn't touch the tunnel itself.

# `run !` (a command that must fail mid-test) needs bats 1.5
bats_require_minimum_version 1.5.0

setup() {
  SCRIPT="$BATS_TEST_DIRNAME/he-ipv6.sh"
  stubs="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$stubs"
  export CALLS="$BATS_TEST_TMPDIR/calls"
  export LISTINGS="$BATS_TEST_TMPDIR/listings"
  mkdir -p "$LISTINGS"
  export HE_USER=user HE_KEY=key HE_TUNNEL_ID=123
  export HE_STATE_FILE="$BATS_TEST_TMPDIR/last-ip"
  echo 192.0.2.1 >"$HE_STATE_FILE"

  cat >"$stubs/curl" <<EOF
#!$BASH
echo "curl \$*" >>"\$CALLS"
echo 192.0.2.1
EOF
  cat >"$stubs/ip" <<EOF
#!$BASH
echo "ip \$*" >>"\$CALLS"
EOF
  cat >"$stubs/sysctl" <<EOF
#!$BASH
echo "sysctl \$*" >>"\$CALLS"
EOF
  cat >"$stubs/ip6tables-restore" <<EOF
#!$BASH
echo "ip6tables-restore \$*" >>"\$CALLS"
sed 's/^/  restore: /' >>"\$CALLS"
EOF
  # ip6tables: -S prints \$LISTINGS/<table>-<chain>, the rest is recorded
  cat >"$stubs/ip6tables" <<EOF
#!$BASH
echo "ip6tables \$*" >>"\$CALLS"
if [ "\$3" = -S ]; then cat "\$LISTINGS/\$2-\$4"; fi
EOF
  chmod +x "$stubs"/*
  export PATH="$stubs:$PATH"

  for chain in filter-FORWARD filter-INPUT mangle-FORWARD; do
    printf -- '-P %s ACCEPT\n-A %s -j UBIOS_JUMP\n' "${chain#*-}" "${chain#*-}" >"$LISTINGS/$chain"
  done
}

@test "the chains are loaded atomically, with the DROPs after the ACCEPTs" {
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  grep -qF "ip6tables-restore --noflush" "$CALLS"
  # Inbound DROPs come right after their two ACCEPTs, in each chain
  grep '  restore: -A HE_FORWARD -i he-ipv6' "$CALLS" | tail -1 | grep -q -- '-j DROP$'
  grep '  restore: -A HE_INPUT -i he-ipv6' "$CALLS" | tail -1 | grep -q -- '-j DROP$'
  grep -qF "  restore: -A HE_FORWARD -o he-ipv6 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu" "$CALLS"
}

@test "a missing jump is inserted first in each chain" {
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  grep -qxF "ip6tables -t filter -I FORWARD 1 -j HE_FORWARD" "$CALLS"
  grep -qxF "ip6tables -t filter -I INPUT 1 -j HE_INPUT" "$CALLS"
  grep -qxF "ip6tables -t mangle -I FORWARD 1 -j HE_FORWARD" "$CALLS"
  run ! grep -q -- " -D " "$CALLS"
}

@test "a jump already first is left alone" {
  printf -- '-P FORWARD ACCEPT\n-A FORWARD -j HE_FORWARD\n-A FORWARD -j UBIOS_JUMP\n' >"$LISTINGS/filter-FORWARD"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  run ! grep -q -- "-t filter -I FORWARD" "$CALLS"
  run ! grep -q -- "-t filter -D FORWARD" "$CALLS"
}

@test "a jump further down is moved first, inserting before deleting" {
  printf -- '-P FORWARD ACCEPT\n-A FORWARD -j UBIOS_JUMP\n-A FORWARD -j HE_FORWARD\n-A FORWARD -j X\n-A FORWARD -j HE_FORWARD\n' \
    >"$LISTINGS/filter-FORWARD"
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  # Old jumps were rules 2 and 4; after the insert they're 3 and 5, deleted bottom up
  run grep -E -- "-t filter -(I|D) FORWARD" "$CALLS"
  [ "${lines[0]}" = "ip6tables -t filter -I FORWARD 1 -j HE_FORWARD" ]
  [ "${lines[1]}" = "ip6tables -t filter -D FORWARD 5" ]
  [ "${lines[2]}" = "ip6tables -t filter -D FORWARD 3" ]
  [ "${#lines[@]}" -eq 3 ]
}

@test "it refuses to run without the credentials" {
  unset HE_KEY
  run bash "$SCRIPT"
  [ "$status" -ne 0 ]
  [[ $output == *"HE_KEY is not set"* ]]
  run ! grep -q ip6tables "$CALLS" 2>/dev/null
}
